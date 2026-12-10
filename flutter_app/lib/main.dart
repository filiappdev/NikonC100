import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'data/survey_repository.dart';
import 'models/survey_models.dart';
import 'services/disto_ocr_processor.dart';
import 'services/export_manager.dart';
import 'services/firebase_sync_service.dart';
import 'services/voice_dictation_service.dart';
import 'theme/app_theme.dart';
import 'viewmodel/survey_view_model.dart';
import 'widgets/account_settings_view.dart';
import 'widgets/camera_capture_screen.dart';
import 'widgets/capture_pane.dart';
import 'widgets/crosshair_editor_screen.dart';
import 'widgets/photo_preview_dialog.dart';
import 'widgets/plan_point_modal.dart';
import 'widgets/projects_bottom_bar.dart';
import 'widgets/projects_manager_modal.dart';
import 'widgets/survey_header.dart';
import 'widgets/table_and_export_pane.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RilievoDistoBootstrap());
}

class RilievoDistoBootstrap extends StatefulWidget {
  const RilievoDistoBootstrap({super.key});

  @override
  State<RilievoDistoBootstrap> createState() => _RilievoDistoBootstrapState();
}

class _RilievoDistoBootstrapState extends State<RilievoDistoBootstrap> {
  late final SurveyViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = SurveyViewModel(
      repository: SurveyRepository(),
      ocrProcessor: DistoOcrProcessor(),
      exportManager: ExportManager(),
      voiceService: VoiceDictationService(),
      firebaseSync: FirebaseSyncService(),
    )..init();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<SurveyViewModel>.value(
      value: _viewModel,
      child: const RilievoDistoApp(),
    );
  }
}

class RilievoDistoApp extends StatelessWidget {
  const RilievoDistoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = context.select<SurveyViewModel, bool>(
      (vm) => vm.settings.isDarkTheme,
    );

    return MaterialApp(
      title: 'Rilievo Disto',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: const RilievoDistoHome(),
    );
  }
}

class RilievoDistoHome extends StatefulWidget {
  const RilievoDistoHome({super.key});

  @override
  State<RilievoDistoHome> createState() => _RilievoDistoHomeState();
}

class _RilievoDistoHomeState extends State<RilievoDistoHome> {
  final ImagePicker _picker = ImagePicker();
  StreamSubscription<String>? _messageSub;
  int _selectedTab = 0;
  CameraCaptureMode? _cameraMode;

