import 'dart:io';
import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';

class SurveyHeader extends StatefulWidget {
  const SurveyHeader({
    super.key,
    required this.projectTitle,
    required this.projectStatus,
    required this.savedProjectsCount,
    required this.surveyDateTime,
    required this.startCoordinates,
    this.isLocating = false,
    required this.distoModel,
    required this.photoSource,
    this.plan1ImgPath,
    this.plan2ImgPath,
    required this.isDarkTheme,
    required this.userEmail,
    this.userDisplayName,
    this.userPhotoUrl,
    this.isAuthBusy = false,
    required this.onProjectTitleChanged,
    required this.onSurveyDateTimeChanged,
    required this.onRefreshSurveyDateTime,
    required this.onStartCoordinatesChanged,
    required this.onCaptureCoordinates,
    required this.onDistoModelChanged,
    required this.onPhotoSourceChanged,
    required this.onCapturePlan,
    required this.onRemovePlan,
    required this.onPreviewPhoto,
    required this.onUnlockProject,
    required this.onOpenProjectsManager,
    required this.onToggleTheme,
    required this.onSignIn,
    required this.onSignOut,
    required this.onOpenSettings,
  });

  final String projectTitle;
  final ProjectStatus projectStatus;
  final int savedProjectsCount;
  final String surveyDateTime;
  final String startCoordinates;
  final bool isLocating;
  final DistoModel distoModel;
  final PhotoSource photoSource;
  final String? plan1ImgPath;
  final String? plan2ImgPath;
  final bool isDarkTheme;
  final String? userEmail;
  final String? userDisplayName;
  final String? userPhotoUrl;
  final bool isAuthBusy;
  final ValueChanged<String> onProjectTitleChanged;
  final ValueChanged<String> onSurveyDateTimeChanged;
  final VoidCallback onRefreshSurveyDateTime;
  final ValueChanged<String> onStartCoordinatesChanged;
  final VoidCallback onCaptureCoordinates;
  final ValueChanged<DistoModel> onDistoModelChanged;
  final ValueChanged<PhotoSource> onPhotoSourceChanged;
  final ValueChanged<int> onCapturePlan;
  final ValueChanged<int> onRemovePlan;
  final void Function(String path, String title) onPreviewPhoto;
  final VoidCallback onUnlockProject;
  final VoidCallback onOpenProjectsManager;
  final VoidCallback onToggleTheme;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;
  final VoidCallback onOpenSettings;

  @override
  State<SurveyHeader> createState() => _SurveyHeaderState();
}

class _SurveyHeaderState extends State<SurveyHeader> {
  late final TextEditingController _controller;
  late final TextEditingController _dateTimeController;
  late final TextEditingController _coordsController;

  String _displayDateTime(String raw) => raw.replaceAll('T', ' ');

