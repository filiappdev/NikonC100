import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../services/crosshair_renderer.dart';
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
    required this.planImgPaths,
    required this.draftQuotaLabel,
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
  final List<String?> planImgPaths;
  final String draftQuotaLabel;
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
  late final FocusNode _vdFocus;
  late final FocusNode _haFocus;
  late final FocusNode _hdFocus;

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
    _vdFocus = FocusNode();
    _haFocus = FocusNode();
    _hdFocus = FocusNode();
  }

  void _focusAndSelect(FocusNode node, TextEditingController ctrl) {
    if (widget.isClosed) return;
    HapticFeedback.selectionClick();
    node.requestFocus();
    ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: ctrl.text.length,
    );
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
    _vdFocus.dispose();
    _haFocus.dispose();
    _hdFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final screenImg = widget.draft.screenImgPath;
    final hasScreenImg = screenImg != null && mediaExistsSync(screenImg);
    final refAImg = widget.draft.refAImgPath;
    final hasRefA = refAImg != null && mediaExistsSync(refAImg);
    final planCount = widget.planImgPaths.isEmpty ? kDefaultPlanCount : widget.planImgPaths.length;
    final activePlanIndex = normalizePlanIndex(widget.draft.planIndex, planCount);
    final activePlanPath = (activePlanIndex - 1 < widget.planImgPaths.length)
        ? widget.planImgPaths[activePlanIndex - 1]
        : null;
    final hasActivePlan = activePlanPath != null && activePlanPath.isNotEmpty;
    final activePlanParams = widget.draft.planParams;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.center_focus_weak_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '1. Schermo Nikon C-100 (VD / HA / HD)',
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
                      Material(
                        color: hasScreenImg
                            ? scheme.primaryContainer.withValues(alpha: 0.3)
                            : scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: SizedBox(
                          width: 112,
                          height: 158,
                          child: hasScreenImg
                              ? buildMediaImage(screenImg, fit: BoxFit.cover)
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
                                        fontSize: 11.5,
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
                          top: 6,
                          right: 6,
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
                // VD, HA, HD stacked inputs (physical Nikon C-100 row order)
                Expanded(
                  child: Column(
                    children: [
                      TextField(
                        controller: _vdCtrl,
                        focusNode: _vdFocus,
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
                          labelText: '1ª VD (Dislivello m)',
                          hintText: '0.000',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _haCtrl,
                        focusNode: _haFocus,
                        enabled: !widget.isClosed,
                        onChanged: widget.onHaChanged,
                        style: const TextStyle(
                          fontFamily: AppTheme.fontMono,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          labelText: '2ª HA (Angolo · G)',
                          hintText: '0.0000 G',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _hdCtrl,
                        focusNode: _hdFocus,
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
                          labelText: '3ª HD (Dist. Oriz. m)',
                          hintText: '0.000',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Quick verification bar (tap-to-correct single field instantly)
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outline.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Verifica rapida (tocca per correggere):',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Nikon C-100',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: AppTheme.fontMono,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickCheckChip(
                          label: '1ª VD',
                          value: widget.draft.vd.trim().isNotEmpty
                              ? '${widget.draft.vd.trim().replaceFirst(RegExp(r'\s*m$', caseSensitive: false), '')} m'
                              : '---',
                          onTap: () => _focusAndSelect(_vdFocus, _vdCtrl),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _QuickCheckChip(
                          label: '2ª HA',
                          value: widget.draft.ha.trim().isNotEmpty
                              ? widget.draft.ha.trim()
                              : '---',
                          onTap: () => _focusAndSelect(_haFocus, _haCtrl),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _QuickCheckChip(
                          label: '3ª HD',
                          value: widget.draft.hd.trim().isNotEmpty
                              ? '${widget.draft.hd.trim().replaceFirst(RegExp(r'\s*m$', caseSensitive: false), '')} m'
                              : '---',
                          onTap: () => _focusAndSelect(_hdFocus, _hdCtrl),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton.icon(
                      onPressed: widget.isClosed ? null : widget.onPickScreenPhoto,
                      icon: Icon(
                        widget.photoSource == PhotoSource.gallery
                            ? Icons.photo_library_outlined
                            : Icons.camera_alt_outlined,
                        size: 18,
                      ),
                      label: const Text('Foto Schermo'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 46,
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
            const Divider(height: 24),
            TextField(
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
                            icon: const Icon(
                              Icons.content_copy_rounded,
                              size: 18,
                            ),
                            tooltip: 'Copia ultimo "Punto rilevato"',
                          ),
                          IconButton(
                            onPressed: () =>
                                widget.onToggleVoice(VoiceField.fromPoint),
                            icon: Icon(
                              widget.listeningField == VoiceField.fromPoint
                                  ? Icons.mic
                                  : Icons.mic_none,
                              color:
                                  widget.listeningField == VoiceField.fromPoint
                                      ? scheme.error
                                      : null,
                            ),
                          ),
                        ],
                      ),
              ),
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
                      labelText: '3. PUNTO RILEVATO',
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
                                    ? scheme.error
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
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.stationBlue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.stationBlue.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'QUOTA TERRA REL. ST1',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.stationBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    widget.draftQuotaLabel,
                    style: const TextStyle(
                      fontFamily: AppTheme.fontMono,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.stationBlue,
                    ),
                  ),
                ],
              ),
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
                              ? scheme.error
                              : null,
                        ),
                      ),
              ),
            ),
            const Divider(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Colonna sinistra: Planimetria punto (Target Blu)
                Expanded(
                  child: Material(
                    color: activePlanParams != null
                        ? AppColors.stationBlue.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.18
                                : 0.10,
                          )
                        : scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Planimetria punto',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (var p = 1; p <= planCount; p++)
                                ChoiceChip(
                                  label: Text(
                                    'P$p',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: activePlanIndex == p
                                          ? Colors.white
                                          : null,
                                    ),
                                  ),
                                  selected: activePlanIndex == p,
                                  showCheckmark: false,
                                  selectedColor: AppColors.stationBlue,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onSelected: widget.isClosed
                                      ? null
                                      : (_) {
                                          HapticFeedback.selectionClick();
                                          widget.onDraftPlanIndexChanged(p);
                                        },
                                ),
                            ],
                          ),
                          if (hasActivePlan &&
                              activePlanParams != null &&
                              mediaExistsSync(activePlanPath)) ...[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                height: 76,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildMediaImage(
                                      activePlanPath,
                                      fit: BoxFit.cover,
                                    ),
                                    CustomPaint(
                                      painter: PlanMarkersPainter(
                                        activeParams: activePlanParams,
                                        activeLabel: widget.draft.toPoint
                                                .trim()
                                                .isNotEmpty
                                            ? widget.draft.toPoint.trim()
                                            : 'Punto',
                                        activeSubLabel: widget.draftQuotaLabel,
                                        activeColor: PlanMarkerColor.blue,
                                        activeKind: PlanMarkerKind.point,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            onPressed: (widget.isClosed || !hasActivePlan)
                                ? null
                                : widget.onOpenDraftPlanMarker,
                            style: FilledButton.styleFrom(
                              backgroundColor: activePlanParams != null
                                  ? AppColors.stationBlue.withValues(alpha: 0.16)
                                  : null,
                              foregroundColor: activePlanParams != null
                                  ? AppColors.stationBlue
                                  : null,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            icon: const Icon(Icons.my_location_rounded, size: 17),
                            label: Text(
                              activePlanParams != null
                                  ? 'Target (${activePlanParams.xPct.toStringAsFixed(0)}%, ${activePlanParams.yPct.toStringAsFixed(0)}%)'
                                  : (hasActivePlan
                                      ? 'Segna su Plan $activePlanIndex'
                                      : 'Carica Plan $activePlanIndex'),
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
                                foregroundColor: scheme.error,
                              ),
                              child: const Text(
                                'Rimuovi simbolo',
                                style: TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Colonna destra: 5. Rif. PUNTO RILEVATO con mirino collimato
                Expanded(
                  child: Material(
                    color: hasRefA
                        ? scheme.errorContainer.withValues(alpha: 0.3)
                        : scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '5. Rif. PUNTO RILEVATO',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: hasRefA
                                ? () => showDialog<void>(
                                      context: context,
                                      builder: (_) => PhotoPreviewDialog(
                                        imagePath: refAImg,
                                        title: '5. Rif. PUNTO RILEVATO',
                                      ),
                                    )
                                : (!widget.isClosed
                                    ? widget.onPickRefAPhoto
                                    : null),
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    height: 84,
                                    width: double.infinity,
                                    color: scheme.surfaceContainerHigh,
                                    child: hasRefA
                                        ? buildMediaImage(
                                            refAImg,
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
                                          color: Colors.black
                                              .withValues(alpha: 0.72),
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
                          const SizedBox(height: 8),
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
                                      horizontal: 6,
                                    ),
                                  ),
                                  icon: Icon(
                                    hasRefA
                                        ? Icons.add_a_photo_outlined
                                        : Icons.center_focus_weak_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    hasRefA ? 'Cambia' : 'Scatta',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                              if (hasRefA && !widget.isClosed) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  onPressed: widget.onEditRefACrosshair,
                                  icon: Icon(
                                    Icons.tune,
                                    size: 18,
                                    color: scheme.error,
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
                  backgroundColor: scheme.secondary,
                  foregroundColor: scheme.onSecondary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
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

class _QuickCheckChip extends StatelessWidget {
  const _QuickCheckChip({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.fontMono,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
