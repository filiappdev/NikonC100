import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/survey_models.dart';

class FirebaseAuthFriendlyException implements Exception {
  const FirebaseAuthFriendlyException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FirebaseSyncService {
  FirebaseFirestore? _db;
  FirebaseAuth? _auth;
  String? _oAuthClientId;
  String? _projectId;
  bool _initialized = false;

  bool get isReady => _initialized && _db != null && _auth != null;
  String? get projectId => _projectId;
  User? get currentUser => _auth?.currentUser;
  Stream<User?> get authStateChanges =>
      _auth?.authStateChanges() ?? const Stream.empty();

  GoogleSignIn _createGoogleSignIn() {
    return GoogleSignIn(
      scopes: const ['email', 'profile'],
      serverClientId:
          (!kIsWeb && _oAuthClientId != null && _oAuthClientId!.isNotEmpty)
              ? _oAuthClientId
              : null,
    );
  }

  Future<void> initialize() async {
    try {
      final raw =
          await rootBundle.loadString('assets/firebase-applet-config.json');
      final cfg = jsonDecode(raw) as Map<String, dynamic>;
      final projectId = (cfg['projectId'] as String?) ?? '';
      final apiKey = (cfg['apiKey'] as String?) ?? '';
      if (projectId.isEmpty ||
          projectId == 'remixed-project-id' ||
          apiKey.isEmpty) {
        return;
      }
      _projectId = projectId;
      _oAuthClientId = cfg['oAuthClientId'] as String?;

      final options = FirebaseOptions(
        apiKey: apiKey,
        appId: (cfg['appId'] as String?) ?? '',
        messagingSenderId: (cfg['messagingSenderId'] as String?) ?? '',
        projectId: projectId,
        authDomain: cfg['authDomain'] as String?,
        storageBucket: cfg['storageBucket'] as String?,
      );

      final FirebaseApp app;
      if (Firebase.apps.isNotEmpty) {
        app = Firebase.app();
      } else if (!kIsWeb) {
        FirebaseApp? nativeApp;
        try {
          nativeApp = await Firebase.initializeApp();
        } catch (_) {
          nativeApp = null;
        }
        app = nativeApp ?? await Firebase.initializeApp(options: options);
      } else {
        app = await Firebase.initializeApp(options: options);
      }

      final databaseId = cfg['firestoreDatabaseId'] as String?;
      _db = (databaseId != null && databaseId.isNotEmpty)
          ? FirebaseFirestore.instanceFor(app: app, databaseId: databaseId)
          : FirebaseFirestore.instanceFor(app: app);
      _auth = FirebaseAuth.instanceFor(app: app);
      _initialized = true;

      try {
        await _db!
            .collection('test')
            .doc('connection')
            .get(const GetOptions(source: Source.server));
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Firestore connection check: $e');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Firebase initialization skipped: $e');
      }
    }
  }