  String _wireDateTime(String text) {
    final trimmed = text.trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}').hasMatch(trimmed)) {
      return trimmed.replaceFirst(' ', 'T');
    }
    return text;
  }

  Future<void> _pickDateTime() async {
    if (widget.projectStatus == ProjectStatus.closed) return;
    final normalized = _wireDateTime(widget.surveyDateTime);
    final initial = DateTime.tryParse(normalized) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    widget.onSurveyDateTimeChanged(formatLocalDateTimeInput(picked));
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.projectTitle);
    _dateTimeController =
        TextEditingController(text: _displayDateTime(widget.surveyDateTime));
    _coordsController = TextEditingController(text: widget.startCoordinates);
  }

  @override
  void didUpdateWidget(covariant SurveyHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.projectTitle != _controller.text) {
      _controller.text = widget.projectTitle;
    }
    final displayDt = _displayDateTime(widget.surveyDateTime);
    if (displayDt != _dateTimeController.text) {
      _dateTimeController.text = displayDt;
    }
    if (widget.startCoordinates != _coordsController.text) {
      _coordsController.text = widget.startCoordinates;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _dateTimeController.dispose();
    _coordsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isClosed = widget.projectStatus == ProjectStatus.closed;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: Container(color: const Color(0xFF1E1B18)),
              ),
              Positioned.fill(
                child: Opacity(
                  opacity: 0.32,
                  child: Image.asset(
                    'assets/images/img_hero_survey.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF1E1B18).withValues(alpha: 0.82),
                        const Color(0xFF1E1B18).withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.leicaRed,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.85),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.leicaRed.withValues(alpha: 0.4),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Transform.scale(
                          scale: 1.38,
                          child: Image.asset(
                            'assets/images/leica_red_badge_icon.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Text(
                                'Leica',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'serif',
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rilievo Disto',
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'OCR display, dettatura vocale e mirino collimato',
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: const Color(0xFFD6D3D1)),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (widget.userEmail != null)
                      PopupMenuButton<String>(
                        tooltip: 'Account Google (${widget.userEmail})',
                        onSelected: (value) {
                          if (value == 'settings') {
                            widget.onOpenSettings();
                          } else if (value == 'switch') {
                            widget.onSignIn();
                          } else if (value == 'signout') {
                            widget.onSignOut();
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem<String>(
                            enabled: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.userDisplayName?.trim().isNotEmpty ==
                                          true
                                      ? widget.userDisplayName!
                                      : 'Account Google',
                                  style: theme.textTheme.titleSmall,
                                ),
                                Text(
                                  widget.userEmail!,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem<String>(
                            value: 'settings',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.settings_outlined),
                              title: Text('Impostazioni e versione'),
                            ),
                          ),
                          const PopupMenuItem<String>(
                            value: 'switch',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.switch_account_outlined),
                              title: Text('Cambia account Google'),
                            ),
                          ),
                          const PopupMenuItem<String>(
                            value: 'signout',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.logout,
                                color: AppColors.crosshairRed,
                              ),
                              title: Text(
                                'Disconnetti',
                                style: TextStyle(color: AppColors.crosshairRed),
                              ),
                            ),
                          ),
                        ],
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  CircleAvatar(
                                    radius: 13,
                                    backgroundColor: AppColors.distoOrange,
                                    backgroundImage: (widget.userPhotoUrl !=
                                                null &&
                                            widget.userPhotoUrl!.isNotEmpty)
                                        ? NetworkImage(widget.userPhotoUrl!)
                                        : null,
                                    child: (widget.userPhotoUrl == null ||
                                            widget.userPhotoUrl!.isEmpty)
                                        ? const Icon(
                                            Icons.person,
                                            size: 16,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                  Positioned(
                                    right: -1,
                                    bottom: -1,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF22C55E),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFF1E1B18),
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.keyboard_arrow_down,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      InkWell(
                        onTap: widget.isAuthBusy ? null : widget.onSignIn,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: widget.isAuthBusy
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.person,
                                        color: Colors.white,
                                        size: 15,
                                      ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.isAuthBusy ? 'Accesso...' : 'Accedi',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    IconButton(
                      onPressed: widget.onOpenSettings,
                      tooltip: 'Impostazioni account e versione app',
                      icon: const Icon(
                        Icons.settings_outlined,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onToggleTheme,
                      tooltip: 'Cambia tema chiaro/scuro',
                      icon: Icon(
                        widget.isDarkTheme
                            ? Icons.light_mode
                            : Icons.dark_mode,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isClosed) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.crosshairRed.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.crosshairRed.withValues(alpha: 0.45),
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
                            'Progetto chiuso in memoria.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.crosshairRed,
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: widget.onUnlockProject,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.crosshairRed,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                          ),
                          child: const Text(
                            'Riapri',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Cantiere / Progetto',
                      style: theme.textTheme.labelMedium,
                    ),
                    TextButton.icon(
                      onPressed: widget.onOpenProjectsManager,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(
                        Icons.folder_open,
                        size: 15,
                        color: scheme.primary,
                      ),
                      label: Text(
                        'Progetti (${widget.savedProjectsCount})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _controller,
                  enabled: !isClosed,
                  onChanged: widget.onProjectTitleChanged,
                  decoration: InputDecoration(
                    hintText: 'Es. Rilievo Facciata Sud - Lotto 2',
                    prefixIcon: const Icon(Icons.architecture_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _dateTimeController,
                        enabled: !isClosed,
                        onChanged: (v) =>
                            widget.onSurveyDateTimeChanged(_wireDateTime(v)),
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Data e ora',
                          hintText: '2026-12-08 09:30',
                          prefixIcon: IconButton(
                            onPressed: isClosed ? null : _pickDateTime,
                            tooltip: 'Scegli data e ora',
                            icon: const Icon(Icons.event_available_outlined,
                                size: 20),
                          ),
                          suffixIcon: IconButton(
                            onPressed:
                                isClosed ? null : widget.onRefreshSurveyDateTime,
                            tooltip: 'Imposta data e ora attuali',
                            icon: const Icon(Icons.update, size: 20),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _coordsController,
                        enabled: !isClosed,
                        onChanged: widget.onStartCoordinatesChanged,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Coordinate GPS',
                          hintText: '45.4642, 9.1900',
                          prefixIcon:
                              const Icon(Icons.location_on_outlined, size: 20),
                          suffixIcon: IconButton(
                            onPressed: (widget.isLocating || isClosed)
                                ? null
                                : widget.onCaptureCoordinates,
                            tooltip: 'Acquisisci coordinate GPS',
                            icon: widget.isLocating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location, size: 20),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Strumento row with checkmark + bold red on active selection
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'STRUMENTO',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: _RedCheckSegmented<DistoModel>(
                        items: const [
                          (DistoModel.classic, 'Classic'),
                          (DistoModel.d5, 'D5'),
                        ],
                        selected: widget.distoModel,
                        disabled: isClosed,
                        onSelected: widget.onDistoModelChanged,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Sorgente row: compact so Fotocamera never overflows right edge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'SORGENTE',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: _RedCheckSegmented<PhotoSource>(
                          items: const [
                            (PhotoSource.camera, 'Fotocamera'),
                            (PhotoSource.gallery, 'Galleria'),
                          ],
                          selected: widget.photoSource,
                          compact: true,
                          onSelected: widget.onPhotoSourceChanged,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _PlanimetriaHeaderRow(
                  label: 'Carica planimetria 1',
                  planNumber: 1,
                  imagePath: widget.plan1ImgPath,
                  photoSource: widget.photoSource,
                  disabled: isClosed,
                  onCapture: () => widget.onCapturePlan(1),
                  onRemove: () => widget.onRemovePlan(1),
                  onPreview: () {
                    final p = widget.plan1ImgPath;
                    if (p != null) widget.onPreviewPhoto(p, 'Planimetria 1');
                  },
                ),
                const SizedBox(height: 6),
                _PlanimetriaHeaderRow(
                  label: 'Planimetria 2',
                  planNumber: 2,
                  imagePath: widget.plan2ImgPath,
                  photoSource: widget.photoSource,
                  disabled: isClosed,
                  onCapture: () => widget.onCapturePlan(2),
                  onRemove: () => widget.onRemovePlan(2),
                  onPreview: () {
                    final p = widget.plan2ImgPath;
                    if (p != null) widget.onPreviewPhoto(p, 'Planimetria 2');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RedCheckSegmented<T> extends StatelessWidget {
  const _RedCheckSegmented({
    required this.items,
    required this.selected,
    required this.onSelected,
    this.disabled = false,
    this.compact = false,
  });

  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool disabled;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: items.map((entry) {
          final value = entry.$1;
          final label = entry.$2;
          final isSelected = value == selected;
          final redColor =
              isDark ? const Color(0xFFFCA5A5) : AppColors.crosshairRed;

          return InkWell(
            onTap: disabled ? null : () => onSelected(value),
            borderRadius: BorderRadius.circular(9),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 12,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: isSelected
                    ? (isDark ? const Color(0xFF1E1B18) : Colors.white)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: isSelected
                      ? redColor.withValues(alpha: 0.7)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSelected) ...[
                    Icon(
                      Icons.check,
                      size: compact ? 13 : 14,
                      color: redColor,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: compact ? 11.5 : 12.5,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w500,
                      color: isSelected ? redColor : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PlanimetriaHeaderRow extends StatelessWidget {
  const _PlanimetriaHeaderRow({
    required this.label,
    required this.planNumber,
    required this.imagePath,
    required this.photoSource,
    required this.disabled,
    required this.onCapture,
    required this.onRemove,
    required this.onPreview,
  });

  final String label;
  final int planNumber;
  final String? imagePath;
  final PhotoSource photoSource;
  final bool disabled;
  final VoidCallback onCapture;
  final VoidCallback onRemove;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.labelMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (imagePath != null) ...[
              SizedBox(
                width: 48,
                height: 36,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: onPreview,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          color: const Color(0xFF1C1917),
                          child: Image.file(
                            File(imagePath!),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    if (!disabled)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: onRemove,
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                              color: AppColors.crosshairRed,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
            ],
            SizedBox(
              height: 36,
              child: FilledButton.icon(
                onPressed: disabled ? null : onCapture,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: Icon(
                  photoSource == PhotoSource.gallery
                      ? Icons.photo_library
                      : Icons.camera_alt,
                  size: 15,
                ),
                label: Text(
                  photoSource == PhotoSource.gallery ? 'Galleria' : 'Foto',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
