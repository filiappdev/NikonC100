import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'photo_preview_dialog.dart';

class CapturePane extends StatefulWidget {
  const CapturePane({
    super.key,
    required this.draft,
    required this.distoModel,
    required this.photoSource,
    required this.isOcrRunning,
    required this.isClosed,
    required this.listeningField,
    required this.hasPlan1,
    required this.hasPlan2,
    required this.onPickScreenPhoto,
    required this.onRerunOcr,
    required this.onRemoveScreenPhoto,
    required this.onHaChanged,
    required this.onHdChanged,
    required this.onVdChanged,
    required this.onFromChanged,
    required this.onToChanged,
    required this.onPrismHeightChanged,
    required this.onNotesChanged,
    required this.onCopyLastToPoint,
    required this.onToggleVoice,
    required this.onDraftPlanIndexChanged,
    required this.onOpenDraftPlanMarker,
    required this.onClearDraftPlanMarker,
    required this.onPickRefAPhoto,
    required this.onEditRefACrosshair,
    required this.onRemoveRefAPhoto,
    required this.onAddPoint,
  });

  final SurveyDraftState draft;
  final DistoModel distoModel;
  final PhotoSource photoSource;
  final bool isOcrRunning;
  final bool isClosed;
  final VoiceField? listeningField;
  final bool hasPlan1;
  final bool hasPlan2;
  final VoidCallback onPickScreenPhoto;
  final VoidCallback onRerunOcr;
  final VoidCallback onRemoveScreenPhoto;
  final ValueChanged<String> onHaChanged;
  final ValueChanged<String> onHdChanged;
  final ValueChanged<String> onVdChanged;
  final ValueChanged<String> onFromChanged;
  final ValueChanged<String> onToChanged;
  final ValueChanged<String> onPrismHeightChanged;
  final ValueChanged<String> onNotesChanged;
  final VoidCallback onCopyLastToPoint;
  final ValueChanged<VoiceField> onToggleVoice;
  final ValueChanged<int> onDraftPlanIndexChanged;
  final VoidCallback onOpenDraftPlanMarker;
  final VoidCallback onClearDraftPlanMarker;
  final VoidCallback onPickRefAPhoto;
  final VoidCallback onEditRefACrosshair;
  final VoidCallback onRemoveRefAPhoto;
  final VoidCallback onAddPoint;

  @override
  State<CapturePane> createState() => _CapturePaneState();
}

