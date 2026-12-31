import 'dart:async';
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../data/survey_repository.dart';
import '../models/survey_models.dart';
import '../services/crosshair_renderer.dart';
import '../services/disto_ocr_processor.dart';
import '../services/export_manager.dart';
import '../services/firebase_sync_service.dart';
import '../services/survey_geometry.dart';
import '../services/voice_dictation_service.dart';

class SurveyViewModel extends ChangeNotifier {
  SurveyViewModel({
    required SurveyRepository repository,
    required DistoOcrProcessor ocrProcessor,
    required ExportManager exportManager,
    required VoiceDictationService voiceService,
    required FirebaseSyncService firebaseSync,
  })  : _repository = repository,
        _ocrProcessor = ocrProcessor,
        _exportManager = exportManager,
        _voiceService = voiceService,
        _firebaseSync = firebaseSync;

  final SurveyRepository _repository;
  final DistoOcrProcessor _ocrProcessor;
  final ExportManager _exportManager;
  final VoiceDictationService _voiceService;
  final FirebaseSyncService _firebaseSync;

  final StreamController<String> _messagesController =
      StreamController<String>.broadcast();
  Stream<String> get messages => _messagesController.stream;

  List<SurveyProject> _projects = const [];
  List<SurveyPoint> _allPoints = const [];
  SurveySettings _settings = const SurveySettings();
  PhotoSource _photoSource = PhotoSource.camera;
  SurveyDraftState _draft = const SurveyDraftState();
  bool _isOcrRunning = false;
  bool _isExporting = false;
  bool _isAuthBusy = false;
  bool _isSyncingFromCloud = false;
  bool _isLocating = false;
  int _ocrRunId = 0;
  VoiceField? _listeningField;
  CrosshairEditTarget? _crosshairTarget;
  PlanEditTarget? _planTarget;
  User? _authUser;
  StreamSubscription<User?>? _authSub;
  Timer? _cloudSettingsTimer;
  Timer? _cloudProjectTimer;

  List<SurveyProject> get projects {
    final copy = [..._projects];
    copy.sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return copy;
  }

  SurveyProject get activeProject {
    final id = _settings.activeProjectId;
    return _projects.firstWhere(
      (p) => p.id == id,
      orElse: () => _projects.isNotEmpty
          ? _projects.first
          : SurveyProject(
              id: id,
              projectTitle: _settings.projectTitle,
              surveyDateTime: _settings.surveyDateTime,
              startCoordinates: _settings.startCoordinates,
              stations: _settings.stations,
              distoModel: _settings.distoModel,
              createdAtMillis: DateTime.now().millisecondsSinceEpoch,
              updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
            ),
    );
  }

  List<SurveyStation> get stations => activeProject.stations.isNotEmpty
      ? activeProject.stations
      : const [SurveyStation()];

  List<SurveyPoint> get points {
    final activeId = activeProject.id;
    return _allPoints.where((pt) => pt.projectId == activeId).toList();
  }

  SurveyGeometryResult get geometry =>
      computeSurveyGeometry(points, stations);

  Map<String, int> get pointCountsByProject {
    final counts = <String, int>{};
    for (final pt in _allPoints) {
      counts[pt.projectId] = (counts[pt.projectId] ?? 0) + 1;
    }
    return counts;
  }

  SurveySettings get settings => _settings;
  PhotoSource get photoSource => _photoSource;
  SurveyDraftState get draft => _draft;
  bool get isOcrRunning => _isOcrRunning;
  bool get isExporting => _isExporting;
  bool get isAuthBusy => _isAuthBusy;
  bool get isLocating => _isLocating;
  VoiceField? get listeningField => _listeningField;
  CrosshairEditTarget? get crosshairTarget => _crosshairTarget;
  PlanEditTarget? get planTarget => _planTarget;
  String? get userId => _authUser?.uid;
  String? get userEmail => _authUser?.email;
  String? get userDisplayName => _authUser?.displayName;
  String? get userPhotoUrl => _authUser?.photoURL;
  String? get cloudProjectId => _firebaseSync.projectId;

  ThemeMode get themeMode {
    switch (_settings.themePreference) {
      case ThemePreference.light:
        return ThemeMode.light;
      case ThemePreference.dark:
        return ThemeMode.dark;
      case ThemePreference.system:
        return ThemeMode.system;
    }
  }

  String _defaultFromPointForProject(SurveyProject project) {
    final first = project.stations.isNotEmpty ? project.stations.first : null;
    if (first != null && first.name.trim().isNotEmpty) {
      return first.name.trim();
    }
    return 'STAZIONE 1';
  }

  Future<void> init() async {
    final boot = await _repository.bootstrapWorkspaceStorage();
    _settings = boot.settings;
    _photoSource = boot.photoSource;
    _projects = boot.projects;
    _allPoints = boot.points;

    final current = activeProject;
    _settings = _settings.copyWith(
      projectTitle: current.projectTitle,
      surveyDateTime: current.surveyDateTime.trim().isNotEmpty
          ? current.surveyDateTime
          : _settings.surveyDateTime,
      startCoordinates: current.startCoordinates,
      stations: current.stations,
      distoModel: current.distoModel,
      activeProjectId: current.id,
    );
    _draft = SurveyDraftState(
      fromPoint: _defaultFromPointForProject(current),
    );
    notifyListeners();

    if (_settings.startCoordinates.trim().isEmpty) {
      unawaited(captureStartCoordinates(quiet: true));
    }

    await _firebaseSync.initialize();
    _authUser = _firebaseSync.currentUser;
    _authSub = _firebaseSync.authStateChanges.listen((user) {
      _authUser = user;
      notifyListeners();
      if (user != null) {
        _syncFromCloud(user.uid);
      }
    });
    if (_authUser != null) {
      await _syncFromCloud(_authUser!.uid);
    }
  }