  Future<User?> signInWithGoogle() async {
    if (!isReady) {
      await initialize();
      if (!isReady) {
        throw const FirebaseAuthFriendlyException(
          'Servizio Firebase non inizializzato su questo dispositivo.',
        );
      }
    }

    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile')
      ..setCustomParameters({'prompt': 'select_account'});

    try {
      if (kIsWeb) {
        final cred = await _auth!.signInWithPopup(provider);
        return cred.user;
      }

      try {
        final googleSignIn = _createGoogleSignIn();
        try {
          await googleSignIn.signOut();
        } catch (_) {}
        final googleUser = await googleSignIn.signIn();
        if (googleUser == null) return null;

        final googleAuth = await googleUser.authentication;
        if (googleAuth.idToken != null || googleAuth.accessToken != null) {
          final credential = GoogleAuthProvider.credential(
            accessToken: googleAuth.accessToken,
            idToken: googleAuth.idToken,
          );
          final result = await _auth!.signInWithCredential(credential);
          return result.user;
        }
      } on PlatformException catch (e) {
        final msg = (e.message ?? '').toLowerCase();
        if (e.code == 'sign_in_canceled' ||
            e.code == 'canceled' ||
            msg.contains('12501')) {
          return null;
        }
        if (e.code == 'network_error' || msg.contains('apiexception: 7')) {
          throw const FirebaseAuthFriendlyException(
            'Connessione assente durante accesso Google.',
          );
        }
        if (kDebugMode) {
          debugPrint(
            'Native GoogleSignIn fallback to browser OAuth (${e.code}): ${e.message}',
          );
        }
      } catch (e) {
        if (e is FirebaseAuthFriendlyException) rethrow;
        if (kDebugMode) {
          debugPrint('Native GoogleSignIn fallback to browser OAuth: $e');
        }
      }

      final webFlowResult = await _auth!.signInWithProvider(provider);
      return webFlowResult.user;
    } on FirebaseAuthFriendlyException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
        case 'web-context-canceled':
        case 'canceled':
          return null;
        case 'popup-blocked':
          throw const FirebaseAuthFriendlyException(
            'Popup bloccato dal browser: abilita i popup per accedere con Google.',
          );
        case 'network-request-failed':
          throw const FirebaseAuthFriendlyException(
            'Connessione assente: controlla la rete e riprova.',
          );
        case 'unauthorized-domain':
          throw const FirebaseAuthFriendlyException(
            'Dominio non ancora autorizzato in Firebase Authentication.',
          );
        case 'operation-not-allowed':
          throw const FirebaseAuthFriendlyException(
            'Provider Google non abilitato in Firebase Authentication.',
          );
        case 'invalid-cert-hash':
          throw const FirebaseAuthFriendlyException(
            'Impronta SHA-1 / SHA-256 non registrata su Firebase per com.filiappdev.app.rilievonic100.android.',
          );
        default:
          if (e.code.contains('cert')) {
            throw const FirebaseAuthFriendlyException(
              'Impronta SHA-1 / SHA-256 non registrata su Firebase per com.filiappdev.app.rilievonic100.android.',
            );
          }
          throw FirebaseAuthFriendlyException(
            'Errore accesso Google (${e.code}).',
          );
      }
    } on PlatformException catch (e) {
      final msg = (e.message ?? '').toLowerCase();
      if (e.code == 'sign_in_canceled' ||
          e.code == 'canceled' ||
          msg.contains('12501')) {
        return null;
      }
      if (e.code == 'network_error') {
        throw const FirebaseAuthFriendlyException(
          'Connessione assente durante accesso Google.',
        );
      }
      if (e.code == 'invalid_cert_hash' ||
          msg.contains('invalid_cert_hash') ||
          msg.contains('cert')) {
        throw const FirebaseAuthFriendlyException(
          'Impronta SHA-1 / SHA-256 non registrata su Firebase per com.filiappdev.app.rilievonic100.android.',
        );
      }
      throw FirebaseAuthFriendlyException(
        'Accesso Google mobile non riuscito (${e.code}). Aggiungi SHA-1 e google-services.json su Firebase per com.filiappdev.app.rilievonic100.android.',
      );
    } catch (_) {
      throw const FirebaseAuthFriendlyException(
        'Accesso Google non riuscito. Riprova.',
      );
    }
  }

  Future<void> signOut() async {
    if (!isReady) return;
    if (!kIsWeb) {
      try {
        await _createGoogleSignIn().signOut();
      } catch (_) {}
    }
    await _auth!.signOut();
  }

  Future<List<SurveyProject>> loadCloudProjects(String uid) async {
    if (!isReady) return const [];
    final snap = await _db!
        .collection('users/$uid/projects')
        .where('ownerId', isEqualTo: uid)
        .orderBy('updatedAtMillis', descending: true)
        .limit(100)
        .get();

    return snap.docs.map((doc) {
      final d = doc.data();
      final now = DateTime.now().millisecondsSinceEpoch;
      return SurveyProject(
        id: (d['localId'] as String?) ?? doc.id,
        projectTitle: (d['projectTitle'] as String?) ?? '',
        surveyDateTime: (d['surveyDateTime'] as String?) ?? '',
        startCoordinates: (d['startCoordinates'] as String?) ?? '',
        status: ProjectStatus.fromName(d['status'] as String?),
        createdAtMillis: (d['createdAtMillis'] as num?)?.toInt() ?? now,
        updatedAtMillis: (d['updatedAtMillis'] as num?)?.toInt() ?? now,
      );
    }).toList();
  }

  Future<void> saveOrUpdateCloudProject(
      String uid, SurveyProject project) async {
    if (!isReady) return;
    final ref = _db!.doc('users/$uid/projects/${_clip(project.id, 80)}');
    final snap = await ref.get();
    final payload = {
      'projectTitle': _clip(project.projectTitle, 160),
      'surveyDateTime': _clip(project.surveyDateTime, 64),
      'startCoordinates': _clip(project.startCoordinates, 96),
      'status': project.status.wireName,
      'updatedAtMillis': project.updatedAtMillis,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (snap.exists) {
      await ref.update(payload);
    } else {
      await ref.set({
        'ownerId': uid,
        'localId': _clip(project.id, 80),
        ...payload,
        'createdAtMillis': project.createdAtMillis,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteCloudProject(String uid, String projectId) async {
    if (!isReady) return;
    await _db!.doc('users/$uid/projects/${_clip(projectId, 80)}').delete();
  }

  Future<List<SurveyPoint>> loadCloudPoints(String uid) async {
    if (!isReady) return const [];
    final snap = await _db!
        .collection('users/$uid/surveyPoints')
        .where('ownerId', isEqualTo: uid)
        .orderBy('timestampMillis', descending: false)
        .limit(400)
        .get();

    return snap.docs.map((doc) {
      final d = doc.data();
      final planMap = d['planParams'] as Map<String, dynamic>?;
      final rawPlanIndex = (d['planIndex'] as num?)?.toInt() ?? 1;
      return SurveyPoint(
        id: (d['localId'] as num?)?.toInt() ?? 0,
        projectId: (d['projectId'] as String?) ?? 'proj_initial',
        timestampMillis: (d['timestampMillis'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        distoModel: DistoModel.fromName(d['distoModel'] as String?),
        measure: (d['measure'] as String?) ?? '',
        fromPoint: (d['fromPoint'] as String?) ?? '',
        toPoint: (d['toPoint'] as String?) ?? '',
        notes: (d['notes'] as String?) ?? '',
        planIndex: rawPlanIndex == 2 ? 2 : 1,
        planParams: planMap != null ? CrosshairParams.fromMap(planMap) : null,
        refDaParams: CrosshairParams.fromMap(
          d['refDaParams'] as Map<String, dynamic>?,
        ),
        refAParams: CrosshairParams.fromMap(
          d['refAParams'] as Map<String, dynamic>?,
        ),
      );
    }).toList();
  }

  Future<void> saveCloudPoint(String uid, SurveyPoint point) async {
    if (!isReady) return;
    await _db!.doc('users/$uid/surveyPoints/pt_${point.id}').set({
      'ownerId': uid,
      'localId': point.id,
      'projectId': _clip(point.projectId, 80),
      'timestampMillis': point.timestampMillis,
      'distoModel': point.distoModel.wireName,
      'measure': _clip(point.measure, 32),
      'fromPoint': _clip(point.fromPoint, 200),
      'toPoint': _clip(point.toPoint, 200),
      'notes': _clip(point.notes, 1000),
      'planIndex': point.planIndex == 2 ? 2 : 1,
      'planParams':
          point.planParams != null ? _clampParams(point.planParams!).toMap() : null,
      'refDaParams': _clampParams(point.refDaParams).toMap(),
      'refAParams': _clampParams(point.refAParams).toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateCloudPoint(String uid, SurveyPoint point) async {
    if (!isReady) return;
    await _db!.doc('users/$uid/surveyPoints/pt_${point.id}').update({
      'projectId': _clip(point.projectId, 80),
      'distoModel': point.distoModel.wireName,
      'measure': _clip(point.measure, 32),
      'fromPoint': _clip(point.fromPoint, 200),
      'toPoint': _clip(point.toPoint, 200),
      'notes': _clip(point.notes, 1000),
      'planIndex': point.planIndex == 2 ? 2 : 1,
      'planParams':
          point.planParams != null ? _clampParams(point.planParams!).toMap() : null,
      'refDaParams': _clampParams(point.refDaParams).toMap(),
      'refAParams': _clampParams(point.refAParams).toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteCloudPoint(String uid, int localId) async {
    if (!isReady) return;
    await _db!.doc('users/$uid/surveyPoints/pt_$localId').delete();
  }

  Future<void> clearCloudPoints(String uid, List<int> localIds) async {
    if (!isReady || localIds.isEmpty) return;
    final batch = _db!.batch();
    for (final id in localIds.take(400)) {
      batch.delete(_db!.doc('users/$uid/surveyPoints/pt_$id'));
    }
    await batch.commit();
  }

  Future<SurveySettings?> loadCloudSettings(String uid) async {
    if (!isReady) return null;
    final doc = await _db!.doc('users/$uid/settings/preferences').get();
    if (!doc.exists || doc.data() == null) return null;
    final d = doc.data()!;
    return SurveySettings(
      projectTitle: (d['projectTitle'] as String?) ?? '',
      surveyDateTime: (d['surveyDateTime'] as String?) ?? '',
      startCoordinates: (d['startCoordinates'] as String?) ?? '',
      distoModel: DistoModel.fromName(d['distoModel'] as String?),
      isDarkTheme: (d['isDarkTheme'] as bool?) ?? false,
      activeProjectId:
          ((d['activeProjectId'] as String?) ?? '').trim().isNotEmpty
              ? (d['activeProjectId'] as String)
              : 'proj_initial',
    );
  }

  Future<void> saveCloudSettings(String uid, SurveySettings settings) async {
    if (!isReady) return;
    final ref = _db!.doc('users/$uid/settings/preferences');
    final snap = await ref.get();
    if (snap.exists) {
      await ref.update({
        'projectTitle': _clip(settings.projectTitle, 160),
        'surveyDateTime': _clip(settings.surveyDateTime, 64),
        'startCoordinates': _clip(settings.startCoordinates, 96),
        'distoModel': settings.distoModel.wireName,
        'isDarkTheme': settings.isDarkTheme,
        'activeProjectId': _clip(settings.activeProjectId, 80),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.set({
        'ownerId': uid,
        'projectTitle': _clip(settings.projectTitle, 160),
        'surveyDateTime': _clip(settings.surveyDateTime, 64),
        'startCoordinates': _clip(settings.startCoordinates, 96),
        'distoModel': settings.distoModel.wireName,
        'isDarkTheme': settings.isDarkTheme,
        'activeProjectId': _clip(settings.activeProjectId, 80),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  String _clip(String value, int maxLen) =>
      value.length <= maxLen ? value : value.substring(0, maxLen);

  CrosshairParams _clampParams(CrosshairParams p) => CrosshairParams(
        xPct: p.xPct.clamp(0.0, 100.0),
        yPct: p.yPct.clamp(0.0, 100.0),
        scale: p.scale.clamp(0.2, 3.0),
        angleDeg: p.angleDeg.clamp(-180.0, 180.0),
      );
}
