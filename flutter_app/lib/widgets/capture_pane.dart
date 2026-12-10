import 'dart:io';
import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class CapturePane extends StatefulWidget {
  const CapturePane({
    super.key,
    required this.draft,
    required this.projectStatus,
    required this.photoSource,
    this.plan1ImgPath,
    this.plan2ImgPath,
    required this.hasLastToPoint,
    required this.isOcrRunning,
    required this.listeningField,
    required this.onOpenCameraForScreen,
    required this.onPickScreenFromGallery,
    required this.onRerunOcr,
    required this.onRemoveScreenPhoto,
    required this.onMeasureChanged,
    required this.onFromPointChanged,
    required this.onToPointChanged,
    required this.onNotesChanged,
    required this.onPlanIndexChanged,
    required this.onOpenPlanMarkerEditor,
    required this.onClearDraftPlanMarker,
    required this.onCopyLastToPoint,
    required this.onToggleVoice,
    required this.onOpenCameraForRef,
    required this.onPickRefFromGallery,
    required this.onEditRefCrosshair,
    required this.onRemoveRefPhoto,
    required this.onPreviewPhoto,
    required this.onAddPoint,
  });

  final SurveyDraftState draft;
  final ProjectStatus projectStatus;
  final PhotoSource photoSource;
  final String? plan1ImgPath;
  final String? plan2ImgPath;
  final bool hasLastToPoint;
  final bool isOcrRunning;
  final VoiceField? listeningField;
  final VoidCallback onOpenCameraForScreen;
  final VoidCallback onPickScreenFromGallery;
  final VoidCallback onRerunOcr;
  final VoidCallback onRemoveScreenPhoto;
  final ValueChanged<String> onMeasureChanged;
  final ValueChanged<String> onFromPointChanged;
  final ValueChanged<String> onToPointChanged;
  final ValueChanged<String> onNotesChanged;
  final ValueChanged<int> onPlanIndexChanged;
  final VoidCallback onOpenPlanMarkerEditor;
  final VoidCallback onClearDraftPlanMarker;
  final VoidCallback onCopyLastToPoint;
  final ValueChanged<VoiceField> onToggleVoice;
  final ValueChanged<bool> onOpenCameraForRef;
  final ValueChanged<bool> onPickRefFromGallery;
  final ValueChanged<bool> onEditRefCrosshair;
  final ValueChanged<bool> onRemoveRefPhoto;
  final void Function(String path, String title) onPreviewPhoto;
  final VoidCallback onAddPoint;

  @override
  State<CapturePane> createState() => _CapturePaneState();
}