  Future<void> _syncFromCloud(String uid) async {
    if (_isSyncingFromCloud) return;
    _isSyncingFromCloud = true;
    try {
      final cloudProjects = await _firebaseSync.loadCloudProjects(uid);
      final localProjectsById = {for (final p in _projects) p.id: p};
      final mergedProjects = <SurveyProject>[];

      for (final cp in cloudProjects) {
        final local = localProjectsById[cp.id];
        if (local != null) {
          final useLocalMeta = local.updatedAtMillis > cp.updatedAtMillis;
          final merged = cp.copyWith(
            projectTitle: useLocalMeta ? local.projectTitle : cp.projectTitle,
            surveyDateTime:
                useLocalMeta ? local.surveyDateTime : cp.surveyDateTime,
            startCoordinates:
                useLocalMeta ? local.startCoordinates : cp.startCoordinates,
            distoModel: useLocalMeta ? local.distoModel : cp.distoModel,
            stations: useLocalMeta ? local.stations : cp.stations,
            plan1ImgPath: local.plan1ImgPath,
            plan2ImgPath: local.plan2ImgPath,
            planImgPaths: local.planImgPaths,
            updatedAtMillis:
                useLocalMeta ? local.updatedAtMillis : cp.updatedAtMillis,
            status: useLocalMeta ? local.status : cp.status,
          );
          await _repository.saveProject(merged);
          mergedProjects.add(merged);
        } else {
          await _repository.saveProject(cp);
          mergedProjects.add(cp);
        }
      }

      final cloudProjIds = {for (final p in cloudProjects) p.id};
      for (final lp in _projects) {
        if (!cloudProjIds.contains(lp.id)) {
          mergedProjects.add(lp);
          unawaited(_firebaseSync.saveOrUpdateCloudProject(uid, lp));
        }
      }
      if (mergedProjects.isNotEmpty) {
        _projects = mergedProjects;
      }

      final cloudSettings = await _firebaseSync.loadCloudSettings(uid);
      if (cloudSettings != null) {
        final targetActiveId = _projects.any(
          (p) => p.id == cloudSettings.activeProjectId,
        )
            ? cloudSettings.activeProjectId
            : _settings.activeProjectId;
        final active = _projects.firstWhere(
          (p) => p.id == targetActiveId,
          orElse: () => activeProject,
        );

        final keepLocalTheme =
            _settings.themePreference != ThemePreference.system
                ? _settings.themePreference
                : cloudSettings.themePreference;

        _settings = cloudSettings.copyWith(
          themePreference: keepLocalTheme,
          isDarkTheme: keepLocalTheme == ThemePreference.dark,
          activeProjectId: active.id,
          projectTitle: active.projectTitle,
          surveyDateTime: active.surveyDateTime.trim().isNotEmpty
              ? active.surveyDateTime
              : _settings.surveyDateTime,
          startCoordinates: active.startCoordinates.trim().isNotEmpty
              ? active.startCoordinates
              : _settings.startCoordinates,
          stations: active.stations,
          distoModel: active.distoModel,
        );
        await _repository.setThemePreference(_settings.themePreference);
        await _repository.setActiveProjectId(_settings.activeProjectId);
        await _repository.setProjectTitle(_settings.projectTitle);
        await _repository.setSurveyDateTime(_settings.surveyDateTime);
        await _repository.setStartCoordinates(_settings.startCoordinates);
        await _repository.setStations(_settings.stations);
        await _repository.setDistoModel(_settings.distoModel);
      } else {
        await _firebaseSync.saveCloudSettings(uid, _settings);
      }

      final cloudPoints = await _firebaseSync.loadCloudPoints(uid);
      final localById = {for (final p in _allPoints) p.id: p};
      final cloudIds = {for (final p in cloudPoints) p.id};

      final mergedCloud = <SurveyPoint>[];
      for (final cp in cloudPoints) {
        final local = localById[cp.id];
        if (local != null) {
          mergedCloud.add(
            cp.copyWith(
              screenImgPath: local.screenImgPath,
              refDaImgPath: local.refDaImgPath,
              refDaRawPath: local.refDaRawPath,
              refAImgPath: local.refAImgPath,
              refARawPath: local.refARawPath,
            ),
          );
        } else {
          await _repository.upsertPoint(cp);
          mergedCloud.add(cp);
        }
      }

      final localOnly =
          _allPoints.where((lp) => !cloudIds.contains(lp.id)).toList();
      for (final lp in localOnly) {
        unawaited(_firebaseSync.saveCloudPoint(uid, lp));
      }

      final combined = [...mergedCloud, ...localOnly]
        ..sort((a, b) {
          final cmp = a.timestampMillis.compareTo(b.timestampMillis);
          return cmp != 0 ? cmp : a.id.compareTo(b.id);
        });

      if (combined.isNotEmpty) {
        _allPoints = combined;
      }
      notifyListeners();
    } catch (_) {
      // keep local data intact if offline
    } finally {
      _isSyncingFromCloud = false;
    }
  }

  void notifyMessage(String message) {
    if (!_messagesController.isClosed) {
      _messagesController.add(message);
    }
  }