  @override
  void initState() {
    super.initState();
    final vm = context.read<SurveyViewModel>();
    _messageSub = vm.messages.listen((msg) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    });
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    super.dispose();
  }

  Future<void> _pickFromGallery(CameraCaptureMode mode) async {
    final vm = context.read<SurveyViewModel>();
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      switch (mode) {
        case CameraCaptureMode.screenOcr:
          await vm.onScreenPhotoPicked(picked.path);
        case CameraCaptureMode.refDaCrosshair:
          await vm.onReferencePhotoPicked(isDa: true, sourcePath: picked.path);
        case CameraCaptureMode.refACrosshair:
          await vm.onReferencePhotoPicked(isDa: false, sourcePath: picked.path);
        case CameraCaptureMode.plan1:
          await vm.onPlanPhotoPicked(1, picked.path);
        case CameraCaptureMode.plan2:
          await vm.onPlanPhotoPicked(2, picked.path);
      }
    } catch (_) {
      vm.notifyMessage('Impossibile aprire la galleria foto.');
    }
  }

  void _triggerPlanCapture(int planNumber) {
    final vm = context.read<SurveyViewModel>();
    final mode =
        planNumber == 1 ? CameraCaptureMode.plan1 : CameraCaptureMode.plan2;
    if (vm.photoSource == PhotoSource.gallery) {
      _pickFromGallery(mode);
    } else {
      setState(() => _cameraMode = mode);
    }
  }

  void _openPreview(String path, String title) {
    showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (_) => PhotoPreviewDialog(imagePath: path, title: title),
    );
  }

  void _openProjectsManagerModal(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => Consumer<SurveyViewModel>(
        builder: (_, vm, __) => ProjectsManagerModal(
          projects: vm.projects,
          activeProjectId: vm.activeProject.id,
          pointCountsByProject: vm.pointCountsByProject,
          onSelectProject: (id, unlock) =>
              vm.selectProject(id, unlockIfClosed: unlock),
          onCreateNewProject: vm.createNewProject,
          onDeleteProject: vm.deleteProject,
        ),
      ),
    );
  }

  void _openSettingsModal(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Consumer<SurveyViewModel>(
              builder: (_, vm, __) => AccountSettingsView(
                userId: vm.userId,
                userEmail: vm.userEmail,
                userDisplayName: vm.userDisplayName,
                userPhotoUrl: vm.userPhotoUrl,
                cloudProjectId: vm.cloudProjectId,
                isAuthBusy: vm.isAuthBusy,
                isDarkTheme: vm.settings.isDarkTheme,
                distoModel: vm.settings.distoModel,
                photoSource: vm.photoSource,
                pointsCount: vm.points.length,
                isModal: true,
                onSignIn: vm.signInWithGoogle,
                onSignOut: vm.signOut,
                onToggleTheme: vm.toggleDarkTheme,
                onDistoModelChanged: vm.setDistoModel,
                onPhotoSourceChanged: vm.setPhotoSource,
                onClose: () => Navigator.of(dialogCtx).pop(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SurveyViewModel>();
    final activeCameraMode = _cameraMode;
    final crosshairTarget = vm.crosshairTarget;
    final planTarget = vm.planTarget;
    final currentProject = vm.activeProject;

    if (crosshairTarget != null) {
      return CrosshairEditorScreen(
        target: crosshairTarget,
        onConfirm: (params) => vm.confirmCrosshairEdit(crosshairTarget, params),
        onCancel: vm.dismissCrosshairEditor,
      );
    }

    if (planTarget != null) {
      return PlanPointModal(
        target: planTarget,
        onConfirm: (params) => vm.confirmPlanEdit(planTarget, params),
        onRemoveMarker: () => vm.removePlanMarkerForTarget(planTarget),
        onCancel: vm.dismissPlanEditor,
      );
    }

    if (activeCameraMode != null) {
      return CameraCaptureScreen(
        mode: activeCameraMode,
        distoModel: vm.settings.distoModel,
        onCaptured: (path, liveParams) {
          setState(() => _cameraMode = null);
          switch (activeCameraMode) {
            case CameraCaptureMode.screenOcr:
              vm.onScreenPhotoPicked(path);
            case CameraCaptureMode.refDaCrosshair:
              vm.onReferencePhotoPicked(
                isDa: true,
                sourcePath: path,
                initialParams: liveParams,
              );
            case CameraCaptureMode.refACrosshair:
              vm.onReferencePhotoPicked(
                isDa: false,
                sourcePath: path,
                initialParams: liveParams,
              );
            case CameraCaptureMode.plan1:
              vm.onPlanPhotoPicked(1, path);
            case CameraCaptureMode.plan2:
              vm.onPlanPhotoPicked(2, path);
          }
        },
        onPickFromGallery: () {
          setState(() => _cameraMode = null);
          _pickFromGallery(activeCameraMode);
        },
        onClose: () => setState(() => _cameraMode = null),
      );
    }

    final header = SurveyHeader(
      projectTitle: currentProject.projectTitle,
      projectStatus: currentProject.status,
      savedProjectsCount: vm.projects.length,
      surveyDateTime: currentProject.surveyDateTime,
      startCoordinates: currentProject.startCoordinates,
      isLocating: vm.isLocating,
      distoModel: vm.settings.distoModel,
      photoSource: vm.photoSource,
      plan1ImgPath: currentProject.plan1ImgPath,
      plan2ImgPath: currentProject.plan2ImgPath,
      isDarkTheme: vm.settings.isDarkTheme,
      userEmail: vm.userEmail,
      userDisplayName: vm.userDisplayName,
      userPhotoUrl: vm.userPhotoUrl,
      isAuthBusy: vm.isAuthBusy,
      onProjectTitleChanged: vm.setProjectTitle,
      onSurveyDateTimeChanged: vm.setSurveyDateTime,
      onRefreshSurveyDateTime: vm.refreshSurveyDateTime,
      onStartCoordinatesChanged: vm.setStartCoordinates,
      onCaptureCoordinates: () => vm.captureStartCoordinates(quiet: false),
      onDistoModelChanged: vm.setDistoModel,
      onPhotoSourceChanged: vm.setPhotoSource,
      onCapturePlan: _triggerPlanCapture,
      onRemovePlan: vm.removePlanPhoto,
      onPreviewPhoto: _openPreview,
      onUnlockProject: vm.unlockCurrentProject,
      onOpenProjectsManager: () => _openProjectsManagerModal(context),
      onToggleTheme: vm.toggleDarkTheme,
      onSignIn: vm.signInWithGoogle,
      onSignOut: vm.signOut,
      onOpenSettings: () {
        final width = MediaQuery.sizeOf(context).width;
        if (width >= 900) {
          _openSettingsModal(context);
        } else {
          setState(() => _selectedTab = 2);
        }
      },
    );

    final hasLastToPoint =
        vm.points.isNotEmpty && vm.points.last.toPoint.trim().isNotEmpty;

    final capturePane = CapturePane(
      draft: vm.draft,
      projectStatus: currentProject.status,
      photoSource: vm.photoSource,
      plan1ImgPath: currentProject.plan1ImgPath,
      plan2ImgPath: currentProject.plan2ImgPath,
      hasLastToPoint: hasLastToPoint,
      isOcrRunning: vm.isOcrRunning,
      listeningField: vm.listeningField,
      onOpenCameraForScreen: () =>
          setState(() => _cameraMode = CameraCaptureMode.screenOcr),
      onPickScreenFromGallery: () =>
          _pickFromGallery(CameraCaptureMode.screenOcr),
      onRerunOcr: vm.rerunOcr,
      onRemoveScreenPhoto: vm.removeDraftScreenPhoto,
      onMeasureChanged: vm.updateDraftMeasure,
      onFromPointChanged: vm.updateDraftFromPoint,
      onToPointChanged: vm.updateDraftToPoint,
      onNotesChanged: vm.updateDraftNotes,
      onPlanIndexChanged: vm.setDraftPlanIndex,
      onOpenPlanMarkerEditor: () {
        final opened = vm.openPlanMarkerEditorForDraft();
        if (!opened) {
          _triggerPlanCapture(vm.draft.planIndex);
        }
      },
      onClearDraftPlanMarker: vm.clearDraftPlanMarker,
      onCopyLastToPoint: vm.copyLastToPoint,
      onToggleVoice: vm.toggleVoice,
      onOpenCameraForRef: (isDa) => setState(
        () => _cameraMode = isDa
            ? CameraCaptureMode.refDaCrosshair
            : CameraCaptureMode.refACrosshair,
      ),
      onPickRefFromGallery: (isDa) => _pickFromGallery(
        isDa
            ? CameraCaptureMode.refDaCrosshair
            : CameraCaptureMode.refACrosshair,
      ),
      onEditRefCrosshair: vm.openCrosshairEditorForDraft,
      onRemoveRefPhoto: vm.removeDraftReferencePhoto,
      onPreviewPhoto: _openPreview,
      onAddPoint: vm.addPoint,
    );

    final tablePane = TableAndExportPane(
      points: vm.points,
      projectStatus: currentProject.status,
      plan1ImgPath: currentProject.plan1ImgPath,
      plan2ImgPath: currentProject.plan2ImgPath,
      isExporting: vm.isExporting,
      onExport: vm.export,
      onUpdatePoint: vm.updatePoint,
      onEditPointPlanMarker: vm.openPlanMarkerEditorForPoint,
      onDeletePoint: vm.deletePoint,
      onClearAll: vm.clearAll,
      onPreviewPhoto: _openPreview,
    );

    final bottomBar = ProjectsBottomBar(
      projectTitle: currentProject.projectTitle,
      projectStatus: currentProject.status,
      savedProjectsCount: vm.projects.length,
      onFinishProject: vm.finishCurrentProject,
      onNewProject: vm.createNewProject,
      onEditOrOpenProjects: () => _openProjectsManagerModal(context),
      onDeleteCurrentProject: () => vm.deleteProject(currentProject.id),
    );

    final settingsView = AccountSettingsView(
      userId: vm.userId,
      userEmail: vm.userEmail,
      userDisplayName: vm.userDisplayName,
      userPhotoUrl: vm.userPhotoUrl,
      cloudProjectId: vm.cloudProjectId,
      isAuthBusy: vm.isAuthBusy,
      isDarkTheme: vm.settings.isDarkTheme,
      distoModel: vm.settings.distoModel,
      photoSource: vm.photoSource,
      pointsCount: vm.points.length,
      onSignIn: vm.signInWithGoogle,
      onSignOut: vm.signOut,
      onToggleTheme: vm.toggleDarkTheme,
      onDistoModelChanged: vm.setDistoModel,
      onPhotoSourceChanged: vm.setPhotoSource,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isExpanded = constraints.maxWidth >= 900;

        if (isExpanded) {
          return Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 48, child: capturePane),
                        const SizedBox(width: 14),
                        Expanded(flex: 52, child: tablePane),
                      ],
                    ),
                    const SizedBox(height: 12),
                    bottomBar,
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 12),
                      if (_selectedTab == 0)
                        capturePane
                      else if (_selectedTab == 1)
                        tablePane
                      else
                        settingsView,
                      if (_selectedTab != 2) ...[
                        const SizedBox(height: 12),
                        bottomBar,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedTab,
            onDestinationSelected: (idx) => setState(() => _selectedTab = idx),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.add_a_photo_outlined),
                selectedIcon: Icon(Icons.add_a_photo),
                label: 'Acquisizione',
              ),
              NavigationDestination(
                icon: vm.points.isNotEmpty
                    ? Badge.count(
                        count: vm.points.length,
                        child: const Icon(Icons.table_chart_outlined),
                      )
                    : const Icon(Icons.table_chart_outlined),
                selectedIcon: vm.points.isNotEmpty
                    ? Badge.count(
                        count: vm.points.length,
                        child: const Icon(Icons.table_chart),
                      )
                    : const Icon(Icons.table_chart),
                label: 'Tabella',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Impostazioni',
              ),
            ],
          ),
        );
      },
    );
  }
}
