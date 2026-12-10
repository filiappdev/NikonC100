import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../data/survey_repository.dart';
import '../models/survey_models.dart';
import '../services/crosshair_renderer.dart';
import '../services/disto_ocr_processor.dart';
import '../services/export_manager.dart';
import '../services/firebase_sync_service.dart';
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
  bool _isLocating = false;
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
              createdAtMillis: DateTime.now().millisecondsSinceEpoch,
              updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
            ),
    );
  }

  List<SurveyPoint> get points {
    final activeId = activeProject.id;
    return _allPoints.where((pt) => pt.projectId == activeId).toList();
  }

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
      activeProjectId: current.id,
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
    try {
      final cloudProjects = await _firebaseSync.loadCloudProjects(uid);
      final localProjectsById = {for (final p in _projects) p.id: p};
      final mergedProjects = <SurveyProject>[];

      for (final cp in cloudProjects) {
        final local = localProjectsById[cp.id];
        if (local != null) {
          final merged = cp.copyWith(
            plan1ImgPath: local.plan1ImgPath,
            plan2ImgPath: local.plan2ImgPath,
            updatedAtMillis: local.updatedAtMillis > cp.updatedAtMillis
                ? local.updatedAtMillis
                : cp.updatedAtMillis,
            status: local.updatedAtMillis > cp.updatedAtMillis
                ? local.status
                : cp.status,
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

        _settings = cloudSettings.copyWith(
          activeProjectId: active.id,
          projectTitle: active.projectTitle,
          surveyDateTime: active.surveyDateTime.trim().isNotEmpty
              ? active.surveyDateTime
              : _settings.surveyDateTime,
          startCoordinates: active.startCoordinates.trim().isNotEmpty
              ? active.startCoordinates
              : _settings.startCoordinates,
        );
        await _repository.setDarkTheme(_settings.isDarkTheme);
        await _repository.setActiveProjectId(_settings.activeProjectId);
        await _repository.setProjectTitle(_settings.projectTitle);
        await _repository.setSurveyDateTime(_settings.surveyDateTime);
        await _repository.setStartCoordinates(_settings.startCoordinates);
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
    _scheduleCloudSettingsSave();
  }

  void setPhotoSource(PhotoSource source) {
    _photoSource = source;
    notifyListeners();
    _repository.setPhotoSource(source);
  }

  void toggleDarkTheme() {
    final next = !_settings.isDarkTheme;
    _settings = _settings.copyWith(isDarkTheme: next);
    notifyListeners();
    _repository.setDarkTheme(next);
    _scheduleCloudSettingsSave();
  }

  void _scheduleCloudSettingsSave() {
    final uid = _authUser?.uid;
    if (uid == null) return;
    _cloudSettingsTimer?.cancel();
    _cloudSettingsTimer = Timer(const Duration(milliseconds: 1200), () {
      _firebaseSync.saveCloudSettings(uid, _settings);
    });
  }

  // --- PLANIMETRIA 1 & 2 CAPTURE + RETICLE MARKERS ---
  Future<void> onPlanPhotoPicked(int planNumber, String sourcePath) async {
    final savedPath = await _repository.copyAndNormalizeFileToJpeg(
      sourcePath: sourcePath,
      prefix: 'plan_$planNumber',
      maxDimension: 2048,
      quality: 90,
    );
    if (savedPath == null) {
      notifyMessage(
        'Impossibile caricare la foto per Planimetria $planNumber.',
      );
      return;
    }

    final current = activeProject;
    final oldPath =
        planNumber == 1 ? current.plan1ImgPath : current.plan2ImgPath;
    if (oldPath != null && oldPath != savedPath) {
      unawaited(_repository.deleteFileIfExists(oldPath));
    }

    _updateActiveProject((cur) => planNumber == 1
        ? cur.copyWith(plan1ImgPath: savedPath)
        : cur.copyWith(plan2ImgPath: savedPath));
    notifyMessage('Planimetria $planNumber caricata.');
  }

  Future<void> removePlanPhoto(int planNumber) async {
    final current = activeProject;
    final oldPath =
        planNumber == 1 ? current.plan1ImgPath : current.plan2ImgPath;
    _updateActiveProject((cur) => planNumber == 1
        ? cur.copyWith(clearPlan1Img: true)
        : cur.copyWith(clearPlan2Img: true));
    await _repository.deleteFileIfExists(oldPath);
    notifyMessage('Planimetria $planNumber rimossa.');
  }

  void setDraftPlanIndex(int planIndex) {
    final normalized = planIndex == 2 ? 2 : 1;
    if (_draft.planIndex == normalized) return;
    _draft = _draft.copyWith(planIndex: normalized, clearPlanParams: true);
    notifyListeners();
  }

  List<PlanExistingMarker> _existingMarkersForPlan(
    int planIndex, {
    int? excludePointId,
  }) {
    final list = <PlanExistingMarker>[];
    final pts = points;
    for (var idx = 0; idx < pts.length; idx++) {
      final pt = pts[idx];
      if (pt.id == excludePointId) continue;
      if (pt.planIndex == planIndex && pt.planParams != null) {
        final code = 'P${(idx + 1).toString().padLeft(2, '0')}';
        list.add(
          PlanExistingMarker(
            id: pt.id,
            code: code,
            label: pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code,
            params: pt.planParams!,
          ),
        );
      }
    }
    return list;
  }

  bool openPlanMarkerEditorForDraft() {
    final cur = activeProject;
    final planImg =
        _draft.planIndex == 1 ? cur.plan1ImgPath : cur.plan2ImgPath;
    if (planImg == null) {
      return false;
    }
    _planTarget = PlanEditTarget(
      planIndex: _draft.planIndex,
      planImgPath: planImg,
      labelText: _draft.toPoint,
      initialParams: _draft.planParams,
      existingMarkers: _existingMarkersForPlan(_draft.planIndex),
    );
    notifyListeners();
    return true;
  }

  void openPlanMarkerEditorForPoint(SurveyPoint point) {
    final cur = activeProject;
    final planImg =
        point.planIndex == 1 ? cur.plan1ImgPath : cur.plan2ImgPath;
    if (planImg == null) {
      notifyMessage(
        'Carica prima la Planimetria ${point.planIndex} nella prima parte.',
      );
      return;
    }
    _planTarget = PlanEditTarget(
      planIndex: point.planIndex,
      planImgPath: planImg,
      labelText: point.toPoint,
      initialParams: point.planParams,
      existingMarkers: _existingMarkersForPlan(
        point.planIndex,
        excludePointId: point.id,
      ),
      existingPointId: point.id,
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
    if (target.existingPointId != null) {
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
    if (target.existingPointId != null) {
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

  // --- PROJECT LIFECYCLE (Fine, Nuovo, Riapri/Modifica, Elimina) ---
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
    final newProj = SurveyProject(
      id: newId,
      projectTitle: '',
      surveyDateTime: nowDate,
      startCoordinates: '',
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
    );
    await _repository.setActiveProjectId(newId);
    await _repository.setProjectTitle('');
    await _repository.setSurveyDateTime(nowDate);
    await _repository.setStartCoordinates('');
    _draft = const SurveyDraftState();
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
    );
    _draft = const SurveyDraftState();
    await _repository.setActiveProjectId(target.id);
    await _repository.setProjectTitle(target.projectTitle);
    await _repository.setSurveyDateTime(target.surveyDateTime);
    await _repository.setStartCoordinates(target.startCoordinates);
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
      );
      await _repository.setActiveProjectId(nextActive.id);
      await _repository.setProjectTitle(nextActive.projectTitle);
      await _repository.setSurveyDateTime(nextActive.surveyDateTime);
      await _repository.setStartCoordinates(nextActive.startCoordinates);
      _draft = const SurveyDraftState();
      _scheduleCloudSettingsSave();
    }
    notifyListeners();
    notifyMessage('Progetto eliminato.');
  }

  // --- DRAFT FIELDS & VOICE ---
  void updateDraftMeasure(String value) {
    _draft = _draft.copyWith(measure: value);
    notifyListeners();
  }

  void updateDraftFromPoint(String value) {
    _draft = _draft.copyWith(fromPoint: value);
    notifyListeners();
  }

  void updateDraftToPoint(String value) {
    _draft = _draft.copyWith(toPoint: value);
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
      notifyMessage("Nessun 'A punto' precedente disponibile.");
      return;
    }
    _draft = _draft.copyWith(fromPoint: lastTo);
    notifyListeners();
    notifyMessage('Copiato "$lastTo" in Misura da punto.');
  }

  Future<void> onScreenPhotoPicked(String sourcePath) async {
    final savedPath = await _repository.copyAndNormalizeFileToJpeg(
      sourcePath: sourcePath,
      prefix: 'screen',
      maxDimension: 1280,
    );
    if (savedPath == null) {
      notifyMessage('Impossibile leggere la foto selezionata.');
      return;
    }
    final oldPath = _draft.screenImgPath;
    if (oldPath != null && oldPath != savedPath) {
      await _repository.deleteFileIfExists(oldPath);
    }
    _draft = _draft.copyWith(screenImgPath: savedPath);
    notifyListeners();
    await _runOcrOnPath(savedPath);
  }

  Future<void> rerunOcr() async {
    final path = _draft.screenImgPath;
    if (path == null) {
      notifyMessage('Scatta o scegli prima la foto dello schermo DISTO.');
      return;
    }
    await _runOcrOnPath(path);
  }

  Future<void> _runOcrOnPath(String path) async {
    _isOcrRunning = true;
    notifyListeners();
    try {
      final detected =
          await _ocrProcessor.extractMeasure(path, _settings.distoModel);
      if (detected != null && detected.trim().isNotEmpty) {
        _draft = _draft.copyWith(measure: detected);
        notifyMessage('Misura rilevata: $detected m');
      } else {
        notifyMessage('Numero non rilevato chiaramente: inseriscilo a mano.');
      }
    } catch (_) {
      notifyMessage('OCR non riuscito: inserisci la misura manualmente.');
    } finally {
      _isOcrRunning = false;
      notifyListeners();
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
    CrosshairParams initialParams = const CrosshairParams(),
  }) async {
    final rawPath = await _repository.copyAndNormalizeFileToJpeg(
      sourcePath: sourcePath,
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

    final measureClean = _draft.measure.trim().replaceAll(',', '.');
    final fromClean = _draft.fromPoint.trim();
    final toClean = _draft.toPoint.trim();
    final notesClean = _draft.notes.trim();

    if (measureClean.isEmpty &&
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
      screenImgPath: _draft.screenImgPath,
      fromPoint: fromClean,
      toPoint: toClean,
      notes: notesClean,
      planIndex: _draft.planIndex,
      planParams: _draft.planParams,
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
    _draft = SurveyDraftState(planIndex: _draft.planIndex);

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
    final clean = point.copyWith(
      measure: point.measure.trim().replaceAll(',', '.'),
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
    if (pts.isEmpty && cur.plan1ImgPath == null && cur.plan2ImgPath == null) {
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
        projectTitle: cur.projectTitle,
        format: format,
        surveyDateTime: cur.surveyDateTime,
        startCoordinates: cur.startCoordinates,
        plan1ImgPath: cur.plan1ImgPath,
        plan2ImgPath: cur.plan2ImgPath,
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