  Future<void> signInWithGoogle() async {
    if (_isAuthBusy) return;
    _isAuthBusy = true;
    notifyListeners();
    try {
      final user = await _firebaseSync.signInWithGoogle();
      if (user != null) {
        notifyMessage(
          'Connesso come ${user.email ?? user.displayName ?? 'utente Google'}',
        );
      } else {
        notifyMessage('Accesso con Google annullato.');
      }
    } on FirebaseAuthFriendlyException catch (e) {
      notifyMessage(e.message);
    } catch (_) {
      notifyMessage('Accesso Google non riuscito. Riprova.');
    } finally {
      _isAuthBusy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await _firebaseSync.signOut();
    notifyMessage('Disconnesso dal cloud.');
  }

  void _updateActiveProject(SurveyProject Function(SurveyProject cur) updater) {
    final current = activeProject;
    final updated = updater(current).copyWith(
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    final idx = _projects.indexWhere((p) => p.id == updated.id);
    if (idx >= 0) {
      final next = [..._projects];
      next[idx] = updated;
      _projects = next;
    } else {
      _projects = [updated, ..._projects];
    }
    _settings = _settings.copyWith(
      activeProjectId: updated.id,
      projectTitle: updated.projectTitle,
      surveyDateTime: updated.surveyDateTime,
      startCoordinates: updated.startCoordinates,
      stations: updated.stations,
      distoModel: updated.distoModel,
    );
    notifyListeners();

    unawaited(_repository.saveProject(updated));
    _scheduleCloudProjectSave(updated);
    _scheduleCloudSettingsSave();
  }

  void _scheduleCloudProjectSave(SurveyProject project) {
    final uid = _authUser?.uid;
    if (uid == null) return;
    _cloudProjectTimer?.cancel();
    _cloudProjectTimer = Timer(const Duration(milliseconds: 900), () {
      _firebaseSync.saveOrUpdateCloudProject(uid, project);
    });
  }

  void setProjectTitle(String title) {
    _repository.setProjectTitle(title);
    _updateActiveProject((cur) => cur.copyWith(projectTitle: title));
  }

  void setSurveyDateTime(String dateTime) {
    _repository.setSurveyDateTime(dateTime);
    _updateActiveProject((cur) => cur.copyWith(surveyDateTime: dateTime));
  }

  void refreshSurveyDateTime() {
    final now = formatLocalDateTimeInput();
    setSurveyDateTime(now);
    notifyMessage('Data e ora rilievo aggiornate.');
  }

  void setStartCoordinates(String coords) {
    _repository.setStartCoordinates(coords);
    _updateActiveProject((cur) => cur.copyWith(startCoordinates: coords));
  }

  // --- STAZIONI DINAMICHE (1..20) + SIMBOLO ROSSO ---
  void updateStation(
    int index, {
    String? name,
    String? height,
    String? groundElevation,
  }) {
    final current = [...stations];
    if (index < 0 || index >= current.length) return;
    final prevName = current[index].name.trim();
    final updated = current[index].copyWith(
      name: name ?? current[index].name,
      height: height ?? current[index].height,
      groundElevation: groundElevation ?? current[index].groundElevation,
    );
    current[index] = updated;
    unawaited(_repository.setStations(current));
    _updateActiveProject((cur) => cur.copyWith(stations: current));

    if (index == 0 && name != null) {
      final draftFrom = _draft.fromPoint.trim();
      if (draftFrom.isEmpty ||
          draftFrom == 'STAZIONE 1' ||
          draftFrom == prevName) {
        _draft = _draft.copyWith(
          fromPoint: name.trim().isNotEmpty ? name.trim() : 'STAZIONE 1',
        );
        notifyListeners();
      }
    }
  }

  void addStation() {
    final current = [...stations];
    if (current.length >= 20) {
      notifyMessage('Massimo 20 stazioni per rilievo.');
      return;
    }
    current.add(const SurveyStation());
    unawaited(_repository.setStations(current));
    _updateActiveProject((cur) => cur.copyWith(stations: current));
  }

  void removeStation(int index) {
    final current = [...stations];
    if (current.length <= 1) {
      current[0] = const SurveyStation();
    } else if (index >= 0 && index < current.length) {
      current.removeAt(index);
    }
    unawaited(_repository.setStations(current));
    _updateActiveProject((cur) => cur.copyWith(stations: current));
  }

  void openStationPlanMarker(int stationIndex, {int? preferredPlan}) {
    final cur = activeProject;
    final plans = cur.effectivePlans;
    final list = stations;
    if (stationIndex < 0 || stationIndex >= list.length) return;
    final st = list[stationIndex];

    var firstUploaded = 1;
    for (var i = 0; i < plans.length; i++) {
      final p = plans[i];
      if (p != null && p.isNotEmpty) {
        firstUploaded = i + 1;
        break;
      }
    }

    var targetPlan = preferredPlan != null
        ? normalizePlanIndex(preferredPlan, plans.length)
        : (st.planParams != null
            ? normalizePlanIndex(st.planIndex, plans.length)
            : firstUploaded);
    var planImg = cur.planImageAt(targetPlan);
    if (planImg == null) {
      final altIdx = plans.indexWhere((p) => p != null && p.isNotEmpty);
      if (altIdx >= 0) {
        targetPlan = altIdx + 1;
        planImg = plans[altIdx];
      } else {
        notifyMessage('Carica prima almeno una planimetria (Plan 1 o Plan 2).');
        return;
      }
    }

    final geom = geometry;
    final computedZ =
        stationIndex < geom.stations.length ? geom.stations[stationIndex].z : null;
    final subLabel = formatStationGroundQuotaLabel(st, computedZ);

    _planTarget = PlanEditTarget(
      planIndex: targetPlan,
      planImgPath: planImg!,
      labelText: st.name.trim().isNotEmpty
          ? st.name.trim()
          : 'STAZIONE ${stationIndex + 1}',
      subLabel: subLabel,
      initialParams: st.planParams,
      existingMarkers: _existingMarkersForPlan(
        targetPlan,
        excludeStationIndex: stationIndex,
      ),
      stationIndex: stationIndex,
      markerColor: PlanMarkerColor.red,
      kind: PlanMarkerKind.station,
      availablePlans: plans,
    );
    notifyListeners();
  }

  Future<void> captureStartCoordinates({bool quiet = false}) async {
    if (_isLocating) return;
    _isLocating = true;
    notifyListeners();
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!quiet) {
          notifyMessage('GPS disattivato sul dispositivo.');
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!quiet) {
          notifyMessage(
            'Permesso posizione negato: abilita il GPS o inserisci a mano.',
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final formatted =
          '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
      setStartCoordinates(formatted);
      if (!quiet) {
        notifyMessage(
          'Coordinate acquisite: $formatted (±${pos.accuracy.round()} m)',
        );
      }
    } catch (_) {
      if (!quiet) {
        notifyMessage('Impossibile rilevare le coordinate GPS.');
      }
    } finally {
      _isLocating = false;
      notifyListeners();
    }
  }

  void setDistoModel(DistoModel model) {
    _settings = _settings.copyWith(distoModel: model);
    notifyListeners();
    _repository.setDistoModel(model);
    _updateActiveProject((cur) => cur.copyWith(distoModel: model));
  }

  void setPhotoSource(PhotoSource source) {
    _photoSource = source;
    notifyListeners();
    _repository.setPhotoSource(source);
  }

  void setThemePreference(ThemePreference pref) {
    _settings = _settings.copyWith(
      themePreference: pref,
      isDarkTheme: pref == ThemePreference.dark,
    );
    notifyListeners();
    _repository.setThemePreference(pref);
    _scheduleCloudSettingsSave();
  }

  void toggleDarkThemeFromContext(Brightness currentPlatformBrightness) {
    final currentlyDark = switch (_settings.themePreference) {
      ThemePreference.dark => true,
      ThemePreference.light => false,
      ThemePreference.system => currentPlatformBrightness == Brightness.dark,
    };
    setThemePreference(currentlyDark ? ThemePreference.light : ThemePreference.dark);
  }

  void toggleDarkTheme() {
    final next = _settings.isDarkTheme
        ? ThemePreference.light
        : ThemePreference.dark;
    setThemePreference(next);
  }

  void _scheduleCloudSettingsSave() {
    final uid = _authUser?.uid;
    if (uid == null) return;
    _cloudSettingsTimer?.cancel();
    _cloudSettingsTimer = Timer(const Duration(milliseconds: 1200), () {
      _firebaseSync.saveCloudSettings(uid, _settings);
    });
  }

  // --- PLANIMETRIE DINAMICHE (2..20) + SIMBOLI STAZIONE (ROSSO) / PUNTO (BLU) ---
  Future<void> onPlanPhotoPicked(
    int planNumber,
    String sourcePath, {
    Uint8List? bytes,
  }) async {
    final safeNum = normalizePlanIndex(planNumber, kMaxPlanCount);
    final savedPath = await _repository.copyAndNormalizeFileToJpeg(
      sourcePath: sourcePath,
      sourceBytes: bytes,
      prefix: 'plan_$safeNum',
      maxDimension: 2048,
      quality: 90,
    );
    if (savedPath == null) {
      notifyMessage(
        'Impossibile caricare la foto per Planimetria $safeNum.',
      );
      return;
    }

    final current = activeProject;
    final nextPlans = [...current.effectivePlans];
    while (nextPlans.length < safeNum) {
      nextPlans.add(null);
    }
    final oldPath = nextPlans[safeNum - 1];
    if (oldPath != null && oldPath != savedPath) {
      unawaited(_repository.deleteFileIfExists(oldPath));
    }
    nextPlans[safeNum - 1] = savedPath;

    _updateActiveProject((cur) => cur.copyWith(planImgPaths: nextPlans));
    notifyMessage('Planimetria $safeNum caricata.');
  }

  Future<void> removePlanPhoto(int planNumber) async {
    final current = activeProject;
    final nextPlans = [...current.effectivePlans];
    final idx = planNumber - 1;
    if (idx < 0 || idx >= nextPlans.length) return;
    final oldPath = nextPlans[idx];
    nextPlans[idx] = null;
    _updateActiveProject((cur) => cur.copyWith(planImgPaths: nextPlans));
    await _repository.deleteFileIfExists(oldPath);
    notifyMessage('Planimetria $planNumber rimossa.');
  }

  void addPlanSlot() {
    final cur = activeProject;
    final plans = [...cur.effectivePlans];
    if (plans.length >= kMaxPlanCount) {
      notifyMessage('Massimo $kMaxPlanCount planimetrie per progetto.');
      return;
    }
    plans.add(null);
    _updateActiveProject((c) => c.copyWith(planImgPaths: plans));
    notifyMessage('Aggiunta Planimetria ${plans.length}.');
  }

  Future<void> removePlanSlot(int planNumber) async {
    final cur = activeProject;
    final plans = [...cur.effectivePlans];
    if (planNumber <= kDefaultPlanCount || planNumber > plans.length) return;

    final removedPath = plans[planNumber - 1];
    plans.removeAt(planNumber - 1);
    if (removedPath != null && removedPath.isNotEmpty) {
      unawaited(_repository.deleteFileIfExists(removedPath));
    }

    final nextStations = stations.map((st) {
      if (st.planIndex == planNumber) {
        return st.copyWith(planIndex: 1, clearPlanParams: true);
      }
      if (st.planIndex > planNumber) {
        return st.copyWith(planIndex: st.planIndex - 1);
      }
      return st;
    }).toList();

    final modifiedPoints = <SurveyPoint>[];
    _allPoints = _allPoints.map((pt) {
      if (pt.projectId != cur.id) return pt;
      if (pt.planIndex == planNumber) {
        final upd = pt.copyWith(planIndex: 1, clearPlanParams: true);
        modifiedPoints.add(upd);
        return upd;
      }
      if (pt.planIndex > planNumber) {
        final upd = pt.copyWith(planIndex: pt.planIndex - 1);
        modifiedPoints.add(upd);
        return upd;
      }
      return pt;
    }).toList();

    if (_draft.planIndex == planNumber) {
      _draft = _draft.copyWith(planIndex: 1, clearPlanParams: true);
    } else if (_draft.planIndex > planNumber) {
      _draft = _draft.copyWith(planIndex: _draft.planIndex - 1);
    }

    unawaited(_repository.setStations(nextStations));
    _updateActiveProject(
      (c) => c.copyWith(stations: nextStations, planImgPaths: plans),
    );

    final uid = _authUser?.uid;
    for (final pt in modifiedPoints) {
      unawaited(_repository.updatePoint(pt));
      if (uid != null) {
        unawaited(_firebaseSync.updateCloudPoint(uid, pt));
      }
    }
    notifyMessage('Planimetria $planNumber rimossa.');
  }

  void setDraftPlanIndex(int planIndex) {
    final normalized = normalizePlanIndex(
      planIndex,
      activeProject.effectivePlans.length,
    );
    if (_draft.planIndex == normalized) return;
    _draft = _draft.copyWith(planIndex: normalized, clearPlanParams: true);
    notifyListeners();
  }

  List<PlanExistingMarker> _existingMarkersForPlan(
    int planIndex, {
    int? excludePointId,
    int? excludeStationIndex,
  }) {
    final list = <PlanExistingMarker>[];
    final geom = geometry;
    final stList = stations;
    final maxPlans = activeProject.effectivePlans.length;

    for (var i = 0; i < stList.length; i++) {
      if (i == excludeStationIndex) continue;
      final st = stList[i];
      if (st.planParams != null &&
          normalizePlanIndex(st.planIndex, maxPlans) == planIndex) {
        final z = i < geom.stations.length ? geom.stations[i].z : null;
        list.add(
          PlanExistingMarker(
            id: -1000 - i,
            code: 'ST${i + 1}',
            label: st.name.trim().isNotEmpty ? st.name.trim() : 'STAZIONE ${i + 1}',
            subLabel: formatStationGroundQuotaLabel(st, z),
            params: st.planParams!,
            color: PlanMarkerColor.red,
            kind: PlanMarkerKind.station,
          ),
        );
      }
    }

    final pts = points;
    for (var idx = 0; idx < pts.length; idx++) {
      final pt = pts[idx];
      if (pt.id == excludePointId) continue;
      if (normalizePlanIndex(pt.planIndex, maxPlans) == planIndex &&
          pt.planParams != null) {
        final code = 'P${(idx + 1).toString().padLeft(2, '0')}';
        final pose = idx < geom.points.length ? geom.points[idx] : null;
        final subLabel = pose != null
            ? formatRelGroundQuotaLabel(pose.relGroundElevation)
            : '';
        list.add(
          PlanExistingMarker(
            id: pt.id,
            code: code,
            label: pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code,
            subLabel: subLabel,
            params: pt.planParams!,
            color: PlanMarkerColor.blue,
            kind: PlanMarkerKind.point,
          ),
        );
      }
    }
    return list;
  }

  bool openPlanMarkerEditorForDraft() {
    final cur = activeProject;
    final plans = cur.effectivePlans;
    final planIdx = normalizePlanIndex(_draft.planIndex, plans.length);
    final planImg = cur.planImageAt(planIdx);
    if (planImg == null) {
      return false;
    }
    final relZ = computePointRelGroundElevation(
      vdStr: _draft.vd,
      prismHeightStr: _draft.prismHeight,
      fromPointStr: _draft.fromPoint,
      stations: stations,
      computedStations: geometry.stations,
    );
    _planTarget = PlanEditTarget(
      planIndex: planIdx,
      planImgPath: planImg,
      labelText: _draft.toPoint.trim().isNotEmpty ? _draft.toPoint.trim() : 'Punto',
      subLabel: formatRelGroundQuotaLabel(relZ),
      initialParams: _draft.planParams,
      existingMarkers: _existingMarkersForPlan(planIdx),
      markerColor: PlanMarkerColor.blue,
      kind: PlanMarkerKind.point,
      availablePlans: plans,
    );
    notifyListeners();
    return true;
  }

  void openPlanMarkerEditorForPoint(SurveyPoint point) {
    final cur = activeProject;
    final plans = cur.effectivePlans;
    final planIdx = normalizePlanIndex(point.planIndex, plans.length);
    final planImg = cur.planImageAt(planIdx);
    if (planImg == null) {
      notifyMessage(
        'Carica prima la Planimetria $planIdx nella prima parte.',
      );
      return;
    }
    final idx = points.indexWhere((p) => p.id == point.id);
    final geom = geometry;
    final pose =
        (idx >= 0 && idx < geom.points.length) ? geom.points[idx] : null;
    final relZ = pose?.relGroundElevation ??
        computePointRelGroundElevation(
          vdStr: point.vd,
          prismHeightStr: point.prismHeight,
          fromPointStr: point.fromPoint,
          stations: stations,
          computedStations: geom.stations,
        );
    _planTarget = PlanEditTarget(
      planIndex: planIdx,
      planImgPath: planImg,
      labelText: point.toPoint.trim().isNotEmpty
          ? point.toPoint.trim()
          : 'P${(idx >= 0 ? idx + 1 : 1).toString().padLeft(2, '0')}',
      subLabel: formatRelGroundQuotaLabel(relZ),
      initialParams: point.planParams,
      existingMarkers: _existingMarkersForPlan(
        planIdx,
        excludePointId: point.id,
      ),
      existingPointId: point.id,
      markerColor: PlanMarkerColor.blue,
      kind: PlanMarkerKind.point,
      availablePlans: plans,
    );
    notifyListeners();
  }

  void switchPlanEditorIndex(int newPlanIndex) {
    final target = _planTarget;
    if (target == null) return;
    final cur = activeProject;
    final plans = cur.effectivePlans;
    final normalized = normalizePlanIndex(newPlanIndex, plans.length);
    if (target.planIndex == normalized) return;
    final nextImg = cur.planImageAt(normalized);
    if (nextImg == null) return;

    _planTarget = PlanEditTarget(
      planIndex: normalized,
      planImgPath: nextImg,
      labelText: target.labelText,
      subLabel: target.subLabel,
      initialParams: kDefaultPlanCrosshairParams,
      existingMarkers: _existingMarkersForPlan(
        normalized,
        excludePointId: target.existingPointId,
        excludeStationIndex: target.stationIndex,
      ),
      existingPointId: target.existingPointId,
      stationIndex: target.stationIndex,
      markerColor: target.markerColor,
      kind: target.resolvedKind,
      availablePlans: plans,
    );
    notifyListeners();
  }

  void clearDraftPlanMarker() {
    _draft = _draft.copyWith(clearPlanParams: true);
    notifyListeners();
  }

  void dismissPlanEditor() {
    _planTarget = null;
    notifyListeners();
  }

  Future<void> confirmPlanEdit(
    PlanEditTarget target,
    CrosshairParams params,
  ) async {
    if (target.stationIndex != null) {
      final list = [...stations];
      final stIdx = target.stationIndex!;
      if (stIdx >= 0 && stIdx < list.length) {
        list[stIdx] = list[stIdx].copyWith(
          planIndex: target.planIndex,
          planParams: params,
        );
        unawaited(_repository.setStations(list));
        _updateActiveProject((cur) => cur.copyWith(stations: list));
        notifyMessage(
          'Simbolo rosso stazione ${stIdx + 1} salvato su Planimetria ${target.planIndex}.',
        );
      }
    } else if (target.existingPointId != null) {
      final found = _allPoints.where((p) => p.id == target.existingPointId);
      if (found.isNotEmpty) {
        final updated = found.first.copyWith(
          planIndex: target.planIndex,
          planParams: params,
        );
        await updatePoint(updated);
      }
    } else {
      _draft = _draft.copyWith(
        planIndex: target.planIndex,
        planParams: params,
      );
      notifyListeners();
      notifyMessage(
        'Posizione salvata su Planimetria ${target.planIndex}.',
      );
    }
    _planTarget = null;
    notifyListeners();
  }

  Future<void> removePlanMarkerForTarget(PlanEditTarget target) async {
    if (target.stationIndex != null) {
      final list = [...stations];
      final stIdx = target.stationIndex!;
      if (stIdx >= 0 && stIdx < list.length) {
        list[stIdx] = list[stIdx].copyWith(clearPlanParams: true);
        unawaited(_repository.setStations(list));
        _updateActiveProject((cur) => cur.copyWith(stations: list));
      }
    } else if (target.existingPointId != null) {
      final found = _allPoints.where((p) => p.id == target.existingPointId);
      if (found.isNotEmpty) {
        await updatePoint(found.first.copyWith(clearPlanParams: true));
      }
    } else {
      _draft = _draft.copyWith(clearPlanParams: true);
    }
    _planTarget = null;
    notifyListeners();
  }

  // --- PROJECT LIFECYCLE ---
  void finishCurrentProject() {
    if (activeProject.status == ProjectStatus.closed) {
      notifyMessage('Il progetto è già chiuso e salvato in memoria.');
      return;
    }
    _updateActiveProject((cur) => cur.copyWith(status: ProjectStatus.closed));
    notifyMessage(
      'Progetto chiuso e salvato in memoria. Puoi aprirne uno nuovo o riaprirlo con Modifica.',
    );
  }

  Future<void> createNewProject() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final newId = 'proj_$now';
    final nowDate = formatLocalDateTimeInput();
    const initialStations = [SurveyStation()];
    final newProj = SurveyProject(
      id: newId,
      projectTitle: '',
      surveyDateTime: nowDate,
      startCoordinates: '',
      stations: initialStations,
      distoModel: _settings.distoModel,
      status: ProjectStatus.active,
      createdAtMillis: now,
      updatedAtMillis: now,
    );

    await _repository.saveProject(newProj);
    _projects = [newProj, ..._projects];
    _settings = _settings.copyWith(
      activeProjectId: newId,
      projectTitle: '',
      surveyDateTime: nowDate,
      startCoordinates: '',
      stations: initialStations,
    );
    await _repository.setActiveProjectId(newId);
    await _repository.setProjectTitle('');
    await _repository.setSurveyDateTime(nowDate);
    await _repository.setStartCoordinates('');
    await _repository.setStations(initialStations);
    _draft = SurveyDraftState(fromPoint: _defaultFromPointForProject(newProj));
    notifyListeners();

    final uid = _authUser?.uid;
    if (uid != null) {
      unawaited(_firebaseSync.saveOrUpdateCloudProject(uid, newProj));
      _scheduleCloudSettingsSave();
    }
    unawaited(captureStartCoordinates(quiet: true));
    notifyMessage('Nuovo progetto avviato!');
  }

  Future<void> selectProject(
    String projectId, {
    bool unlockIfClosed = false,
  }) async {
    final idx = _projects.indexWhere((p) => p.id == projectId);
    if (idx < 0) return;
    var target = _projects[idx];
    if (unlockIfClosed && target.status == ProjectStatus.closed) {
      target = target.copyWith(
        status: ProjectStatus.active,
        updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
      final next = [..._projects];
      next[idx] = target;
      _projects = next;
      await _repository.saveProject(target);
      final uid = _authUser?.uid;
      if (uid != null) {
        unawaited(_firebaseSync.saveOrUpdateCloudProject(uid, target));
      }
    }

    _settings = _settings.copyWith(
      activeProjectId: target.id,
      projectTitle: target.projectTitle,
      surveyDateTime: target.surveyDateTime,
      startCoordinates: target.startCoordinates,
      stations: target.stations,
      distoModel: target.distoModel,
    );
    _draft = SurveyDraftState(fromPoint: _defaultFromPointForProject(target));
    await _repository.setActiveProjectId(target.id);
    await _repository.setProjectTitle(target.projectTitle);
    await _repository.setSurveyDateTime(target.surveyDateTime);
    await _repository.setStartCoordinates(target.startCoordinates);
    await _repository.setStations(target.stations);
    await _repository.setDistoModel(target.distoModel);
    _scheduleCloudSettingsSave();
    notifyListeners();

    final title = target.projectTitle.trim().isEmpty
        ? 'Senza nome'
        : target.projectTitle.trim();
    notifyMessage(
      target.status == ProjectStatus.closed
          ? 'Progetto "$title" aperto in sola lettura.'
          : 'Progetto "$title" riaperto per modifica.',
    );
  }

  Future<void> unlockCurrentProject() async {
    await selectProject(activeProject.id, unlockIfClosed: true);
  }

  Future<void> deleteProject(String projectId) async {
    final targetIdx = _projects.indexWhere((p) => p.id == projectId);
    if (targetIdx < 0) return;
    final targetProj = _projects[targetIdx];
    final targetPoints =
        _allPoints.where((pt) => pt.projectId == projectId).toList();
    final pointIds = targetPoints.map((pt) => pt.id).toList();

    await _repository.deleteProjectAndPoints(targetProj, targetPoints);
    final uid = _authUser?.uid;
    if (uid != null) {
      if (pointIds.isNotEmpty) {
        unawaited(_firebaseSync.clearCloudPoints(uid, pointIds));
      }
      unawaited(_firebaseSync.deleteCloudProject(uid, projectId));
    }

    var remainingProjects =
        _projects.where((p) => p.id != projectId).toList();
    _allPoints = _allPoints.where((pt) => pt.projectId != projectId).toList();

    if (remainingProjects.isEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final fallback = SurveyProject(
        id: 'proj_$now',
        projectTitle: '',
        surveyDateTime: formatLocalDateTimeInput(),
        startCoordinates: '',
        stations: const [SurveyStation()],
        distoModel: _settings.distoModel,
        status: ProjectStatus.active,
        createdAtMillis: now,
        updatedAtMillis: now,
      );
      await _repository.saveProject(fallback);
      if (uid != null) {
        unawaited(_firebaseSync.saveOrUpdateCloudProject(uid, fallback));
      }
      remainingProjects = [fallback];
      unawaited(captureStartCoordinates(quiet: true));
    }

    _projects = remainingProjects;
    if (_settings.activeProjectId == projectId) {
      final nextActive = remainingProjects.first;
      _settings = _settings.copyWith(
        activeProjectId: nextActive.id,
        projectTitle: nextActive.projectTitle,
        surveyDateTime: nextActive.surveyDateTime,
        startCoordinates: nextActive.startCoordinates,
        stations: nextActive.stations,
        distoModel: nextActive.distoModel,
      );
      await _repository.setActiveProjectId(nextActive.id);
      await _repository.setProjectTitle(nextActive.projectTitle);
      await _repository.setSurveyDateTime(nextActive.surveyDateTime);
      await _repository.setStartCoordinates(nextActive.startCoordinates);
      await _repository.setStations(nextActive.stations);
      await _repository.setDistoModel(nextActive.distoModel);
      _draft = SurveyDraftState(
        fromPoint: _defaultFromPointForProject(nextActive),
      );
      _scheduleCloudSettingsSave();
    }
    notifyListeners();
    notifyMessage('Progetto eliminato.');
  }

  // --- DRAFT FIELDS & VOICE ---
  void updateDraftHa(String value) {
    _draft = _draft.copyWith(ha: value);
    notifyListeners();
  }

  void updateDraftHd(String value) {
    _draft = _draft.copyWith(hd: value, measure: value);
    notifyListeners();
  }

  void updateDraftVd(String value) {
    _draft = _draft.copyWith(vd: value);
    notifyListeners();
  }

  void updateDraftMeasure(String value) {
    updateDraftHd(value);
  }

  void updateDraftFromPoint(String value) {
    _draft = _draft.copyWith(fromPoint: value);
    notifyListeners();
  }

  void updateDraftToPoint(String value) {
    _draft = _draft.copyWith(toPoint: value);
    notifyListeners();
  }

  void updateDraftPrismHeight(String value) {
    _draft = _draft.copyWith(prismHeight: value);
    notifyListeners();
  }

  void updateDraftNotes(String value) {
    _draft = _draft.copyWith(notes: value);
    notifyListeners();
  }

  Future<void> toggleVoice(VoiceField field) async {
    if (_listeningField == field) {
      await _voiceService.stopListening();
      _listeningField = null;
      notifyListeners();
      return;
    }

    _listeningField = field;
    notifyListeners();
    await _voiceService.startListening(
      onResult: (text) => _appendDictatedText(field, text),
      onError: notifyMessage,
      onEnded: () {
        _listeningField = null;
        notifyListeners();
      },
    );
  }

  void _appendDictatedText(VoiceField field, String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    switch (field) {
      case VoiceField.fromPoint:
        final prev = _draft.fromPoint.trim();
        _draft = _draft.copyWith(
          fromPoint: prev.isEmpty ? clean : '$prev $clean',
        );
      case VoiceField.toPoint:
        final prev = _draft.toPoint.trim();
        _draft = _draft.copyWith(
          toPoint: prev.isEmpty ? clean : '$prev $clean',
        );
      case VoiceField.notes:
        final prev = _draft.notes.trim();
        _draft = _draft.copyWith(
          notes: prev.isEmpty ? clean : '$prev $clean',
        );
    }
    notifyListeners();
    notifyMessage('Dettato: "$clean"');
  }

  void copyLastToPoint() {
    final pts = points;
    final lastTo = pts.isNotEmpty ? pts.last.toPoint.trim() : '';
    if (lastTo.isEmpty) {
      notifyMessage('Nessun "Punto rilevato" precedente disponibile.');
      return;
    }
    _draft = _draft.copyWith(fromPoint: lastTo);
    notifyListeners();
    notifyMessage('Copiato "$lastTo" in Misura da punto.');
  }

  Future<void> onScreenPhotoPicked(
    String sourcePath, {
    Uint8List? bytes,
    List<String> burstFramePaths = const [],
  }) async {
    final savedPath = (burstFramePaths.isNotEmpty && bytes == null)
        ? await _repository.copyPreparedJpeg(
            sourcePath: sourcePath,
            prefix: 'screen',
          )
        : await _repository.copyAndNormalizeFileToJpeg(
            sourcePath: sourcePath,
            sourceBytes: bytes,
            prefix: 'screen',
            maxDimension: 960,
          );
    if (savedPath == null) {
      for (final extra in burstFramePaths) {
        if (extra != sourcePath) {
          await _repository.deleteFileIfExists(extra);
        }
      }
      notifyMessage('Impossibile leggere la foto selezionata.');
      return;
    }
    final oldPath = _draft.screenImgPath;
    if (oldPath != null && oldPath != savedPath) {
      await _repository.deleteFileIfExists(oldPath);
    }
    if (burstFramePaths.isNotEmpty && sourcePath != savedPath) {
      await _repository.deleteFileIfExists(sourcePath);
    }
    _draft = _draft.copyWith(screenImgPath: savedPath);
    notifyListeners();
    final frames = <String>[
      savedPath,
      ...burstFramePaths.where((p) => p != sourcePath && p != savedPath),
    ];
    await _runOcrOnPath(savedPath, ocrFramePaths: frames);
  }

  Future<void> rerunOcr() async {
    final path = _draft.screenImgPath;
    if (path == null) {
      notifyMessage('Scatta o scegli prima la foto dello schermo Nikon C-100.');
      return;
    }
    await _runOcrOnPath(path);
  }

  Future<void> _runOcrOnPath(
    String path, {
    List<String> ocrFramePaths = const [],
  }) async {
    final runId = ++_ocrRunId;
    _isOcrRunning = true;
    notifyListeners();
    final extraTempFrames =
        ocrFramePaths.where((p) => p != path).toList(growable: false);
    try {
      final framesToRead = ocrFramePaths.isNotEmpty ? ocrFramePaths : [path];
      final reading = await _ocrProcessor.extractTotalStationReadingFromFrames(
        framesToRead,
        _settings.distoModel,
      );
      if (runId != _ocrRunId || _draft.screenImgPath != path) return;
      if (!reading.isEmpty) {
        final nextHa = reading.ha.isNotEmpty ? reading.ha : _draft.ha;
        final nextHd = reading.hd.isNotEmpty ? reading.hd : _draft.hd;
        final nextVd = reading.vd.isNotEmpty ? reading.vd : _draft.vd;
        _draft = _draft.copyWith(
          ha: nextHa,
          hd: nextHd,
          vd: nextVd,
          measure: nextHd.isNotEmpty ? nextHd : _draft.measure,
        );
        final parts = <String>[
          if (reading.vd.isNotEmpty) 'VD: ${reading.vd} m',
          if (reading.ha.isNotEmpty) 'HA: ${reading.ha}',
          if (reading.hd.isNotEmpty) 'HD: ${reading.hd} m',
        ];
        notifyMessage('OCR C-100: ${parts.join(' · ')}');
      } else {
        notifyMessage(
          'Valori VD/HA/HD non rilevati chiaramente: inseriscili a mano.',
        );
      }
    } catch (_) {
      if (runId == _ocrRunId && _draft.screenImgPath == path) {
        notifyMessage('OCR non riuscito: inserisci i valori manualmente.');
      }
    } finally {
      for (final tempPath in extraTempFrames) {
        await _repository.deleteFileIfExists(tempPath);
      }
      if (runId == _ocrRunId) {
        _isOcrRunning = false;
        notifyListeners();
      }
    }
  }

  Future<void> removeDraftScreenPhoto() async {
    final path = _draft.screenImgPath;
    _draft = _draft.copyWith(clearScreenImg: true);
    notifyListeners();
    await _repository.deleteFileIfExists(path);
  }

  Future<void> onReferencePhotoPicked({
    required bool isDa,
    required String sourcePath,
    Uint8List? sourceBytes,
    CrosshairParams initialParams = const CrosshairParams(),
  }) async {
    final rawPath = await _repository.copyAndNormalizeFileToJpeg(
      sourcePath: sourcePath,
      sourceBytes: sourceBytes,
      prefix: isDa ? 'rif_da_raw' : 'rif_a_raw',
      maxDimension: 1440,
    );
    if (rawPath == null) {
      notifyMessage("Impossibile caricare l'immagine di riferimento.");
      return;
    }
    _crosshairTarget = CrosshairEditTarget(
      isDa: isDa,
      rawPath: rawPath,
      initialParams: initialParams,
      pointName: isDa ? _draft.fromPoint.trim() : _draft.toPoint.trim(),
    );
    notifyListeners();
  }

  void openCrosshairEditorForDraft(bool isDa) {
    final rawPath = isDa ? _draft.refDaRawPath : _draft.refARawPath;
    if (rawPath == null) return;
    final params = isDa ? _draft.refDaParams : _draft.refAParams;
    _crosshairTarget = CrosshairEditTarget(
      isDa: isDa,
      rawPath: rawPath,
      initialParams: params,
      pointName: isDa ? _draft.fromPoint.trim() : _draft.toPoint.trim(),
    );
    notifyListeners();
  }

  Future<void> dismissCrosshairEditor() async {
    final target = _crosshairTarget;
    _crosshairTarget = null;
    notifyListeners();
    if (target != null && target.existingPointId == null) {
      final kept = target.isDa ? _draft.refDaRawPath : _draft.refARawPath;
      if (kept != target.rawPath) {
        await _repository.deleteFileIfExists(target.rawPath);
      }
    }
  }

  Future<void> confirmCrosshairEdit(
    CrosshairEditTarget target,
    CrosshairParams params,
  ) async {
    final burnedBytes = await renderBurnedCrosshairJpeg(target.rawPath, params);
    if (burnedBytes == null) {
      _crosshairTarget = null;
      notifyListeners();
      notifyMessage('Errore nella generazione del mirino.');
      return;
    }

    final savedPath = await _repository.saveJpegBytes(
      bytes: burnedBytes,
      prefix: target.isDa ? 'rif_da' : 'rif_a',
    );

    if (target.isDa) {
      final oldImg = _draft.refDaImgPath;
      final oldRaw = _draft.refDaRawPath;
      _draft = _draft.copyWith(
        refDaImgPath: savedPath,
        refDaRawPath: target.rawPath,
        refDaParams: params,
      );
      if (oldImg != null && oldImg != savedPath) {
        await _repository.deleteFileIfExists(oldImg);
      }
      if (oldRaw != null && oldRaw != target.rawPath) {
        await _repository.deleteFileIfExists(oldRaw);
      }
    } else {
      final oldImg = _draft.refAImgPath;
      final oldRaw = _draft.refARawPath;
      _draft = _draft.copyWith(
        refAImgPath: savedPath,
        refARawPath: target.rawPath,
        refAParams: params,
      );
      if (oldImg != null && oldImg != savedPath) {
        await _repository.deleteFileIfExists(oldImg);
      }
      if (oldRaw != null && oldRaw != target.rawPath) {
        await _repository.deleteFileIfExists(oldRaw);
      }
    }

    _crosshairTarget = null;
    notifyListeners();
    notifyMessage('Foto con mirino collimato salvata!');
  }

  Future<void> removeDraftReferencePhoto(bool isDa) async {
    if (isDa) {
      final imgPath = _draft.refDaImgPath;
      final rawPath = _draft.refDaRawPath;
      _draft = _draft.copyWith(
        clearRefDaImg: true,
        clearRefDaRaw: true,
        refDaParams: const CrosshairParams(),
      );
      notifyListeners();
      await _repository.deleteFileIfExists(imgPath);
      await _repository.deleteFileIfExists(rawPath);
    } else {
      final imgPath = _draft.refAImgPath;
      final rawPath = _draft.refARawPath;
      _draft = _draft.copyWith(
        clearRefAImg: true,
        clearRefARaw: true,
        refAParams: const CrosshairParams(),
      );
      notifyListeners();
      await _repository.deleteFileIfExists(imgPath);
      await _repository.deleteFileIfExists(rawPath);
    }
  }

  Future<void> addPoint() async {
    final cur = activeProject;
    if (cur.status == ProjectStatus.closed) {
      notifyMessage('Progetto chiuso: clicca su Modifica per riaprirlo.');
      return;
    }

    final haClean = _draft.ha.trim();
    final hdClean = _draft.hd.trim().replaceAll(',', '.');
    final vdClean = _draft.vd.trim().replaceAll(',', '.');
    final measureClean =
        hdClean.isNotEmpty ? hdClean : _draft.measure.trim().replaceAll(',', '.');
    final fromClean = _draft.fromPoint.trim();
    final toClean = _draft.toPoint.trim();
    final prismClean = _draft.prismHeight.trim().replaceAll(',', '.');
    final notesClean = _draft.notes.trim();

    if (haClean.isEmpty &&
        measureClean.isEmpty &&
        vdClean.isEmpty &&
        fromClean.isEmpty &&
        toClean.isEmpty &&
        notesClean.isEmpty &&
        _draft.screenImgPath == null &&
        _draft.refDaImgPath == null &&
        _draft.refAImgPath == null &&
        _draft.planParams == null) {
      notifyMessage('Compila almeno un campo o una foto prima di aggiungere.');
      return;
    }

    final point = SurveyPoint(
      projectId: cur.id,
      timestampMillis: DateTime.now().millisecondsSinceEpoch,
      distoModel: _settings.distoModel,
      measure: measureClean,
      ha: haClean,
      hd: measureClean,
      vd: vdClean,
      screenImgPath: _draft.screenImgPath,
      fromPoint: fromClean,
      toPoint: toClean,
      prismHeight: prismClean,
      notes: notesClean,
      planIndex: _draft.planIndex,
      planParams: _draft.planParams,
      refDaNotes: _draft.refDaNotes.trim(),
      refDaImgPath: _draft.refDaImgPath,
      refDaRawPath: _draft.refDaRawPath,
      refDaParams: _draft.refDaParams,
      refAImgPath: _draft.refAImgPath,
      refARawPath: _draft.refARawPath,
      refAParams: _draft.refAParams,
    );

    final id = await _repository.addPoint(point);
    final savedPoint = point.copyWith(id: id);
    _allPoints = [..._allPoints, savedPoint];
    _draft = SurveyDraftState(
      planIndex: _draft.planIndex,
      fromPoint: _defaultFromPointForProject(cur),
    );

    final updatedProject = cur.copyWith(
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    final pIdx = _projects.indexWhere((p) => p.id == cur.id);
    if (pIdx >= 0) {
      final next = [..._projects];
      next[pIdx] = updatedProject;
      _projects = next;
    }
    notifyListeners();
    unawaited(_repository.saveProject(updatedProject));

    final uid = _authUser?.uid;
    if (uid != null) {
      unawaited(_firebaseSync.saveCloudPoint(uid, savedPoint));
      _scheduleCloudProjectSave(updatedProject);
    }
    notifyMessage('Punto aggiunto alla tabella!');
  }

  Future<void> updatePoint(SurveyPoint point) async {
    final hdClean = point.hd.trim().replaceAll(',', '.');
    final measureClean =
        hdClean.isNotEmpty ? hdClean : point.measure.trim().replaceAll(',', '.');
    final clean = point.copyWith(
      measure: measureClean,
      hd: measureClean,
      vd: point.vd.trim().replaceAll(',', '.'),
      prismHeight: point.prismHeight.trim().replaceAll(',', '.'),
    );
    await _repository.updatePoint(clean);
    _allPoints = _allPoints.map((p) => p.id == clean.id ? clean : p).toList();
    notifyListeners();

    final uid = _authUser?.uid;
    if (uid != null) {
      unawaited(_firebaseSync.updateCloudPoint(uid, clean));
    }
    notifyMessage('Punto aggiornato.');
  }

  Future<void> deletePoint(SurveyPoint point) async {
    await _repository.deletePoint(point);
    _allPoints = _allPoints.where((p) => p.id != point.id).toList();
    notifyListeners();

    final uid = _authUser?.uid;
    if (uid != null) {
      unawaited(_firebaseSync.deleteCloudPoint(uid, point.id));
    }
    notifyMessage('Riga eliminata.');
  }

  Future<void> clearAll() async {
    final cur = activeProject;
    final pts = points;
    final ids = pts.map((p) => p.id).toList();
    await _repository.clearPointsForProject(cur.id, pts);
    _allPoints = _allPoints.where((p) => p.projectId != cur.id).toList();
    notifyListeners();

    final uid = _authUser?.uid;
    if (uid != null && ids.isNotEmpty) {
      unawaited(_firebaseSync.clearCloudPoints(uid, ids));
    }
    notifyMessage('Tabella del progetto svuotata.');
  }

  Future<void> export(ExportFormat format) async {
    final cur = activeProject;
    final pts = points;
    if (pts.isEmpty && !cur.hasAnyPlan) {
      notifyMessage(
        'Aggiungi almeno un punto o una planimetria prima di esportare.',
      );
      return;
    }
    _isExporting = true;
    notifyListeners();
    try {
      final files = await _exportManager.generateExportFiles(
        points: pts,
        stations: cur.stations,
        projectTitle: cur.projectTitle,
        format: format,
        surveyDateTime: cur.surveyDateTime,
        startCoordinates: cur.startCoordinates,
        plan1ImgPath: cur.plan1ImgPath,
        plan2ImgPath: cur.plan2ImgPath,
        planImgPaths: cur.effectivePlans,
      );
      await _exportManager.shareFiles(
        files: files,
        format: format,
        projectTitle: cur.projectTitle,
      );
    } catch (e) {
      notifyMessage('Errore esportazione: $e');
    } finally {
      _isExporting = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _cloudSettingsTimer?.cancel();
    _cloudProjectTimer?.cancel();
    _voiceService.stopListening();
    _ocrProcessor.dispose();
    _messagesController.close();
    super.dispose();
  }
}
