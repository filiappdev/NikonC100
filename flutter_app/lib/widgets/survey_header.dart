import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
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
    required this.photoSource,
    required this.plan1ImgPath,
    required this.plan2ImgPath,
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
    required this.onLoadPlan1,
    required this.onRemovePlan1,
    required this.onLoadPlan2,
    required this.onRemovePlan2,
    required this.onUnlockProject,
  });

  final String projectTitle;
  final String surveyDateTime;
  final String startCoordinates;
  final List<SurveyStation> stations;
  final PhotoSource photoSource;
  final String? plan1ImgPath;
  final String? plan2ImgPath;
  final ProjectStatus projectStatus;
  final bool isLocating;
  final ValueChanged<String> onProjectTitleChanged;
  final ValueChanged<String> onSurveyDateTimeChanged;
  final VoidCallback onRefreshSurveyDateTime;
  final ValueChanged<String> onStartCoordinatesChanged;
  final VoidCallback onCaptureGps;
  final ValueChanged<PhotoSource> onPhotoSourceSelected;
  final void Function(int index, {String? name, String? height}) onStationChanged;
  final VoidCallback onAddStation;
  final ValueChanged<int> onRemoveStation;
  final ValueChanged<int> onOpenStationPlanPin;
  final VoidCallback onLoadPlan1;
  final VoidCallback onRemovePlan1;
  final VoidCallback onLoadPlan2;
  final VoidCallback onRemovePlan2;
  final VoidCallback onUnlockProject;

  @override
  State<SurveyHeader> createState() => _SurveyHeaderState();
}

