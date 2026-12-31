import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'photo_preview_dialog.dart';

class SurveyHeader extends StatefulWidget {
  const SurveyHeader({
    super.key,
    required this.projectTitle,
    required this.surveyDateTime,
    required this.startCoordinates,
    required this.stations,
    required this.computedStationGrounds,
    required this.photoSource,
    required this.planImgPaths,
    required this.projectStatus,
    required this.isLocating,
    required this.onProjectTitleChanged,
    required this.onSurveyDateTimeChanged,
    required this.onRefreshSurveyDateTime,
    required this.onStartCoordinatesChanged,
    required this.onCaptureGps,
    required this.onPhotoSourceSelected,
    required this.onStationChanged,
    required this.onAddStation,
    required this.onRemoveStation,
    required this.onOpenStationPlanPin,
    required this.onLoadPlan,
    required this.onRemovePlan,
    required this.onAddPlan,
    required this.onRemovePlanSlot,
    required this.onUnlockProject,
    this.onOpenManual,
  });

  final String projectTitle;
  final String surveyDateTime;
  final String startCoordinates;
  final List<SurveyStation> stations;
  final List<double> computedStationGrounds;
  final PhotoSource photoSource;
  final List<String?> planImgPaths;
  final ProjectStatus projectStatus;
  final bool isLocating;
  final ValueChanged<String> onProjectTitleChanged;
  final ValueChanged<String> onSurveyDateTimeChanged;
  final VoidCallback onRefreshSurveyDateTime;
  final ValueChanged<String> onStartCoordinatesChanged;
  final VoidCallback onCaptureGps;
  final ValueChanged<PhotoSource> onPhotoSourceSelected;
  final void Function(
    int index, {
    String? name,
    String? height,
    String? groundElevation,
  }) onStationChanged;
  final VoidCallback onAddStation;
  final ValueChanged<int> onRemoveStation;
  final ValueChanged<int> onOpenStationPlanPin;
  final ValueChanged<int> onLoadPlan;
  final ValueChanged<int> onRemovePlan;
  final VoidCallback onAddPlan;
  final ValueChanged<int> onRemovePlanSlot;
  final VoidCallback onUnlockProject;
  final VoidCallback? onOpenManual;

  @override
  State<SurveyHeader> createState() => _SurveyHeaderState();
}