class _CapturePaneState extends State<CapturePane> {
  late final TextEditingController _haCtrl;
  late final TextEditingController _hdCtrl;
  late final TextEditingController _vdCtrl;
  late final TextEditingController _fromCtrl;
  late final TextEditingController _toCtrl;
  late final TextEditingController _prismCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _haCtrl = TextEditingController(text: widget.draft.ha);
    _hdCtrl = TextEditingController(text: widget.draft.hd);
    _vdCtrl = TextEditingController(text: widget.draft.vd);
    _fromCtrl = TextEditingController(text: widget.draft.fromPoint);
    _toCtrl = TextEditingController(text: widget.draft.toPoint);
    _prismCtrl = TextEditingController(text: widget.draft.prismHeight);
    _notesCtrl = TextEditingController(text: widget.draft.notes);
  }

  @override
  void didUpdateWidget(covariant CapturePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCtrl(_haCtrl, widget.draft.ha);
    _syncCtrl(_hdCtrl, widget.draft.hd);
    _syncCtrl(_vdCtrl, widget.draft.vd);
    _syncCtrl(_fromCtrl, widget.draft.fromPoint);
    _syncCtrl(_toCtrl, widget.draft.toPoint);
    _syncCtrl(_prismCtrl, widget.draft.prismHeight);
    _syncCtrl(_notesCtrl, widget.draft.notes);
  }

  void _syncCtrl(TextEditingController c, String val) {
    if (c.text != val) c.text = val;
  }

  @override
  void dispose() {
    _haCtrl.dispose();
    _hdCtrl.dispose();
    _vdCtrl.dispose();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _prismCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final screenImg = widget.draft.screenImgPath;
    final hasScreenImg = screenImg != null && File(screenImg).existsSync();
    final refAImg = widget.draft.refAImgPath;
    final hasRefA = refAImg != null && File(refAImg).existsSync();
    final hasActivePlan =
        widget.draft.planIndex == 1 ? widget.hasPlan1 : widget.hasPlan2;
    final activePlanParams = widget.draft.planParams;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.center_focus_weak_rounded,
                    size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  '1. SCHERMO NIKON C-100 (HA / HD / VD)',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Preview photo schermata Nikon C-100
                GestureDetector(
                  onTap: hasScreenImg
                      ? () => showDialog<void>(
                            context: context,
                            builder: (_) => PhotoPreviewDialog(
                              imagePath: screenImg,
                              title: '1. Foto schermo Nikon C-100',
                            ),
                          )
                      : (!widget.isClosed ? widget.onPickScreenPhoto : null),
                  child: Stack(
                    children: [
                      Container(
                        width: 110,
                        height: 132,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: hasScreenImg
                                ? scheme.primary
                                : scheme.outline.withValues(alpha: 0.45),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: hasScreenImg
                              ? Image.file(File(screenImg), fit: BoxFit.cover)
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      widget.photoSource == PhotoSource.gallery
                                          ? Icons.photo_library_outlined
                                          : Icons.camera_alt_outlined,
                                      size: 28,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Schermo\nC-100',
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
                      if (hasScreenImg && !widget.isClosed)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: InkWell(
                            onTap: widget.onRemoveScreenPhoto,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // HA, HD, VD stacked inputs
                Expanded(
                  child: Column(
                    children: [
                      TextField(
                        controller: _haCtrl,
                        enabled: !widget.isClosed,
                        onChanged: widget.onHaChanged,
                        style: const TextStyle(
                          fontFamily: AppTheme.fontMono,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'HA (Angolo Oriz.)',
                          hintText: "311°26'00\"",
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _hdCtrl,
                        enabled: !widget.isClosed,
                        onChanged: widget.onHdChanged,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        style: const TextStyle(
                          fontFamily: AppTheme.fontMono,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'HD (Dist. Oriz. m)',
                          hintText: '6.370',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _vdCtrl,
                        enabled: !widget.isClosed,
                        onChanged: widget.onVdChanged,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        style: const TextStyle(
                          fontFamily: AppTheme.fontMono,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'VD (Dislivello m)',
                          hintText: '-0.025',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: widget.isClosed ? null : widget.onPickScreenPhoto,
                      icon: Icon(
                        widget.photoSource == PhotoSource.gallery
                            ? Icons.photo_library_outlined
                            : Icons.camera_alt_outlined,
                        size: 18,
                      ),
                      label: const Text(
                        'Foto Schermo',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 44,
                  child: FilledButton.tonalIcon(
                    onPressed: (widget.isClosed || widget.isOcrRunning)
                        ? null
                        : widget.onRerunOcr,
                    icon: widget.isOcrRunning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.document_scanner_outlined, size: 18),
                    label: Text(widget.isOcrRunning ? 'OCR...' : 'Leggi OCR'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fromCtrl,
                    enabled: !widget.isClosed,
                    onChanged: widget.onFromChanged,
                    decoration: InputDecoration(
                      labelText: '2. Misura da punto',
                      hintText: 'Es. STAZIONE 1 o A',
                      suffixIcon: widget.isClosed
                          ? null
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: widget.onCopyLastToPoint,
                                  icon: const Icon(Icons.content_copy_rounded,
                                      size: 18),
                                  tooltip: "Copia ultimo 'A punto'",
                                ),
                                IconButton(
                                  onPressed: () =>
                                      widget.onToggleVoice(VoiceField.fromPoint),
                                  icon: Icon(
                                    widget.listeningField == VoiceField.fromPoint
                                        ? Icons.mic
                                        : Icons.mic_none,
                                    color: widget.listeningField ==
                                            VoiceField.fromPoint
                                        ? AppColors.crosshairRed
                                        : null,
                                  ),
                                ),
                              ],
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
                  flex: 6,
                  child: TextField(
                    controller: _toCtrl,
                    enabled: !widget.isClosed,
                    onChanged: widget.onToChanged,
                    decoration: InputDecoration(
                      labelText: '3. A punto',
                      hintText: 'Es. Spigolo muro',
                      suffixIcon: widget.isClosed
                          ? null
                          : IconButton(
                              onPressed: () =>
                                  widget.onToggleVoice(VoiceField.toPoint),
                              icon: Icon(
                                widget.listeningField == VoiceField.toPoint
                                    ? Icons.mic
                                    : Icons.mic_none,
                                color: widget.listeningField == VoiceField.toPoint
                                    ? AppColors.crosshairRed
                                    : null,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: TextField(
                    controller: _prismCtrl,
                    enabled: !widget.isClosed,
                    onChanged: widget.onPrismHeightChanged,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    style: const TextStyle(fontFamily: AppTheme.fontMono),
                    decoration: const InputDecoration(
                      labelText: 'Alt. Prisma (m)',
                      hintText: '1.30',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              enabled: !widget.isClosed,
              onChanged: widget.onNotesChanged,
              maxLines: 2,
              minLines: 1,
              decoration: InputDecoration(
                labelText: '4. Note rilievo',
                hintText: 'Dettagli o descrizione punto...',
                suffixIcon: widget.isClosed
                    ? null
                    : IconButton(
                        onPressed: () => widget.onToggleVoice(VoiceField.notes),
                        icon: Icon(
                          widget.listeningField == VoiceField.notes
                              ? Icons.mic
                              : Icons.mic_none,
                          color: widget.listeningField == VoiceField.notes
                              ? AppColors.crosshairRed
                              : null,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Colonna sinistra: Planimetria punto (Pin Rosso)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: activePlanParams != null
                            ? AppColors.crosshairRed.withValues(alpha: 0.55)
                            : scheme.outline.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Planimetria punto',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<int>(
                          style: SegmentedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 1, label: Text('PLAN 1')),
                            ButtonSegment(value: 2, label: Text('PLAN 2')),
                          ],
                          selected: {widget.draft.planIndex},
                          onSelectionChanged: widget.isClosed
                              ? null
                              : (sel) {
                                  if (sel.isNotEmpty) {
                                    HapticFeedback.selectionClick();
                                    widget.onDraftPlanIndexChanged(sel.first);
                                  }
                                },
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          onPressed: (widget.isClosed || !hasActivePlan)
                              ? null
                              : widget.onOpenDraftPlanMarker,
                          style: FilledButton.styleFrom(
                            backgroundColor: activePlanParams != null
                                ? AppColors.crosshairRed.withValues(alpha: 0.14)
                                : null,
                            foregroundColor: activePlanParams != null
                                ? AppColors.crosshairRed
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.location_on_outlined, size: 17),
                          label: Text(
                            activePlanParams != null
                                ? 'Pin (${activePlanParams.xPct.toStringAsFixed(0)}%, ${activePlanParams.yPct.toStringAsFixed(0)}%)'
                                : (hasActivePlan
                                    ? 'Segna su Plan ${widget.draft.planIndex}'
                                    : 'Carica Plan ${widget.draft.planIndex}'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (activePlanParams != null && !widget.isClosed) ...[
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: widget.onClearDraftPlanMarker,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: AppColors.crosshairRed,
                            ),
                            child: const Text(
                              'Rimuovi pin',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Colonna destra: 5. Rif. punto AL PUNTO con mirino collimato
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: hasRefA
                            ? AppColors.crosshairRed.withValues(alpha: 0.55)
                            : scheme.outline.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          '5. Rif. AL PUNTO',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: hasRefA
                              ? () => showDialog<void>(
                                    context: context,
                                    builder: (_) => PhotoPreviewDialog(
                                      imagePath: refAImg,
                                      title: '5. Rif. punto AL PUNTO',
                                    ),
                                  )
                              : (!widget.isClosed ? widget.onPickRefAPhoto : null),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  height: 84,
                                  width: double.infinity,
                                  color: scheme.surfaceContainerHighest,
                                  child: hasRefA
                                      ? Image.file(
                                          File(refAImg),
                                          fit: BoxFit.cover,
                                        )
                                      : Icon(
                                          Icons.my_location_rounded,
                                          size: 28,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                ),
                              ),
                              if (hasRefA && !widget.isClosed)
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: InkWell(
                                    onTap: widget.onRemoveRefAPhoto,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.72),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: widget.isClosed
                                    ? null
                                    : widget.onPickRefAPhoto,
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6),
                                ),
                                icon: const Icon(Icons.add_a_photo_outlined,
                                    size: 15),
                                label: Text(
                                  hasRefA ? 'Cambia' : 'Foto',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ),
                            if (hasRefA && !widget.isClosed) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                onPressed: widget.onEditRefACrosshair,
                                icon: const Icon(
                                  Icons.tune,
                                  size: 18,
                                  color: AppColors.crosshairRed,
                                ),
                                tooltip: 'Regola mirino',
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: widget.isClosed
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        widget.onAddPoint();
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.resedaGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add_task_rounded, size: 22),
                label: const Text(
                  'Aggiungi punto a tabella',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
