import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'data/survey_repository.dart';
import 'models/survey_models.dart';
import 'platform/media_store.dart';
import 'services/disto_ocr_processor.dart';
import 'services/export_manager.dart';
import 'services/firebase_sync_service.dart';
import 'services/survey_geometry.dart';
import 'services/voice_dictation_service.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'viewmodel/survey_view_model.dart';
import 'widgets/account_settings_view.dart';
import 'widgets/camera_capture_screen.dart';
import 'widgets/capture_pane.dart';
import 'widgets/crosshair_editor_screen.dart';
import 'widgets/plan_point_modal.dart';
import 'widgets/projects_bottom_bar.dart';
import 'widgets/projects_manager_modal.dart';
import 'widgets/survey_header.dart';
import 'widgets/survey_preview_pane.dart';
import 'widgets/table_and_export_pane.dart';
import 'widgets/user_manual_modal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  await initMediaStore();

  final vm = SurveyViewModel(
    repository: SurveyRepository(),
    ocrProcessor: DistoOcrProcessor(),
    exportManager: ExportManager(),
    voiceService: VoiceDictationService(),
    firebaseSync: FirebaseSyncService(),
  );
  await vm.init();

  runApp(
    ChangeNotifierProvider<SurveyViewModel>.value(
      value: vm,
      child: const RilievoNikonApp(),
    ),
  );
}

class RilievoNikonApp extends StatelessWidget {
  const RilievoNikonApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<SurveyViewModel, ThemeMode>(
      (vm) => vm.themeMode,
    );

    return MaterialApp(
      title: 'Rilievo Nikon C-100',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: const SurveyHomeScreen(),
    );
  }
}

class SurveyHomeScreen extends StatefulWidget {
  const SurveyHomeScreen({super.key});

  @override
  State<SurveyHomeScreen> createState() => _SurveyHomeScreenState();
}

class _SurveyHomeScreenState extends State<SurveyHomeScreen> {
  final ImagePicker _picker = ImagePicker();
  StreamSubscription<String>? _msgSub;
  ({CameraCaptureMode mode, int planNumber})? _activeCameraCapture;
  int _mobileTabIndex = 0;

