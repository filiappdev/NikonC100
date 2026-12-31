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
    final pointName = widget.draft.toPoint.trim();
    final reticlePhotoLabel = pointName.isNotEmpty
        ? 'FOTO DEL PUNTO $pointName CON RETICOLO'
        : 'FOTO DEL PUNTO RILEVATO CON RETICOLO';
    final reticleAcquiredLabel =
        pointName.isNotEmpty ? 'FOTO $pointName ACQUISITA' : 'FOTO ACQUISITA';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Image.asset(
                      'assets/images/foto_schermo_nikon.jpg',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Schermo Nikon C-100 (VD / HA / HD)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Colonna sinistra: figurina FOTO SCHERMO + tasto Leggi OCR sotto
                  SizedBox(
                    width: 112,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Tooltip(
                            message: hasScreenImg
                                ? 'Visualizza foto schermo Nikon C-100'
                                : 'Scatta o carica foto schermo Nikon C-100',
                            child: Semantics(
                              button: true,
                              label: hasScreenImg
                                  ? 'Visualizza foto schermo'
                                  : 'Foto schermo',
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: hasScreenImg
                                        ? AppColors.excelGreen
                                        : scheme.primary,
                                    width: 1.5,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10.5),
                                  child: Stack(
                                    fit: StackFit.expand,
                                      children: [
                                        const SizedBox.shrink(),
                                        Positioned.fill(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 3.5,
                                                ),
                                                color: (hasScreenImg
                                                        ? AppColors.excelGreen
                                                        : scheme.primary)
                                                    .withValues(alpha: 0.96),
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    hasScreenImg
                                                        ? 'FOTO ACQUISITA'
                                                        : 'FOTO SCHERMO',
                                                    textAlign: TextAlign.center,
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      letterSpacing: 0.2,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: hasScreenImg
                                                    ? buildMediaImage(
                                                        screenImg,
                                                        fit: BoxFit.cover,
                                                      )
                                                    : Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .all(3),
                                                        child: Opacity(
                                                          opacity:
                                                              widget.isClosed
                                                                  ? 0.55
                                                                  : 1.0,
                                                          child: Image.asset(
                                                            'assets/images/foto_schermo_nikon.jpg',
                                                            fit: BoxFit.contain,
                                                          ),
                                                        ),
                                                      ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      Positioned.fill(
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            onTap: hasScreenImg
                                                ? () => showDialog<void>(
                                                      context: context,
                                                      builder: (_) =>
                                                          PhotoPreviewDialog(
                                                        imagePath: screenImg,
                                                        title:
                                                            'Foto schermo Nikon C-100',
                                                      ),
                                                    )
                                                : (!widget.isClosed
                                                    ? () {
                                                        HapticFeedback
                                                            .lightImpact();
                                                        widget
                                                            .onPickScreenPhoto();
                                                      }
                                                    : null),
                                          ),
                                        ),
                                      ),
                                      if (hasScreenImg && !widget.isClosed) ...[
                                        Positioned(
                                          bottom: 4,
                                          left: 4,
                                          child: InkWell(
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              widget.onPickScreenPhoto();
                                            },
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            child: Container(
                                              padding: const EdgeInsets.all(4.5),
                                              decoration: BoxDecoration(
                                                color: scheme.primary
                                                    .withValues(alpha: 0.92),
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                widget.photoSource ==
                                                        PhotoSource.gallery
                                                    ? Icons
                                                        .photo_library_outlined
                                                    : Icons.camera_alt_outlined,
                                                size: 13.5,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 4,
                                          right: 4,
                                          child: InkWell(
                                            onTap: widget.onRemoveScreenPhoto,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            child: Container(
                                              padding: const EdgeInsets.all(4.5),
                                              decoration: BoxDecoration(
                                                color: Colors.black
                                                    .withValues(alpha: 0.75),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.close,
                                                size: 13.5,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        SizedBox(
                          height: 33,
                          child: FilledButton.icon(
                            onPressed: (widget.isClosed || widget.isOcrRunning)
                                ? null
                                : () {
                                    HapticFeedback.lightImpact();
                                    widget.onRerunOcr();
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.primary,
                              foregroundColor: scheme.onPrimary,
                              disabledBackgroundColor:
                                  scheme.surfaceContainerHighest,
                              disabledForegroundColor: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5),
                              minimumSize: const Size(0, 33),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            icon: widget.isOcrRunning
                                ? SizedBox(
                                    width: 13,
                                    height: 13,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  )
                                : const Icon(
                                    Icons.document_scanner_outlined,
                                    size: 14,
                                  ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.isOcrRunning ? 'OCR...' : 'Leggi OCR',
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // VD, HA, HD stacked inputs (physical Nikon C-100 row order)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                            fontSize: 13,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'VD (Dislivello) [m]',
                            hintText: '0.000',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        TextField(
                          controller: _haCtrl,
                          focusNode: _haFocus,
                          enabled: !widget.isClosed,
                          onChanged: widget.onHaChanged,
                          style: const TextStyle(
                            fontFamily: AppTheme.fontMono,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'HA (Angolo) [G]',
                            hintText: '0.0000 G',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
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
                            fontSize: 13,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'HD (Dist. Oriz.) [m]',
                            hintText: '0.000',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // Quick verification bar (tap-to-correct single field instantly)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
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
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Nikon C-100',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          fontFamily: AppTheme.fontMono,
                          color: scheme.onSurface.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickCheckChip(
                          label: 'VD',
                          value: widget.draft.vd.trim().isNotEmpty
                              ? '${widget.draft.vd.trim().replaceFirst(RegExp(r'\s*m$', caseSensitive: false), '')} m'
                              : '---',
                          onTap: () => _focusAndSelect(_vdFocus, _vdCtrl),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: _QuickCheckChip(
                          label: 'HA',
                          value: widget.draft.ha.trim().isNotEmpty
                              ? widget.draft.ha.trim()
                              : '---',
                          onTap: () => _focusAndSelect(_haFocus, _haCtrl),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: _QuickCheckChip(
                          label: 'HD',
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
            const Divider(height: 12),
            TextField(
              controller: _fromCtrl,
              enabled: !widget.isClosed,
              onChanged: widget.onFromChanged,
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                labelText: 'Misura da punto',
                hintText: 'Es. STAZIONE 1 o A',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                suffixIcon: widget.isClosed
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: widget.onCopyLastToPoint,
                            icon: const Icon(
                              Icons.content_copy_rounded,
                              size: 16,
                            ),
                            tooltip: 'Copia ultimo "Punto rilevato"',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                          ),
                          IconButton(
                            onPressed: () =>
                                widget.onToggleVoice(VoiceField.fromPoint),
                            icon: Icon(
                              widget.listeningField == VoiceField.fromPoint
                                  ? Icons.mic
                                  : Icons.mic_none,
                              size: 18,
                              color:
                                  widget.listeningField == VoiceField.fromPoint
                                      ? scheme.error
                                      : null,
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  flex: 7,
                  child: TextField(
                    controller: _toCtrl,
                    enabled: !widget.isClosed,
                    onChanged: widget.onToChanged,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'PUNTO RILEVATO',
                      hintText: 'Es. Spigolo muro',
                      contentPadding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
                      suffixIconConstraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      suffixIcon: widget.isClosed
                          ? null
                          : IconButton(
                              onPressed: () =>
                                  widget.onToggleVoice(VoiceField.toPoint),
                              icon: Icon(
                                widget.listeningField == VoiceField.toPoint
                                    ? Icons.mic
                                    : Icons.mic_none,
                                size: 18,
                                color: widget.listeningField == VoiceField.toPoint
                                    ? scheme.error
                                    : null,
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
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
                    style: const TextStyle(
                      fontFamily: AppTheme.fontMono,
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Alt. Prisma [m]',
                      hintText: '1.30',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.stationBlue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(9),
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
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.stationBlue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _notesCtrl,
              enabled: !widget.isClosed,
              onChanged: widget.onNotesChanged,
              maxLines: 1,
              minLines: 1,
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                labelText: 'Note rilievo punto',
                hintText: 'Dettagli o descrizione punto...',
                contentPadding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                suffixIcon: widget.isClosed
                    ? null
                    : IconButton(
                        onPressed: () => widget.onToggleVoice(VoiceField.notes),
                        icon: Icon(
                          widget.listeningField == VoiceField.notes
                              ? Icons.mic
                              : Icons.mic_none,
                          size: 18,
                          color: widget.listeningField == VoiceField.notes
                              ? scheme.error
                              : null,
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
              ),
            ),
            const Divider(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Planimetria punto',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (var p = 1; p <= planCount; p++)
                                      _PlanIconSelectorTile(
                                        label: 'Plan $p',
                                        selected: activePlanIndex == p,
                                        enabled: !widget.isClosed,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          widget.onDraftPlanIndexChanged(p);
                                        },
                                      ),
                                  ],
                                ),
                                if (hasActivePlan &&
                                    activePlanParams != null &&
                                    mediaExistsSync(activePlanPath)) ...[
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox(
                                      height: 46,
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
                                              activeSubLabel:
                                                  widget.draftQuotaLabel,
                                              activeColor: PlanMarkerColor.blue,
                                              activeKind: PlanMarkerKind.point,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 6),
                                SizedBox(
                                  height: 34,
                                  child: FilledButton.tonalIcon(
                                    onPressed:
                                        (widget.isClosed || !hasActivePlan)
                                            ? null
                                            : widget.onOpenDraftPlanMarker,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: activePlanParams != null
                                          ? AppColors.stationBlue
                                              .withValues(alpha: 0.16)
                                          : null,
                                      foregroundColor: activePlanParams != null
                                          ? AppColors.stationBlue
                                          : null,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      minimumSize: const Size(0, 34),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.my_location_rounded,
                                      size: 14,
                                    ),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        activePlanParams != null
                                            ? 'Target (${activePlanParams.xPct.toStringAsFixed(0)}%, ${activePlanParams.yPct.toStringAsFixed(0)}%)'
                                            : (hasActivePlan
                                                ? 'Segna su Plan $activePlanIndex'
                                                : 'Carica Plan $activePlanIndex'),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                        maxLines: 1,
                                        softWrap: false,
                                      ),
                                    ),
                                  ),
                                ),
                                if (activePlanParams != null &&
                                    !widget.isClosed) ...[
                                  const SizedBox(height: 2),
                                  TextButton(
                                    onPressed: widget.onClearDraftPlanMarker,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      minimumSize: const Size(0, 24),
                                      padding: EdgeInsets.zero,
                                      foregroundColor: scheme.error,
                                    ),
                                    child: const Text(
                                      'Rimuovi simbolo',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Colonna destra: FOTO DEL PUNTO [nome] CON RETICOLO
                  Expanded(
                    child: Material(
                      color: hasRefA
                          ? scheme.errorContainer.withValues(alpha: 0.3)
                          : scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 112),
                          child: Tooltip(
                            message: hasRefA
                                ? 'Visualizza foto del punto ${pointName.isNotEmpty ? pointName : 'rilevato'} con reticolo'
                                : 'Scatta foto del punto ${pointName.isNotEmpty ? pointName : 'rilevato'} con reticolo',
                            child: Semantics(
                              button: true,
                              label: hasRefA
                                  ? reticleAcquiredLabel
                                  : reticlePhotoLabel,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2B2118),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: hasRefA
                                        ? AppColors.crosshairRed
                                        : scheme.primary,
                                    width: hasRefA ? 2 : 1.5,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8.5),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      const SizedBox.shrink(),
                                      Positioned.fill(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 4.5,
                                              ),
                                              color: (hasRefA
                                                      ? AppColors.crosshairRed
                                                      : const Color(0xFF171412))
                                                  .withValues(alpha: 0.96),
                                              child: Text(
                                                hasRefA
                                                    ? reticleAcquiredLabel
                                                    : reticlePhotoLabel,
                                                textAlign: TextAlign.center,
                                                maxLines: 3,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10.8,
                                                  fontWeight: FontWeight.w900,
                                                  height: 1.15,
                                                  letterSpacing: 0.2,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: hasRefA
                                                  ? buildMediaImage(
                                                      refAImg,
                                                      fit: BoxFit.cover,
                                                    )
                                                  : Padding(
                                                      padding:
                                                          const EdgeInsets.all(
                                                        2,
                                                      ),
                                                      child: Opacity(
                                                        opacity: widget.isClosed
                                                            ? 0.55
                                                            : 1.0,
                                                        child: Image.asset(
                                                          'assets/images/foto_punto_reticolo.jpg',
                                                          fit: BoxFit.contain,
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Positioned.fill(
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            onTap: hasRefA
                                                ? () => showDialog<void>(
                                                      context: context,
                                                      builder: (_) =>
                                                          PhotoPreviewDialog(
                                                        imagePath: refAImg,
                                                        title: pointName
                                                                .isNotEmpty
                                                            ? 'Foto del punto $pointName con reticolo'
                                                            : 'Foto del punto rilevato con reticolo',
                                                      ),
                                                    )
                                                : (!widget.isClosed
                                                    ? () {
                                                        HapticFeedback
                                                            .lightImpact();
                                                        widget
                                                            .onPickRefAPhoto();
                                                      }
                                                    : null),
                                          ),
                                        ),
                                      ),
                                      if (hasRefA && !widget.isClosed) ...[
                                        Positioned(
                                          bottom: 4,
                                          left: 4,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              InkWell(
                                                onTap: () {
                                                  HapticFeedback.lightImpact();
                                                  widget.onPickRefAPhoto();
                                                },
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.all(4.5),
                                                  decoration: BoxDecoration(
                                                    color: scheme.primary
                                                        .withValues(
                                                      alpha: 0.92,
                                                    ),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.add_a_photo_outlined,
                                                    size: 13,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              InkWell(
                                                onTap:
                                                    widget.onEditRefACrosshair,
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.all(4.5),
                                                  decoration: BoxDecoration(
                                                    color: AppColors
                                                        .crosshairRed
                                                        .withValues(
                                                      alpha: 0.92,
                                                    ),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.tune,
                                                    size: 13,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 4,
                                          right: 4,
                                          child: InkWell(
                                            onTap: widget.onRemoveRefAPhoto,
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.all(4.5),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.72,
                                                ),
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
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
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
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_task_rounded, size: 19),
                label: const Text(
                  'Aggiungi punto a tabella',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanIconSelectorTile extends StatelessWidget {
  const _PlanIconSelectorTile({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? AppColors.stationBlue
                    : scheme.outlineVariant,
                width: selected ? 2.5 : 1.0,
              ),
              color: selected
                  ? AppColors.stationBlue.withValues(alpha: 0.12)
                  : scheme.surface,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7.5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 36,
                    width: double.infinity,
                    child: Opacity(
                      opacity: enabled ? 1.0 : 0.55,
                      child: Image.asset(
                        'assets/images/plan_icon.jpg',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    color: selected
                        ? AppColors.stationBlue
                        : scheme.surfaceContainerHigh,
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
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
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.fontMono,
                  fontSize: 12,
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