class _SurveyHeaderState extends State<SurveyHeader> {
  late final TextEditingController _titleController;
  late final TextEditingController _dateTimeController;
  late final TextEditingController _coordsController;
  final List<TextEditingController> _stationNameCtrls = [];
  final List<TextEditingController> _stationHeightCtrls = [];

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
      _stationNameCtrls.add(TextEditingController(text: widget.stations[idx].name));
      _stationHeightCtrls
          .add(TextEditingController(text: widget.stations[idx].height));
    }
    while (_stationNameCtrls.length > targetLen) {
      _stationNameCtrls.removeLast().dispose();
      _stationHeightCtrls.removeLast().dispose();
    }
    for (var i = 0; i < targetLen; i++) {
      if (_stationNameCtrls[i].text != widget.stations[i].name) {
        _stationNameCtrls[i].text = widget.stations[i].name;
      }
      if (_stationHeightCtrls[i].text != widget.stations[i].height) {
        _stationHeightCtrls[i].text = widget.stations[i].height;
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
    super.dispose();
  }

  Future<void> _pickDateTimeNative(BuildContext context) async {
    final parsed =
        DateTime.tryParse(widget.surveyDateTime) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: parsed,
      firstDate: DateTime(2015),
      lastDate: DateTime(2050),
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
        widget.plan1ImgPath != null || widget.plan2ImgPath != null;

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
                Icon(Icons.business_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'CANTIERE E STAZIONI',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 10),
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
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Data e ora rilievo',
                      prefixIcon: const Icon(Icons.event_outlined, size: 18),
                      suffixIcon: isClosed
                          ? null
                          : IconButton(
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                widget.onRefreshSurveyDateTime();
                              },
                              icon: const Icon(Icons.schedule, size: 18),
                              tooltip: 'Imposta adesso',
                            ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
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
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 46,
                  child: FilledButton.tonalIcon(
                    onPressed: (isClosed || widget.isLocating)
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            widget.onCaptureGps();
                          },
                    icon: widget.isLocating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.gps_fixed, size: 18),
                    label: const Text('GPS'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'SORGENTE FOTO:',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SegmentedButton<PhotoSource>(
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: PhotoSource.camera,
                        icon: Icon(Icons.camera_alt_outlined, size: 16),
                        label: Text('Fotocamera'),
                      ),
                      ButtonSegment(
                        value: PhotoSource.gallery,
                        icon: Icon(Icons.photo_library_outlined, size: 16),
                        label: Text('Galleria'),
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
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.location_on,
                  size: 16,
                  color: AppColors.stationBlue,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'STAZIONI (${widget.stations.length})',
                    style: theme.textTheme.labelLarge,
                  ),
                ),
                if (!isClosed)
                  TextButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      widget.onAddStation();
                    },
                    icon: const Icon(Icons.add_circle_outline, size: 17),
                    label: const Text('Aggiungi stazione'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < widget.stations.length; i++) ...[
              _StationRow(
                index: i,
                station: widget.stations[i],
                nameController: _stationNameCtrls[i],
                heightController: _stationHeightCtrls[i],
                enabled: !isClosed,
                hasAnyPlan: hasAnyPlan,
                canDelete: widget.stations.length > 1,
                onNameChanged: (val) =>
                    widget.onStationChanged(i, name: val),
                onHeightChanged: (val) =>
                    widget.onStationChanged(i, height: val),
                onPinTap: () => widget.onOpenStationPlanPin(i),
                onDelete: () => widget.onRemoveStation(i),
              ),
              if (i < widget.stations.length - 1) const SizedBox(height: 8),
            ],
            const SizedBox(height: 14),
            Text('PLANIMETRIE DI CANTIERE', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _PlanTileButton(
                    title: 'Planimetria 1',
                    imagePath: widget.plan1ImgPath,
                    enabled: !isClosed,
                    onPick: widget.onLoadPlan1,
                    onRemove: widget.onRemovePlan1,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PlanTileButton(
                    title: 'Planimetria 2',
                    imagePath: widget.plan2ImgPath,
                    enabled: !isClosed,
                    onPick: widget.onLoadPlan2,
                    onRemove: widget.onRemovePlan2,
                  ),
                ),
              ],
            ),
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
    required this.enabled,
    required this.hasAnyPlan,
    required this.canDelete,
    required this.onNameChanged,
    required this.onHeightChanged,
    required this.onPinTap,
    required this.onDelete,
  });

  final int index;
  final SurveyStation station;
  final TextEditingController nameController;
  final TextEditingController heightController;
  final bool enabled;
  final bool hasAnyPlan;
  final bool canDelete;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onHeightChanged;
  final VoidCallback onPinTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPin = station.planParams != null;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasPin
              ? AppColors.stationBlue.withValues(alpha: 0.45)
              : scheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: TextField(
              controller: nameController,
              enabled: enabled,
              onChanged: onNameChanged,
              decoration: InputDecoration(
                labelText: 'STAZIONE ${index + 1}',
                hintText: 'Es. ST${index + 1}',
                fillColor: scheme.surface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: TextField(
              controller: heightController,
              enabled: enabled,
              onChanged: onHeightChanged,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              style: const TextStyle(fontFamily: AppTheme.fontMono),
              decoration: InputDecoration(
                labelText: 'Alt. m',
                hintText: '1.55',
                fillColor: scheme.surface,
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            onPressed: enabled ? onPinTap : null,
            style: IconButton.styleFrom(
              backgroundColor: hasPin
                  ? AppColors.stationBlue
                  : (hasAnyPlan ? AppColors.stationBlueSoft : null),
              foregroundColor: hasPin
                  ? Colors.white
                  : (hasAnyPlan ? AppColors.stationBlue : null),
            ),
            icon: const Icon(Icons.location_on_outlined, size: 20),
            tooltip: hasPin
                ? 'Modifica pin blu su Plan ${station.planIndex}'
                : 'Posiziona pin blu su planimetria',
          ),
          if (canDelete && enabled)
            IconButton(
              onPressed: onDelete,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: AppColors.crosshairRed,
              ),
              tooltip: 'Rimuovi stazione',
            ),
        ],
      ),
    );
  }
}

class _PlanTileButton extends StatelessWidget {
  const _PlanTileButton({
    required this.title,
    required this.imagePath,
    required this.enabled,
    required this.onPick,
    required this.onRemove,
  });

  final String title;
  final String? imagePath;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasFile = imagePath != null && File(imagePath!).existsSync();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasFile
              ? AppColors.resedaGreen.withValues(alpha: 0.65)
              : scheme.outline.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: hasFile
                ? () => showDialog<void>(
                      context: context,
                      builder: (_) => PhotoPreviewDialog(
                        imagePath: imagePath!,
                        title: title,
                      ),
                    )
                : (enabled ? onPick : null),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 44,
                height: 44,
                color: scheme.surfaceContainerHighest,
                child: hasFile
                    ? Image.file(File(imagePath!), fit: BoxFit.cover)
                    : Icon(
                        Icons.map_outlined,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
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
                      color: enabled ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (hasFile && enabled)
            IconButton(
              onPressed: onRemove,
              icon: const Icon(
                Icons.delete_outline,
                size: 18,
                color: AppColors.crosshairRed,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              tooltip: 'Rimuovi $title',
            ),
        ],
      ),
    );
  }
}