  @override
  void initState() {
    super.initState();
    final vm = context.read<SurveyViewModel>();
    _msgSub = vm.messages.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            duration: const Duration(seconds: 3),
          ),
        );
    });
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    super.dispose();
  }

  Future<void> _pickPhoto(
    CameraCaptureMode mode,
    SurveyViewModel vm, {
    int planNumber = 1,
    bool forceCamera = false,
  }) async {
    if (!forceCamera && vm.photoSource == PhotoSource.gallery) {
      await _pickFromGallery(mode, vm, planNumber: planNumber);
    } else {
      setState(
        () => _activeCameraCapture = (mode: mode, planNumber: planNumber),
      );
    }
  }

  Future<void> _pickFromGallery(
    CameraCaptureMode mode,
    SurveyViewModel vm, {
    int planNumber = 1,
  }) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
        maxWidth: 2048,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      switch (mode) {
        case CameraCaptureMode.screenOcr:
          await vm.onScreenPhotoPicked(picked.path, bytes: bytes);
        case CameraCaptureMode.refDaCrosshair:
          await vm.onReferencePhotoPicked(
            isDa: true,
            sourcePath: picked.path,
            sourceBytes: bytes,
          );
        case CameraCaptureMode.refACrosshair:
          await vm.onReferencePhotoPicked(
            isDa: false,
            sourcePath: picked.path,
            sourceBytes: bytes,
          );
        case CameraCaptureMode.plan:
          await vm.onPlanPhotoPicked(planNumber, picked.path, bytes: bytes);
      }
    } catch (_) {
      vm.notifyMessage('Impossibile accedere alla galleria su questo dispositivo.');
    }
  }

  void _openProjectsModal(BuildContext context, SurveyViewModel vm) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: ProjectsManagerModal(
          projects: vm.projects,
          activeProjectId: vm.activeProject.id,
          pointCountsByProject: vm.pointCountsByProject,
          onSelectProject: (id, unlock) =>
              vm.selectProject(id, unlockIfClosed: unlock),
          onDeleteProject: vm.deleteProject,
          onCreateNewProject: vm.createNewProject,
        ),
      ),
    );
  }

  PreferredSizeWidget _buildNativeAppBar(
    BuildContext context,
    SurveyViewModel vm,
  ) {
    final signedIn = vm.userId != null;
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final isCurrentlyDark = Theme.of(context).brightness == Brightness.dark;
    final compactIconStyle = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(30, 30),
      padding: const EdgeInsets.all(4),
    );

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 58,
      titleSpacing: 8,
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(2.5),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Image.asset(
                  'assets/images/foto_strumento_nikon_c100.png',
                  width: 30,
                  height: 30,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Stazione Totale',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.1,
                    ),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'filmec engineering',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.88),
                    ),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          onPressed: () {
            HapticFeedback.selectionClick();
            showUserManualModal(context);
          },
          icon: const Icon(
            Icons.menu_book_outlined,
            color: Colors.white,
            size: 20,
          ),
          tooltip: 'Manuale operativo',
          style: compactIconStyle,
        ),
        IconButton(
          onPressed: () {
            HapticFeedback.selectionClick();
            vm.toggleDarkThemeFromContext(platformBrightness);
          },
          icon: Icon(
            isCurrentlyDark
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
            color: Colors.white,
            size: 20,
          ),
          tooltip: 'Cambia tema Chiaro/Scuro',
          style: compactIconStyle,
        ),
        IconButton(
          onPressed: () {
            HapticFeedback.selectionClick();
            _openProjectsModal(context, vm);
          },
          icon: Badge(
            isLabelVisible: vm.projects.length > 1,
            label: Text('${vm.projects.length}'),
            child: const Icon(
              Icons.folder_open_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          tooltip: 'Archivio Cantieri',
          style: compactIconStyle,
        ),
        Padding(
          padding: const EdgeInsets.only(right: 3, left: 2),
          child: signedIn
              ? PopupMenuButton<String>(
                  tooltip: vm.userEmail ?? 'Account Google',
                  onSelected: (val) {
                    if (val == 'signout') vm.signOut();
                    if (val == 'settings') {
                      setState(() => _mobileTabIndex = 3);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      enabled: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vm.userDisplayName ?? 'Utente Google',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (vm.userEmail != null)
                            Text(
                              vm.userEmail!,
                              style: const TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'settings',
                      child: Text('Impostazioni e Tema'),
                    ),
                    const PopupMenuItem(
                      value: 'signout',
                      child: Text(
                        'Disconnetti',
                        style: TextStyle(color: AppColors.crosshairRed),
                      ),
                    ),
                  ],
                  child: CircleAvatar(
                    radius: 15.5,
                    backgroundColor: AppColors.excelGreen,
                    backgroundImage: (vm.userPhotoUrl != null &&
                            vm.userPhotoUrl!.isNotEmpty)
                        ? NetworkImage(vm.userPhotoUrl!)
                        : null,
                    child: (vm.userPhotoUrl == null || vm.userPhotoUrl!.isEmpty)
                        ? Text(
                            ((vm.userDisplayName?.trim().isNotEmpty == true
                                        ? vm.userDisplayName!.trim()
                                        : (vm.userEmail?.trim().isNotEmpty == true
                                            ? vm.userEmail!.trim()
                                            : 'U'))
                                    .substring(0, 1))
                                .toUpperCase(),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          )
                        : null,
                  ),
                )
              : FilledButton.tonal(
                  onPressed: vm.isAuthBusy ? null : vm.signInWithGoogle,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.22),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: vm.isAuthBusy
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Accedi',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8, left: 2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(2.5),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Image.asset(
                  'assets/images/filmec_logo.jpg',
                  width: 30,
                  height: 30,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SurveyViewModel>();
    final cur = vm.activeProject;
    final pts = vm.points;
    final geom = vm.geometry;
    final isClosed = cur.status == ProjectStatus.closed;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (vm.crosshairTarget != null) {
      return CrosshairEditorScreen(
        target: vm.crosshairTarget!,
        onConfirm: (params) =>
            vm.confirmCrosshairEdit(vm.crosshairTarget!, params),
        onCancel: vm.dismissCrosshairEditor,
      );
    }

    if (vm.planTarget != null) {
      return PlanPointModal(
        target: vm.planTarget!,
        onConfirm: (params) => vm.confirmPlanEdit(vm.planTarget!, params),
        onSwitchPlan: vm.switchPlanEditorIndex,
        onRemove: () => vm.removePlanMarkerForTarget(vm.planTarget!),
        onCancel: vm.dismissPlanEditor,
      );
    }

    if (_activeCameraCapture != null) {
      final capture = _activeCameraCapture!;
      final initialCrosshair = switch (capture.mode) {
        CameraCaptureMode.refACrosshair => vm.draft.refAParams,
        CameraCaptureMode.refDaCrosshair => vm.draft.refDaParams,
        _ => const CrosshairParams(),
      };
      return CameraCaptureScreen(
        mode: capture.mode,
        planNumber: capture.planNumber,
        distoModel: vm.settings.distoModel,
        initialCrosshairParams: initialCrosshair,
        targetPointName: vm.draft.toPoint.trim(),
        onScreenBurstCaptured: (primaryPath, burstPaths) async {
          setState(() => _activeCameraCapture = null);
          await vm.onScreenPhotoPicked(
            primaryPath,
            burstFramePaths: burstPaths,
          );
        },
        onCaptured: (path, liveParams) async {
          setState(() => _activeCameraCapture = null);
          switch (capture.mode) {
            case CameraCaptureMode.screenOcr:
              await vm.onScreenPhotoPicked(path);
            case CameraCaptureMode.refDaCrosshair:
              await vm.onReferencePhotoPicked(
                isDa: true,
                sourcePath: path,
                initialParams: liveParams,
              );
            case CameraCaptureMode.refACrosshair:
              await vm.onReferencePhotoPicked(
                isDa: false,
                sourcePath: path,
                initialParams: liveParams,
              );
            case CameraCaptureMode.plan:
              await vm.onPlanPhotoPicked(capture.planNumber, path);
          }
        },
        onPickFromGallery: () {
          setState(() => _activeCameraCapture = null);
          _pickFromGallery(
            capture.mode,
            vm,
            planNumber: capture.planNumber,
          );
        },
        onClose: () => setState(() => _activeCameraCapture = null),
      );
    }

    final plans = cur.effectivePlans;
    final draftQuota = computePointRelGroundElevation(
      vdStr: vm.draft.vd,
      prismHeightStr: vm.draft.prismHeight,
      fromPointStr: vm.draft.fromPoint,
      stations: vm.stations,
      computedStations: geom.stations,
    );

    final headerWidget = SurveyHeader(
      projectTitle: cur.projectTitle,
      surveyDateTime: cur.surveyDateTime,
      startCoordinates: cur.startCoordinates,
      stations: vm.stations,
      computedStationGrounds: geom.stations.map((s) => s.z).toList(),
      photoSource: vm.photoSource,
      planImgPaths: plans,
      projectStatus: cur.status,
      isLocating: vm.isLocating,
      onProjectTitleChanged: vm.setProjectTitle,
      onSurveyDateTimeChanged: vm.setSurveyDateTime,
      onRefreshSurveyDateTime: vm.refreshSurveyDateTime,
      onStartCoordinatesChanged: vm.setStartCoordinates,
      onCaptureGps: () => vm.captureStartCoordinates(quiet: false),
      onPhotoSourceSelected: vm.setPhotoSource,
      onStationChanged: vm.updateStation,
      onAddStation: vm.addStation,
      onRemoveStation: vm.removeStation,
      onOpenStationPlanPin: (idx) => vm.openStationPlanMarker(idx),
      onLoadPlan: (planNumber) => _pickPhoto(
        CameraCaptureMode.plan,
        vm,
        planNumber: planNumber,
      ),
      onRemovePlan: vm.removePlanPhoto,
      onAddPlan: vm.addPlanSlot,
      onRemovePlanSlot: vm.removePlanSlot,
      onUnlockProject: vm.unlockCurrentProject,
      onOpenManual: () => showUserManualModal(context),
    );

    final captureWidget = CapturePane(
      draft: vm.draft,
      distoModel: vm.settings.distoModel,
      photoSource: vm.photoSource,
      isOcrRunning: vm.isOcrRunning,
      isClosed: isClosed,
      listeningField: vm.listeningField,
      planImgPaths: plans,
      draftQuotaLabel: formatRelGroundQuotaLabel(draftQuota),
      onPickScreenPhoto: () => _pickPhoto(CameraCaptureMode.screenOcr, vm),
      onRerunOcr: vm.rerunOcr,
      onRemoveScreenPhoto: vm.removeDraftScreenPhoto,
      onHaChanged: vm.updateDraftHa,
      onHdChanged: vm.updateDraftHd,
      onVdChanged: vm.updateDraftVd,
      onFromChanged: vm.updateDraftFromPoint,
      onToChanged: vm.updateDraftToPoint,
      onPrismHeightChanged: vm.updateDraftPrismHeight,
      onNotesChanged: vm.updateDraftNotes,
      onCopyLastToPoint: vm.copyLastToPoint,
      onToggleVoice: vm.toggleVoice,
      onDraftPlanIndexChanged: vm.setDraftPlanIndex,
      onOpenDraftPlanMarker: () {
        final ok = vm.openPlanMarkerEditorForDraft();
        if (!ok) {
          vm.notifyMessage(
            'Carica prima la foto di Planimetria ${vm.draft.planIndex}.',
          );
        }
      },
      onClearDraftPlanMarker: vm.clearDraftPlanMarker,
      onPickRefAPhoto: () => _pickPhoto(
        CameraCaptureMode.refACrosshair,
        vm,
        forceCamera: true,
      ),
      onEditRefACrosshair: () => vm.openCrosshairEditorForDraft(false),
      onRemoveRefAPhoto: () => vm.removeDraftReferencePhoto(false),
      onAddPoint: vm.addPoint,
    );

    final previewWidget = SurveyPreviewPane(
      stations: vm.stations,
      points: pts,
      geometry: geom,
    );

    final tableWidget = TableAndExportPane(
      points: pts,
      stations: vm.stations,
      geometry: geom,
      isExporting: vm.isExporting,
      isClosed: isClosed,
      planImgPaths: plans,
      onExport: vm.export,
      onClearAll: vm.clearAll,
      onUpdatePoint: vm.updatePoint,
      onDeletePoint: vm.deletePoint,
      onOpenPlanMarkerForPoint: vm.openPlanMarkerEditorForPoint,
    );

    final projectsBar = ProjectsBottomBar(
      projectTitle: cur.projectTitle,
      projectStatus: cur.status,
      savedProjectsCount: vm.projects.length,
      onFinishProject: vm.finishCurrentProject,
      onNewProject: vm.createNewProject,
      onEditOrOpenProjects: () => _openProjectsModal(context, vm),
      onDeleteCurrentProject: () => vm.deleteProject(cur.id),
    );

    final settingsWidget = AccountSettingsView(
      userId: vm.userId,
      userEmail: vm.userEmail,
      userDisplayName: vm.userDisplayName,
      userPhotoUrl: vm.userPhotoUrl,
      isAuthBusy: vm.isAuthBusy,
      cloudProjectId: vm.cloudProjectId,
      themePreference: vm.settings.themePreference,
      savedProjectsCount: vm.projects.length,
      onSignInGoogle: vm.signInWithGoogle,
      onSignOut: vm.signOut,
      onThemePreferenceChanged: vm.setThemePreference,
      onOpenProjectsManager: () => _openProjectsModal(context, vm),
    );

    final isWide = MediaQuery.sizeOf(context).width >= 860;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        appBar: _buildNativeAppBar(context, vm),
        body: isWide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex:
                        _mobileTabIndex == 3 ? 2 : (_mobileTabIndex == 1 ? 1 : 0),
                    onDestinationSelected: (idx) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        if (idx == 2) {
                          _mobileTabIndex = 3;
                        } else if (idx == 1) {
                          _mobileTabIndex = 1;
                        } else {
                          _mobileTabIndex = 0;
                        }
                      });
                    },
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      NavigationRailDestination(
                        icon: Badge.count(
                          count: pts.length,
                          isLabelVisible: pts.isNotEmpty,
                          child: const Icon(Icons.architecture_outlined),
                        ),
                        selectedIcon: Badge.count(
                          count: pts.length,
                          isLabelVisible: pts.isNotEmpty,
                          child: const Icon(Icons.architecture),
                        ),
                        label: const Text('Rilievo'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.scatter_plot_outlined),
                        selectedIcon: Icon(Icons.scatter_plot),
                        label: Text('Anteprima'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings),
                        label: Text('Impostazioni'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _mobileTabIndex == 3
                        ? Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: settingsWidget,
                            ),
                          )
                        : _mobileTabIndex == 1
                            ? ListView(
                                padding: const EdgeInsets.all(16),
                                children: [
                                  previewWidget,
                                  const SizedBox(height: 16),
                                  projectsBar,
                                ],
                              )
                            : Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 460,
                                      child: ListView(
                                        children: [
                                          headerWidget,
                                          const SizedBox(height: 16),
                                          captureWidget,
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: ListView(
                                        children: [
                                          tableWidget,
                                          const SizedBox(height: 16),
                                          projectsBar,
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                  ),
                ],
              )
            : IndexedStack(
                index: _mobileTabIndex,
                children: [
                  ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      headerWidget,
                      const SizedBox(height: 16),
                      captureWidget,
                      const SizedBox(height: 16),
                      projectsBar,
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      previewWidget,
                      const SizedBox(height: 16),
                      projectsBar,
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      tableWidget,
                      const SizedBox(height: 16),
                      projectsBar,
                    ],
                  ),
                  settingsWidget,
                ],
              ),
        bottomNavigationBar: isWide
            ? null
            : NavigationBar(
                selectedIndex: _mobileTabIndex,
                onDestinationSelected: (idx) {
                  HapticFeedback.selectionClick();
                  setState(() => _mobileTabIndex = idx);
                },
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.camera_alt_outlined),
                    selectedIcon: Icon(Icons.camera_alt),
                    label: 'Acquisizione',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.scatter_plot_outlined),
                    selectedIcon: Icon(Icons.scatter_plot),
                    label: 'Anteprima',
                  ),
                  NavigationDestination(
                    icon: Badge.count(
                      count: pts.length,
                      isLabelVisible: pts.isNotEmpty,
                      child: const Icon(Icons.table_chart_outlined),
                    ),
                    selectedIcon: Badge.count(
                      count: pts.length,
                      isLabelVisible: pts.isNotEmpty,
                      child: const Icon(Icons.table_chart),
                    ),
                    label: 'Tabella',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings),
                    label: 'Impostazioni',
                  ),
                ],
              ),
      ),
    );
  }
}