class _SurveyHeaderState extends State<SurveyHeader> {
  late final TextEditingController _titleController;
  late final TextEditingController _dateTimeController;
  late final TextEditingController _coordsController;
  final List<TextEditingController> _stationNameCtrls = [];
  final List<TextEditingController> _stationHeightCtrls = [];
  final List<TextEditingController> _stationGroundCtrls = [];

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.projectTitle);
    _dateTimeController = TextEditingController(text: widget.surveyDateTime);
    _coordsController = TextEditingController(text: widget.startCoordinates);
    _syncStationControllers();
  }

  void _syncStationControllers() {
    final targetLen = widget.stations.length;
    while (_stationNameCtrls.length < targetLen) {
      final idx = _stationNameCtrls.length;
      _stationNameCtrls
          .add(TextEditingController(text: widget.stations[idx].name));
      _stationHeightCtrls
          .add(TextEditingController(text: widget.stations[idx].height));
      _stationGroundCtrls.add(
        TextEditingController(text: widget.stations[idx].groundElevation),
      );
    }
    while (_stationNameCtrls.length > targetLen) {
      _stationNameCtrls.removeLast().dispose();
      _stationHeightCtrls.removeLast().dispose();
      _stationGroundCtrls.removeLast().dispose();
    }
    for (var i = 0; i < targetLen; i++) {
      if (_stationNameCtrls[i].text != widget.stations[i].name) {
        _stationNameCtrls[i].text = widget.stations[i].name;
      }
      if (_stationHeightCtrls[i].text != widget.stations[i].height) {
        _stationHeightCtrls[i].text = widget.stations[i].height;
      }
      if (_stationGroundCtrls[i].text != widget.stations[i].groundElevation) {
        _stationGroundCtrls[i].text = widget.stations[i].groundElevation;
      }
    }
  }

  @override
  void didUpdateWidget(covariant SurveyHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_titleController.text != widget.projectTitle) {
      _titleController.text = widget.projectTitle;
    }
    if (_dateTimeController.text != widget.surveyDateTime) {
      _dateTimeController.text = widget.surveyDateTime;
    }
    if (_coordsController.text != widget.startCoordinates) {
      _coordsController.text = widget.startCoordinates;
    }
    _syncStationControllers();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _dateTimeController.dispose();
    _coordsController.dispose();
    for (final c in _stationNameCtrls) {
      c.dispose();
    }
    for (final c in _stationHeightCtrls) {
      c.dispose();
    }
    for (final c in _stationGroundCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDateTimeNative(BuildContext context) async {
    final parsed =
        DateTime.tryParse(widget.surveyDateTime) ?? DateTime.now();
    final minDate = DateTime(2015);
    final maxDate = DateTime(2050);
    final initialDate = parsed.isBefore(minDate)
        ? minDate
        : (parsed.isAfter(maxDate) ? maxDate : parsed);
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: minDate,
      lastDate: maxDate,
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(parsed),
    );
    if (time == null) return;
    final dt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    widget.onSurveyDateTimeChanged(formatLocalDateTimeInput(dt));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isClosed = widget.projectStatus == ProjectStatus.closed;
    final hasAnyPlan =
        widget.planImgPaths.any((p) => p != null && p.isNotEmpty);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isClosed) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.crosshairRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.crosshairRed.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      size: 16,
                      color: AppColors.crosshairRed,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Progetto chiuso in archivio (sola lettura).',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.crosshairRed,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: widget.onUnlockProject,
                      icon: const Icon(Icons.lock_open_rounded, size: 15),
                      label: const Text('Riapri'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.excelGreen,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Icon(Icons.business_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cantiere e Stazioni',
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.onOpenManual != null)
                  TextButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      widget.onOpenManual!();
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_outlined, size: 17),
                    label: const Text(
                      'Manuale',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              enabled: !isClosed,
              onChanged: widget.onProjectTitleChanged,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nome Cantiere / Progetto',
                hintText: 'Es. Rilievo piazzale nord',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _dateTimeController,
                    enabled: !isClosed,
                    onChanged: widget.onSurveyDateTimeChanged,
                    readOnly: true,
                    onTap: isClosed ? null : () => _pickDateTimeNative(context),
                    style: const TextStyle(
                      fontFamily: AppTheme.fontMono,
                      fontSize: 12.5,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Data e ora rilievo',
                      prefixIcon: Icon(Icons.event_outlined, size: 18),
                      prefixIconConstraints: BoxConstraints(
                        minWidth: 36,
                        minHeight: 46,
                      ),
                      contentPadding: EdgeInsets.fromLTRB(2, 14, 10, 14),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 92,
                  height: 48,
                  child: Tooltip(
                    message: 'Imposta adesso',
                    child: FilledButton.icon(
                      onPressed: isClosed
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              widget.onRefreshSurveyDateTime();
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        disabledBackgroundColor:
                            scheme.surfaceContainerHighest,
                        disabledForegroundColor:
                            scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        elevation: 1,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(92, 48),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Ora',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _coordsController,
                    enabled: !isClosed,
                    onChanged: widget.onStartCoordinatesChanged,
                    style: const TextStyle(
                      fontFamily: AppTheme.fontMono,
                      fontSize: 12.5,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Coordinate GPS inizio',
                      hintText: 'Lat, Lon',
                      prefixIcon: Icon(Icons.my_location_outlined, size: 18),
                      prefixIconConstraints: BoxConstraints(
                        minWidth: 36,
                        minHeight: 46,
                      ),
                      contentPadding: EdgeInsets.fromLTRB(2, 14, 10, 14),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 92,
                  height: 48,
                  child: Tooltip(
                    message: 'Acquisisci coordinate GPS',
                    child: FilledButton.icon(
                      onPressed: (isClosed || widget.isLocating)
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              widget.onCaptureGps();
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        disabledBackgroundColor:
                            scheme.surfaceContainerHighest,
                        disabledForegroundColor:
                            scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        elevation: 1,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(92, 48),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: widget.isLocating
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: scheme.onSurfaceVariant,
                              ),
                            )
                          : const Icon(Icons.gps_fixed, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'GPS',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Text(
                  'Sorgente foto',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SegmentedButton<PhotoSource>(
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: PhotoSource.camera,
                        icon: Icon(Icons.camera_alt_outlined, size: 16),
                        label: Text(
                          'Camera',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                      ButtonSegment(
                        value: PhotoSource.gallery,
                        icon: Icon(Icons.photo_library_outlined, size: 16),
                        label: Text(
                          'Galleria',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ],
                    selected: {widget.photoSource},
                    onSelectionChanged: (sel) {
                      if (sel.isNotEmpty) {
                        HapticFeedback.selectionClick();
                        widget.onPhotoSourceSelected(sel.first);
                      }
                    },
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Icon(
                  Icons.map_outlined,
                  size: 18,
                  color: AppColors.stationBlue,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Planimetrie di cantiere (${widget.planImgPaths.length})',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (!isClosed)
                  FilledButton.tonalIcon(
                    onPressed: widget.planImgPaths.length >= kMaxPlanCount
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            widget.onAddPlan();
                          },
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Aggiungi'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < widget.planImgPaths.length; i += 2) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _PlanTileButton(
                      planNumber: i + 1,
                      title: 'Planimetria ${i + 1}',
                      imagePath: widget.planImgPaths[i],
                      enabled: !isClosed,
                      canRemoveSlot: !isClosed && (i + 1) > kDefaultPlanCount,
                      onPick: () => widget.onLoadPlan(i + 1),
                      onRemoveImage: () => widget.onRemovePlan(i + 1),
                      onRemoveSlot: () => widget.onRemovePlanSlot(i + 1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: i + 1 < widget.planImgPaths.length
                        ? _PlanTileButton(
                            planNumber: i + 2,
                            title: 'Planimetria ${i + 2}',
                            imagePath: widget.planImgPaths[i + 1],
                            enabled: !isClosed,
                            canRemoveSlot:
                                !isClosed && (i + 2) > kDefaultPlanCount,
                            onPick: () => widget.onLoadPlan(i + 2),
                            onRemoveImage: () => widget.onRemovePlan(i + 2),
                            onRemoveSlot: () => widget.onRemovePlanSlot(i + 2),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
              if (i + 2 < widget.planImgPaths.length) const SizedBox(height: 10),
            ],
            const Divider(height: 24),
            Row(
              children: [
                const Icon(
                  Icons.change_history_rounded,
                  size: 18,
                  color: AppColors.crosshairRed,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Stazioni (${widget.stations.length})',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (!isClosed)
                  FilledButton.tonalIcon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      widget.onAddStation();
                    },
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Stazione'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < widget.stations.length; i++) ...[
              _StationRow(
                index: i,
                station: widget.stations[i],
                nameController: _stationNameCtrls[i],
                heightController: _stationHeightCtrls[i],
                groundController: _stationGroundCtrls[i],
                computedGroundHint: i < widget.computedStationGrounds.length
                    ? widget.computedStationGrounds[i].toStringAsFixed(2)
                    : '0.00',
                enabled: !isClosed,
                hasAnyPlan: hasAnyPlan,
                canDelete: widget.stations.length > 1,
                onNameChanged: (val) =>
                    widget.onStationChanged(i, name: val),
                onHeightChanged: (val) =>
                    widget.onStationChanged(i, height: val),
                onGroundChanged: (val) =>
                    widget.onStationChanged(i, groundElevation: val),
                onPinTap: () => widget.onOpenStationPlanPin(i),
                onDelete: () => widget.onRemoveStation(i),
              ),
              if (i < widget.stations.length - 1) const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _StationRow extends StatelessWidget {
  const _StationRow({
    required this.index,
    required this.station,
    required this.nameController,
    required this.heightController,
    required this.groundController,
    required this.computedGroundHint,
    required this.enabled,
    required this.hasAnyPlan,
    required this.canDelete,
    required this.onNameChanged,
    required this.onHeightChanged,
    required this.onGroundChanged,
    required this.onPinTap,
    required this.onDelete,
  });

  final int index;
  final SurveyStation station;
  final TextEditingController nameController;
  final TextEditingController heightController;
  final TextEditingController groundController;
  final String computedGroundHint;
  final bool enabled;
  final bool hasAnyPlan;
  final bool canDelete;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onHeightChanged;
  final ValueChanged<String> onGroundChanged;
  final VoidCallback onPinTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPin = station.planParams != null;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canDelete && enabled) ...[
              Row(
                children: [
                  Text(
                    'Stazione ${index + 1}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: onDelete,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'Rimuovi',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: scheme.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 13,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextField(
                          controller: nameController,
                          enabled: enabled,
                          onChanged: onNameChanged,
                          decoration: InputDecoration(
                            labelText: 'Stazione ${index + 1}',
                            hintText: 'Es. ST${index + 1}',
                            fillColor: scheme.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: heightController,
                          enabled: enabled,
                          onChanged: onHeightChanged,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          style: const TextStyle(fontFamily: AppTheme.fontMono),
                          decoration: InputDecoration(
                            labelText: 'Alt. str. (m)',
                            hintText: '1.55',
                            fillColor: scheme.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: groundController,
                          enabled: enabled,
                          onChanged: onGroundChanged,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          style: const TextStyle(fontFamily: AppTheme.fontMono),
                          decoration: InputDecoration(
                            labelText: 'Q. terra rel. ST1',
                            hintText: computedGroundHint,
                            fillColor: scheme.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 10,
                    child: Tooltip(
                      message: hasPin
                          ? 'Modifica posizione stazione in planimetria'
                          : 'Riferisci la stazione in planimetria',
                      child: Semantics(
                        button: true,
                        label: hasPin
                            ? 'Riferita in planimetria'
                            : 'Riferisci in planimetria',
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: hasPin
                                  ? AppColors.crosshairRed
                                  : (hasAnyPlan
                                      ? scheme.primary
                                      : scheme.outlineVariant),
                              width: hasPin ? 2 : 1.5,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12.5),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                const SizedBox.shrink(),
                                Positioned.fill(
                                  child: Opacity(
                                    opacity: enabled ? 1.0 : 0.55,
                                    child: Image.asset(
                                      'assets/images/station_plan_ref.png',
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 6,
                                    ),
                                    color: hasPin
                                        ? AppColors.crosshairRed
                                            .withValues(alpha: 0.94)
                                        : AppColors.lightOnSurface
                                            .withValues(alpha: 0.92),
                                    child: Text(
                                      hasPin
                                          ? 'RIFERITA IN\nPLANIMETRIA'
                                          : 'RIFERISCI IN\nPLANIMETRIA',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        height: 1.15,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                ),
                                if (hasPin)
                                  Positioned(
                                    right: 6,
                                    bottom: 6,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: AppColors.crosshairRed,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                Positioned.fill(
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: enabled
                                          ? () {
                                              HapticFeedback.selectionClick();
                                              onPinTap();
                                            }
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanTileButton extends StatelessWidget {
  const _PlanTileButton({
    required this.planNumber,
    required this.title,
    required this.imagePath,
    required this.enabled,
    required this.canRemoveSlot,
    required this.onPick,
    required this.onRemoveImage,
    required this.onRemoveSlot,
  });

  final int planNumber;
  final String title;
  final String? imagePath;
  final bool enabled;
  final bool canRemoveSlot;
  final VoidCallback onPick;
  final VoidCallback onRemoveImage;
  final VoidCallback onRemoveSlot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasFile = imagePath != null && mediaExistsSync(imagePath);

    return Material(
      color: hasFile
          ? scheme.secondaryContainer.withValues(alpha: 0.45)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: hasFile
            ? () => showDialog<void>(
                  context: context,
                  builder: (_) => PhotoPreviewDialog(
                    imagePath: imagePath!,
                    title: title,
                  ),
                )
            : (enabled ? onPick : null),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 42,
                  height: 42,
                  color: scheme.surfaceContainerHigh,
                  child: hasFile
                      ? buildMediaImage(imagePath!, fit: BoxFit.cover)
                      : Icon(
                          Icons.map_outlined,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Plan $planNumber',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    InkWell(
                      onTap: enabled ? onPick : null,
                      child: Text(
                        hasFile ? 'Cambia foto' : 'Carica foto',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color:
                              enabled ? scheme.primary : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasFile && enabled)
                IconButton(
                  onPressed: onRemoveImage,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: scheme.error,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  tooltip: 'Rimuovi foto $title',
                )
              else if (canRemoveSlot)
                IconButton(
                  onPressed: onRemoveSlot,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  tooltip: 'Elimina $title',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
