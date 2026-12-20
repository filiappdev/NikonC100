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
        final existing = Firebase.app();
        if (existing.options.projectId == projectId) {
          app = existing;
        } else {
          app = Firebase.apps.any((a) => a.name == 'nikonC100')
              ? Firebase.app('nikonC100')
              : await Firebase.initializeApp(
                  name: 'nikonC100',
                  options: options,
                );
        }
      } else if (!kIsWeb) {
        FirebaseApp? nativeApp;
        try {
          final candidate = await Firebase.initializeApp();
          if (candidate.options.projectId == projectId) {
            nativeApp = candidate;
          }
        } catch (_) {
          nativeApp = null;
        }
        if (nativeApp != null) {
          app = nativeApp;
        } else {
          app = await Firebase.initializeApp(
            name: Firebase.apps.isEmpty ? defaultFirebaseAppName : 'nikonC100',
            options: options,
          );
        }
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

    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile')
          ..setCustomParameters({'prompt': 'select_account'});
        final cred = await _auth!.signInWithPopup(provider);
        return cred.user;
      }

      // On Android & iOS use native GoogleSignIn (Google Play Services / ASWebAuthenticationSession),
      // avoiding embedded WebView flows that trigger Google 'action not permitted'.
      final googleSignIn = _createGoogleSignIn();
      try {
        await googleSignIn.signOut();
      } catch (_) {}

      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return null;

      final googleAuth = await googleUser.authentication;
      if (googleAuth.idToken == null && googleAuth.accessToken == null) {
        throw const FirebaseAuthFriendlyException(
          'Token Google non disponibile: verifica google-services.json e impronta SHA-1 su Firebase (rilievo-nc100-app).',
        );
      }

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final result = await _auth!.signInWithCredential(credential);
      return result.user;
    } on FirebaseAuthFriendlyException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      if (kDebugMode) {
        debugPrint('FirebaseAuthException (${e.code}): ${e.message}');
      }
      switch (e.code) {
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
        case 'web-context-canceled':
        case 'canceled':
          return null;
        case 'network-request-failed':
          throw const FirebaseAuthFriendlyException(
            'Connessione assente: controlla la rete e riprova.',
          );
        case 'operation-not-allowed':
          throw const FirebaseAuthFriendlyException(
            'Provider Google non abilitato in Firebase Authentication.',
          );
        case 'invalid-credential':
        case 'invalid-cert-hash':
          throw const FirebaseAuthFriendlyException(
            'Credenziale o impronta SHA-1 / SHA-256 non registrata su Firebase per com.filiappdev.app.rilievonic100.android.',
          );
        default:
          throw FirebaseAuthFriendlyException(
            'Errore accesso Google (${e.code}).',
          );
      }
    } on PlatformException catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleSignIn PlatformException (${e.code}): ${e.message}');
      }
      final codeLower = e.code.toLowerCase();
      final msgLower = (e.message ?? '').toLowerCase();
      if (codeLower == 'sign_in_canceled' ||
          codeLower == 'canceled' ||
          msgLower.contains('12501')) {
        return null;
      }
      if (codeLower == 'network_error' || msgLower.contains('apiexception: 7')) {
        throw const FirebaseAuthFriendlyException(
          'Connessione assente durante accesso Google.',
        );
      }
      if (codeLower == 'sign_in_failed' ||
          msgLower.contains('apiexception: 10') ||
          msgLower.contains('12500') ||
          msgLower.contains('developer_error')) {
        final hasWebClient =
            _oAuthClientId != null && _oAuthClientId!.isNotEmpty;
        throw FirebaseAuthFriendlyException(
          hasWebClient
              ? 'Google Sign-In Android (ApiException 10): registra SHA-1 della chiave release su Firebase (rilievo-nc100-app) per com.filiappdev.app.rilievonic100.android e rigenera google-services.json.'
              : 'APK compilato senza google-services.json valido (secret GOOGLE_SERVICES_JSON_BASE64 mancante o privo di Web Client ID su rilievo-nc100-app).',
        );
      }
      throw FirebaseAuthFriendlyException(
        'Accesso Google mobile non riuscito (${e.code}). Verifica SHA-1 e google-services.json su Firebase.',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Unexpected Google Sign-In error: $e');
      }
      throw FirebaseAuthFriendlyException(
        'Accesso Google non riuscito (${e.runtimeType}). Riprova.',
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
      final projId = (d['projectId'] as String?)?.trim().isNotEmpty == true
          ? (d['projectId'] as String)
          : ((d['localId'] as String?)?.trim().isNotEmpty == true
              ? (d['localId'] as String)
              : doc.id);
      final startCoords = (d['startCoordinates'] as String?) ?? '';
      return SurveyProject(
        id: projId,
        projectTitle: (d['projectTitle'] as String?) ?? '',
        surveyDateTime: (d['surveyDateTime'] as String?) ?? '',
        startCoordinates: startCoords,
        stations: SurveyStation.normalizeList(
          d['stations'],
          legacyStationName: d['stationName'] as String?,
          legacyStationHeight: (d['stationHeight'] as String?) ?? startCoords,
        ),
        distoModel: DistoModel.fromName(d['distoModel'] as String?),
        status: ProjectStatus.fromName(d['status'] as String?),
        createdAtMillis: (d['createdAtMillis'] as num?)?.toInt() ?? now,
        updatedAtMillis: (d['updatedAtMillis'] as num?)?.toInt() ?? now,
      );
    }).toList();
  }

  Future<void> saveOrUpdateCloudProject(
      String uid, SurveyProject project) async {
    if (!isReady) return;
    final safeId = _safeDocId(project.id);
    final ref = _db!.doc('users/$uid/projects/$safeId');
    final snap = await ref.get();
    final stationsPayload =
        (project.stations.isEmpty ? const [SurveyStation()] : project.stations)
            .take(20)
            .map((s) => s.copyWith(
                  name: _clip(s.name, 160),
                  height: _clip(s.height, 32),
                  groundElevation: _clip(s.groundElevation, 32),
                  planParams: s.planParams != null
                      ? _clampParams(s.planParams!)
                      : null,
                ).toMap())
            .toList();

    final payload = {
      'projectTitle': _clip(project.projectTitle, 160),
      'surveyDateTime': _clip(project.surveyDateTime, 64),
      'startCoordinates': _clip(project.startCoordinates, 96),
      'stations': stationsPayload,
      'distoModel': project.distoModel.wireName,
      'status': project.status.wireName,
      'updatedAtMillis': project.updatedAtMillis,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (snap.exists) {
      await ref.update(payload);
    } else {
      await ref.set({
        'ownerId': uid,
        'projectId': safeId,
        ...payload,
        'createdAtMillis': project.createdAtMillis,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteCloudProject(String uid, String projectId) async {
    if (!isReady) return;
    await _db!.doc('users/$uid/projects/${_safeDocId(projectId)}').delete();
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
      final measureVal = (d['measure'] as String?) ?? '';
      final hdVal = (d['hd'] as String?) ?? '';
      return SurveyPoint(
        id: (d['localId'] as num?)?.toInt() ?? 0,
        projectId: (d['projectId'] as String?) ?? 'proj_initial',
        timestampMillis: (d['timestampMillis'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        distoModel: DistoModel.fromName(d['distoModel'] as String?),
        measure: measureVal,
        ha: (d['ha'] as String?) ?? '',
        hd: hdVal.isNotEmpty ? hdVal : measureVal,
        vd: (d['vd'] as String?) ?? '',
        fromPoint: (d['fromPoint'] as String?) ?? '',
        toPoint: (d['toPoint'] as String?) ?? '',
        prismHeight: (d['prismHeight'] as String?) ?? '',
        notes: (d['notes'] as String?) ?? '',
        planIndex: normalizePlanIndex(rawPlanIndex),
        planParams: planMap != null ? CrosshairParams.fromMap(planMap) : null,
        refDaNotes: (d['refDaNotes'] as String?) ?? '',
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
    final hdOrMeasure = _clip(
      point.hd.trim().isNotEmpty ? point.hd : point.measure,
      32,
    );
    await _db!.doc('users/$uid/surveyPoints/pt_${point.id}').set({
      'ownerId': uid,
      'localId': point.id,
      'projectId': _safeDocId(point.projectId),
      'timestampMillis': point.timestampMillis,
      'distoModel': point.distoModel.wireName,
      'measure': hdOrMeasure,
      'ha': _clip(point.ha, 32),
      'hd': _clip(point.hd, 32),
      'vd': _clip(point.vd, 32),
      'fromPoint': _clip(point.fromPoint, 200),
      'toPoint': _clip(point.toPoint, 200),
      'prismHeight': _clip(point.prismHeight, 32),
      'notes': _clip(point.notes, 1000),
      'planIndex': normalizePlanIndex(point.planIndex),
      'planParams':
          point.planParams != null ? _clampParams(point.planParams!).toMap() : null,
      'refDaNotes': _clip(point.refDaNotes, 500),
      'refDaParams': _clampParams(point.refDaParams).toMap(),
      'refAParams': _clampParams(point.refAParams).toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateCloudPoint(String uid, SurveyPoint point) async {
    if (!isReady) return;
    final hdOrMeasure = _clip(
      point.hd.trim().isNotEmpty ? point.hd : point.measure,
      32,
    );
    await _db!.doc('users/$uid/surveyPoints/pt_${point.id}').update({
      'projectId': _safeDocId(point.projectId),
      'distoModel': point.distoModel.wireName,
      'measure': hdOrMeasure,
      'ha': _clip(point.ha, 32),
      'hd': _clip(point.hd, 32),
      'vd': _clip(point.vd, 32),
      'fromPoint': _clip(point.fromPoint, 200),
      'toPoint': _clip(point.toPoint, 200),
      'prismHeight': _clip(point.prismHeight, 32),
      'notes': _clip(point.notes, 1000),
      'planIndex': normalizePlanIndex(point.planIndex),
      'planParams':
          point.planParams != null ? _clampParams(point.planParams!).toMap() : null,
      'refDaNotes': _clip(point.refDaNotes, 500),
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
    final startCoords = (d['startCoordinates'] as String?) ?? '';
    final rawPref = d['themePreference'] as String?;
    final themePref = (rawPref != null && rawPref.isNotEmpty)
        ? ThemePreference.fromWire(rawPref)
        : (d.containsKey('isDarkTheme')
            ? ((d['isDarkTheme'] as bool? ?? false)
                ? ThemePreference.dark
                : ThemePreference.light)
            : ThemePreference.system);

    return SurveySettings(
      themePreference: themePref,
      isDarkTheme: themePref == ThemePreference.dark,
      projectTitle: (d['projectTitle'] as String?) ?? '',
      surveyDateTime: (d['surveyDateTime'] as String?) ?? '',
      startCoordinates: startCoords,
      stations: SurveyStation.normalizeList(
        d['stations'],
        legacyStationName: d['stationName'] as String?,
        legacyStationHeight: (d['stationHeight'] as String?) ?? startCoords,
      ),
      distoModel: DistoModel.fromName(d['distoModel'] as String?),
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
    final stationsPayload =
        (settings.stations.isEmpty ? const [SurveyStation()] : settings.stations)
            .take(20)
            .map((s) => s.copyWith(
                  name: _clip(s.name, 160),
                  height: _clip(s.height, 32),
                  groundElevation: _clip(s.groundElevation, 32),
                  planParams: s.planParams != null
                      ? _clampParams(s.planParams!)
                      : null,
                ).toMap())
            .toList();

    final updateData = {
      'projectTitle': _clip(settings.projectTitle, 160),
      'surveyDateTime': _clip(settings.surveyDateTime, 64),
      'startCoordinates': _clip(settings.startCoordinates, 96),
      'stations': stationsPayload,
      'distoModel': settings.distoModel.wireName,
      'themePreference': settings.themePreference.wireName,
      'isDarkTheme': settings.isDarkTheme,
      'activeProjectId': _safeDocId(settings.activeProjectId),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (snap.exists) {
      await ref.update(updateData);
    } else {
      await ref.set({
        'ownerId': uid,
        ...updateData,
      });
    }
  }

  String _safeDocId(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final clipped = clean.length > 128 ? clean.substring(0, 128) : clean;
    return clipped.isEmpty ? 'proj_initial' : clipped;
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