class _CapturePaneState extends State<CapturePane> {
  late final TextEditingController _measureCtrl;
  late final TextEditingController _fromCtrl;
  late final TextEditingController _toCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _measureCtrl = TextEditingController(text: widget.draft.measure);
    _fromCtrl = TextEditingController(text: widget.draft.fromPoint);
    _toCtrl = TextEditingController(text: widget.draft.toPoint);
    _notesCtrl = TextEditingController(text: widget.draft.notes);
  }

  @override
  void didUpdateWidget(covariant CapturePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController(_measureCtrl, widget.draft.measure);
    _syncController(_fromCtrl, widget.draft.fromPoint);
    _syncController(_toCtrl, widget.draft.toPoint);
    _syncController(_notesCtrl, widget.draft.notes);
  }

  void _syncController(TextEditingController ctrl, String value) {
    if (ctrl.text != value) {
      ctrl.text = value;
      ctrl.selection = TextSelection.collapsed(offset: value.length);
    }
  }

  @override
  void dispose() {
    _measureCtrl.dispose();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isClosed = widget.projectStatus == ProjectStatus.closed;
    final selectedPlanImg = widget.draft.planIndex == 1
        ? widget.plan1ImgPath
        : widget.plan2ImgPath;
    final labelPreview = widget.draft.toPoint.trim().isNotEmpty
        ? widget.draft.toPoint.trim()
        : 'Punto';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('NUOVA BATTUTA / PUNTO', style: theme.textTheme.labelLarge),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: scheme.outline.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('1. Foto dello schermo', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _measureCtrl,
                          enabled: !isClosed,
                          onChanged: widget.onMeasureChanged,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          style: TextStyle(
                            fontFamily: AppTheme.fontMono,
                            fontWeight: FontWeight.bold,
                            fontSize: 22,
                            color: scheme.primary,
                          ),
                          decoration: InputDecoration(
                            hintText: '0.000',
                            suffixText: 'm',
                            suffixStyle: TextStyle(
                              fontFamily: AppTheme.fontMono,
                              fontWeight: FontWeight.bold,
                              color: scheme.onSurfaceVariant,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 132,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 44,
                              child: FilledButton.icon(
                                onPressed: isClosed
                                    ? null
                                    : (widget.photoSource == PhotoSource.gallery
                                        ? widget.onPickScreenFromGallery
                                        : widget.onOpenCameraForScreen),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: Icon(
                                  widget.photoSource == PhotoSource.gallery
                                      ? Icons.photo_library
                                      : Icons.camera_alt,
                                  size: 17,
                                ),
                                label: const Text(
                                  'Foto Disto',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 44,
                              child: FilledButton.icon(
                                onPressed: (widget.isOcrRunning || isClosed)
                                    ? null
                                    : widget.onRerunOcr,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.resedaGreen,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: widget.isOcrRunning
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.document_scanner, size: 17),
                                label: Text(
                                  widget.isOcrRunning ? 'OCR...' : 'Leggi OCR',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (widget.draft.screenImgPath != null) ...[
                    const SizedBox(height: 10),
                    _PhotoPreviewBox(
                      path: widget.draft.screenImgPath!,
                      fit: BoxFit.contain,
                      showRemove: !isClosed,
                      onTap: () => widget.onPreviewPhoto(
                        widget.draft.screenImgPath!,
                        '1. Foto schermo DISTO',
                      ),
                      onRemove: widget.onRemoveScreenPhoto,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('2. Misura da punto', style: theme.textTheme.labelLarge),
                if (widget.hasLastToPoint && !isClosed)
                  TextButton.icon(
                    onPressed: widget.onCopyLastToPoint,
                    icon: const Icon(Icons.content_copy, size: 14),
                    label: const Text(
                      'Copia ultimo "A punto"',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            _VoiceFieldRow(
              controller: _fromCtrl,
              enabled: !isClosed,
              onChanged: widget.onFromPointChanged,
              placeholder: 'Es. Stazione 1 / Spigolo Nord',
              isListening: widget.listeningField == VoiceField.fromPoint,
              onToggleVoice: () => widget.onToggleVoice(VoiceField.fromPoint),
            ),
            const SizedBox(height: 14),
            Text('3. A punto', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            _VoiceFieldRow(
              controller: _toCtrl,
              enabled: !isClosed,
              onChanged: widget.onToPointChanged,
              placeholder: 'Es. Spigolo Sud / Stipite finestra',
              isListening: widget.listeningField == VoiceField.toPoint,
              onToggleVoice: () => widget.onToggleVoice(VoiceField.toPoint),
            ),
            const SizedBox(height: 14),
            Text('4. Note', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            _VoiceFieldRow(
              controller: _notesCtrl,
              enabled: !isClosed,
              onChanged: widget.onNotesChanged,
              placeholder: 'Detta o scrivi una nota...',
              isListening: widget.listeningField == VoiceField.notes,
              onToggleVoice: () => widget.onToggleVoice(VoiceField.notes),
            ),
            const SizedBox(height: 14),
            // PLAN 1 | PLAN 2 selector + clickable planimetria thumbnail after 4. Note
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: scheme.outline.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Planimetria punto',
                          style: theme.textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: scheme.outline.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [1, 2].map((idx) {
                              final selected = widget.draft.planIndex == idx;
                              final redColor = isDark
                                  ? const Color(0xFFFCA5A5)
                                  : AppColors.crosshairRed;
                              return InkWell(
                                onTap: isClosed
                                    ? null
                                    : () => widget.onPlanIndexChanged(idx),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? (isDark
                                            ? const Color(0xFF292420)
                                            : Colors.white)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: selected
                                          ? redColor.withValues(alpha: 0.7)
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (selected) ...[
                                        Icon(Icons.check,
                                            size: 13, color: redColor),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        'PLAN $idx',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          color: selected
                                              ? redColor
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          selectedPlanImg != null
                              ? (widget.draft.planParams != null
                                  ? 'Reticolo impostato ($labelPreview)'
                                  : 'Tocca miniatura per mettere il reticolo')
                              : 'Carica Planimetria ${widget.draft.planIndex} in alto o tocca miniatura',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (selectedPlanImg != null)
                    SizedBox(
                      width: 112,
                      height: 82,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            onTap: isClosed ? null : widget.onOpenPlanMarkerEditor,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1C1917),
                                  border: Border.all(
                                    color: scheme.outline.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(selectedPlanImg),
                                      fit: BoxFit.cover,
                                    ),
                                    if (widget.draft.planParams != null)
                                      CustomPaint(
                                        painter: PlanMarkersPainter(
                                          activeParams: widget.draft.planParams,
                                          activeLabel: labelPreview,
                                        ),
                                      ),
                                    Positioned(
                                      left: 4,
                                      right: 4,
                                      bottom: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              Colors.black.withValues(alpha: 0.72),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          widget.draft.planParams != null
                                              ? 'Modifica'
                                              : 'Metti reticolo',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (widget.draft.planParams != null && !isClosed)
                            Positioned(
                              top: 4,
                              right: 4,
                              child: GestureDetector(
                                onTap: widget.onClearDraftPlanMarker,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: const BoxDecoration(
                                    color: AppColors.crosshairRed,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.close,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    InkWell(
                      onTap: isClosed ? null : widget.onOpenPlanMarkerEditor,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 112,
                        height: 82,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: scheme.outline.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.map_outlined,
                                size: 22, color: scheme.onSurfaceVariant),
                            const SizedBox(height: 4),
                            Text(
                              'Carica Plan ${widget.draft.planIndex}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ReferencePhotoCard(
                    title: '5. Rif. punto DAL PUNTO',
                    imagePath: widget.draft.refDaImgPath,
                    photoSource: widget.photoSource,
                    canEdit: widget.draft.refDaRawPath != null && !isClosed,
                    disabled: isClosed,
                    onCapture: () => widget.photoSource == PhotoSource.gallery
                        ? widget.onPickRefFromGallery(true)
                        : widget.onOpenCameraForRef(true),
                    onEdit: () => widget.onEditRefCrosshair(true),
                    onRemove: () => widget.onRemoveRefPhoto(true),
                    onPreview: () {
                      final p = widget.draft.refDaImgPath;
                      if (p != null) {
                        widget.onPreviewPhoto(
                            p, '5. Riferimento punto DAL PUNTO');
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ReferencePhotoCard(
                    title: '6. Rif. punto AL PUNTO',
                    imagePath: widget.draft.refAImgPath,
                    photoSource: widget.photoSource,
                    canEdit: widget.draft.refARawPath != null && !isClosed,
                    disabled: isClosed,
                    onCapture: () => widget.photoSource == PhotoSource.gallery
                        ? widget.onPickRefFromGallery(false)
                        : widget.onOpenCameraForRef(false),
                    onEdit: () => widget.onEditRefCrosshair(false),
                    onRemove: () => widget.onRemoveRefPhoto(false),
                    onPreview: () {
                      final p = widget.draft.refAImgPath;
                      if (p != null) {
                        widget.onPreviewPhoto(
                            p, '6. Riferimento punto AL PUNTO');
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: isClosed ? null : widget.onAddPoint,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.resedaGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add_circle_outline),
                label: Text(
                  isClosed
                      ? 'Progetto chiuso (riapri con Modifica)'
                      : 'Aggiungi punto a tabella',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPreviewBox extends StatelessWidget {
  const _PhotoPreviewBox({
    required this.path,
    required this.fit,
    required this.showRemove,
    required this.onTap,
    required this.onRemove,
  });

  final String path;
  final BoxFit fit;
  final bool showRemove;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 108,
        color: const Color(0xFF1C1917),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: onTap,
              child: Image.file(File(path), fit: fit),
            ),
            if (showRemove)
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: AppColors.crosshairRed,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: onRemove,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(Icons.close, color: Colors.white, size: 16),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VoiceFieldRow extends StatelessWidget {
  const _VoiceFieldRow({
    required this.controller,
    required this.enabled,
    required this.onChanged,
    required this.placeholder,
    required this.isListening,
    required this.onToggleVoice,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final bool isListening;
  final VoidCallback onToggleVoice;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            enabled: enabled,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: placeholder,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton.filled(
            onPressed: enabled ? onToggleVoice : null,
            style: IconButton.styleFrom(
              backgroundColor:
                  isListening ? AppColors.crosshairRed : scheme.primary,
              foregroundColor: Colors.white,
            ),
            icon: Icon(isListening ? Icons.stop : Icons.mic),
          ),
        ),
      ],
    );
  }
}

class _ReferencePhotoCard extends StatelessWidget {
  const _ReferencePhotoCard({
    required this.title,
    required this.imagePath,
    required this.photoSource,
    required this.canEdit,
    required this.disabled,
    required this.onCapture,
    required this.onEdit,
    required this.onRemove,
    required this.onPreview,
  });

  final String title;
  final String? imagePath;
  final PhotoSource photoSource;
  final bool canEdit;
  final bool disabled;
  final VoidCallback onCapture;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(fontSize: 12),
            maxLines: 2,
          ),
          if (imagePath != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 112,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: onPreview,
                      child: Image.file(File(imagePath!), fit: BoxFit.cover),
                    ),
                    if (!disabled)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Material(
                          color: AppColors.crosshairRed,
                          shape: const CircleBorder(),
                          child: InkWell(
                            onTap: onRemove,
                            customBorder: const CircleBorder(),
                            child: const SizedBox(
                              width: 30,
                              height: 30,
                              child: Icon(Icons.close,
                                  color: Colors.white, size: 14),
                            ),
                          ),
                        ),
                      ),
                    if (canEdit)
                      Positioned(
                        bottom: 4,
                        left: 4,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            onTap: onEdit,
                            borderRadius: BorderRadius.circular(8),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.tune,
                                      color: Colors.white, size: 12),
                                  SizedBox(width: 4),
                                  Text(
                                    'Regola mirino',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: disabled ? null : onCapture,
              icon: Icon(
                photoSource == PhotoSource.gallery
                    ? Icons.photo_library
                    : Icons.gps_fixed,
                size: 16,
              ),
              label: Text(
                photoSource == PhotoSource.gallery ? 'Galleria' : 'Scatta',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
