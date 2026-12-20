import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../services/crosshair_renderer.dart';
import '../services/survey_geometry.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'photo_preview_dialog.dart';

class TableAndExportPane extends StatelessWidget {
  const TableAndExportPane({
    super.key,
    required this.points,
    required this.stations,
    required this.geometry,
    required this.isExporting,
    required this.isClosed,
    required this.planImgPaths,
    required this.onExport,
    required this.onClearAll,
    required this.onUpdatePoint,
    required this.onDeletePoint,
    required this.onOpenPlanMarkerForPoint,
  });

  final List<SurveyPoint> points;
  final List<SurveyStation> stations;
  final SurveyGeometryResult geometry;
  final bool isExporting;
  final bool isClosed;
  final List<String?> planImgPaths;
  final ValueChanged<ExportFormat> onExport;
  final VoidCallback onClearAll;
  final ValueChanged<SurveyPoint> onUpdatePoint;
  final ValueChanged<SurveyPoint> onDeletePoint;
  final ValueChanged<SurveyPoint> onOpenPlanMarkerForPoint;

  Future<void> _confirmClearAll(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Svuotare tutta la tabella?'),
        content: const Text(
          'Tutti i punti di questo rilievo verranno eliminati.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.crosshairRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Svuota'),
          ),
        ],
      ),
    );
    if (ok == true) onClearAll();
  }

  Future<void> _confirmDeletePoint(
    BuildContext context,
    SurveyPoint pt,
    String code,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Eliminare $code?'),
        content: const Text('La riga verrà rimossa definitivamente.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.crosshairRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (ok == true) onDeletePoint(pt);
  }

  void _openEditBottomSheet(BuildContext context, SurveyPoint pt, String code) {
    final haCtrl = TextEditingController(text: pt.ha);
    final hdCtrl = TextEditingController(text: pt.effectiveHd);
    final vdCtrl = TextEditingController(text: pt.vd);
    final fromCtrl = TextEditingController(text: pt.fromPoint);
    final toCtrl = TextEditingController(text: pt.toPoint);
    final prismCtrl = TextEditingController(text: pt.prismHeight);
    final notesCtrl = TextEditingController(text: pt.notes);

    var editPlanIndex = normalizePlanIndex(
      pt.planIndex,
      planImgPaths.isEmpty ? kDefaultPlanCount : planImgPaths.length,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final planCount =
                planImgPaths.isEmpty ? kDefaultPlanCount : planImgPaths.length;
            final hasSelectedPlanImg = (editPlanIndex - 1 < planImgPaths.length) &&
                planImgPaths[editPlanIndex - 1] != null &&
                planImgPaths[editPlanIndex - 1]!.isNotEmpty;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                4,
                18,
                MediaQuery.viewInsetsOf(ctx).bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Modifica Punto $code',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: vdCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            style: const TextStyle(fontFamily: AppTheme.fontMono),
                            decoration: const InputDecoration(labelText: 'VD (m)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: haCtrl,
                            style: const TextStyle(fontFamily: AppTheme.fontMono),
                            decoration: const InputDecoration(labelText: 'HA (G)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: hdCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            style: const TextStyle(fontFamily: AppTheme.fontMono),
                            decoration: const InputDecoration(labelText: 'HD (m)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: fromCtrl,
                            decoration: const InputDecoration(
                              labelText: '2. Misura da punto',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: toCtrl,
                            decoration: const InputDecoration(
                              labelText: '3. PUNTO RILEVATO',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: prismCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      style: const TextStyle(fontFamily: AppTheme.fontMono),
                      decoration: const InputDecoration(
                        labelText: 'Altezza Prisma (m)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: '4. Note'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Planimetria',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (var p = 1; p <= planCount; p++)
                          ChoiceChip(
                            label: Text(
                              'Plan $p',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: editPlanIndex == p ? Colors.white : null,
                              ),
                            ),
                            selected: editPlanIndex == p,
                            showCheckmark: false,
                            selectedColor: AppColors.stationBlue,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) =>
                                setSheetState(() => editPlanIndex = p),
                          ),
                        if (hasSelectedPlanImg)
                          FilledButton.tonalIcon(
                            onPressed: () {
                              final updated = pt.copyWith(
                                ha: haCtrl.text.trim(),
                                hd: hdCtrl.text.trim(),
                                measure: hdCtrl.text.trim(),
                                vd: vdCtrl.text.trim(),
                                fromPoint: fromCtrl.text.trim(),
                                toPoint: toCtrl.text.trim(),
                                prismHeight: prismCtrl.text.trim(),
                                notes: notesCtrl.text.trim(),
                                planIndex: editPlanIndex,
                              );
                              onUpdatePoint(updated);
                              Navigator.of(ctx).pop();
                              onOpenPlanMarkerForPoint(updated);
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  AppColors.stationBlue.withValues(alpha: 0.14),
                              foregroundColor: AppColors.stationBlue,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.my_location_rounded, size: 16),
                            label: const Text('Posiziona'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: () {
                          final updated = pt.copyWith(
                            ha: haCtrl.text.trim(),
                            hd: hdCtrl.text.trim(),
                            measure: hdCtrl.text.trim(),
                            vd: vdCtrl.text.trim(),
                            fromPoint: fromCtrl.text.trim(),
                            toPoint: toCtrl.text.trim(),
                            prismHeight: prismCtrl.text.trim(),
                            notes: notesCtrl.text.trim(),
                            planIndex: editPlanIndex,
                          );
                          onUpdatePoint(updated);
                          Navigator.of(ctx).pop();
                        },
                        icon: const Icon(Icons.save_outlined),
                        label: const Text(
                          'Salva modifiche',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      haCtrl.dispose();
      hdCtrl.dispose();
      vdCtrl.dispose();
      fromCtrl.dispose();
      toCtrl.dispose();
      prismCtrl.dispose();
      notesCtrl.dispose();
    });
  }

  List<PlanExistingMarker> _markersForPlan(int planIdx) {
    final list = <PlanExistingMarker>[];
    final maxPlans =
        planImgPaths.isEmpty ? kDefaultPlanCount : planImgPaths.length;
    for (var i = 0; i < stations.length; i++) {
      final st = stations[i];
      if (st.planParams != null &&
          normalizePlanIndex(st.planIndex, maxPlans) == planIdx) {
        final z = i < geometry.stations.length ? geometry.stations[i].z : null;
        list.add(
          PlanExistingMarker(
            id: -1000 - i,
            code: 'ST${i + 1}',
            label: st.name.trim().isNotEmpty ? st.name.trim() : 'STAZIONE ${i + 1}',
            subLabel: formatStationGroundQuotaLabel(st, z),
            params: st.planParams!,
            color: PlanMarkerColor.red,
            kind: PlanMarkerKind.station,
          ),
        );
      }
    }
    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      if (normalizePlanIndex(pt.planIndex, maxPlans) == planIdx &&
          pt.planParams != null) {
        final code = 'P${(i + 1).toString().padLeft(2, '0')}';
        final pose = i < geometry.points.length ? geometry.points[i] : null;
        final subLabel = pose != null
            ? formatRelGroundQuotaLabel(pose.relGroundElevation)
            : '';
        list.add(
          PlanExistingMarker(
            id: pt.id,
            code: code,
            label: pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code,
            subLabel: subLabel,
            params: pt.planParams!,
            color: PlanMarkerColor.blue,
            kind: PlanMarkerKind.point,
          ),
        );
      }
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasAnyPlan = planImgPaths.any((p) => p != null && p.isNotEmpty);
    final hasAnyData = points.isNotEmpty || hasAnyPlan;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.ios_share_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Esporta rilievo (${points.length} punti)',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (points.isNotEmpty && !isClosed)
                  TextButton.icon(
                    onPressed: () => _confirmClearAll(context),
                    icon: Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: scheme.error,
                    ),
                    label: Text(
                      'Svuota',
                      style: TextStyle(
                        color: scheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ExportButton(
                    label: 'Excel .xlsx',
                    icon: Icons.table_view_rounded,
                    color: AppColors.excelGreen,
                    enabled: hasAnyData && !isExporting,
                    onTap: () => onExport(ExportFormat.xlsx),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ExportButton(
                    label: 'CAD .dxf',
                    icon: Icons.architecture_rounded,
                    color: AppColors.cadIndigo,
                    enabled: hasAnyData && !isExporting,
                    onTap: () => onExport(ExportFormat.dxf),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _ExportButton(
                    label: 'CSV',
                    icon: Icons.description_outlined,
                    color: Colors.teal.shade700,
                    enabled: hasAnyData && !isExporting,
                    onTap: () => onExport(ExportFormat.csv),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ExportButton(
                    label: 'ZIP + Tutto',
                    icon: Icons.folder_zip_outlined,
                    color: scheme.primary,
                    enabled: hasAnyData && !isExporting,
                    onTap: () => onExport(ExportFormat.zip),
                  ),
                ),
              ],
            ),
            if (isExporting) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (hasAnyPlan) ...[
              const Divider(height: 28),
              Text(
                'Planimetrie annotate',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 2),
              Text(
                'Triangolo ROSSO = Stazioni · Target BLU = Punti',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < planImgPaths.length; i++)
                if (planImgPaths[i] != null &&
                    mediaExistsSync(planImgPaths[i]!)) ...[
                  _AnnotatedPlanPreviewCard(
                    title: 'Planimetria ${i + 1}',
                    imagePath: planImgPaths[i]!,
                    markers: _markersForPlan(i + 1),
                  ),
                  if (i < planImgPaths.length - 1) const SizedBox(height: 10),
                ],
            ],
            const Divider(height: 28),
            Text('Tabella punti rilievo', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            if (points.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        'assets/images/img_empty_survey.jpg',
                        height: 120,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Nessun punto registrato',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Acquisisci schermo Nikon C-100 o inserisci i dati manualmente.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: points.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final pt = points[idx];
                  final code = 'P${(idx + 1).toString().padLeft(2, '0')}';
                  final pose =
                      idx < geometry.points.length ? geometry.points[idx] : null;
                  final relGroundLabel = pose != null
                      ? formatRelGroundQuotaLabel(pose.relGroundElevation)
                      : 'q=0.00';

                  final telemetryParts = <String>[
                    if (pt.vd.trim().isNotEmpty) 'VD ${pt.vd.trim()} m',
                    if (pt.ha.trim().isNotEmpty) 'HA ${pt.ha.trim()}',
                    if (pt.effectiveHd.isNotEmpty) 'HD ${pt.effectiveHd} m',
                    if (pt.prismHeight.trim().isNotEmpty)
                      'HP ${pt.prismHeight.trim()} m',
                  ];

                  return Material(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                code,
                                style: TextStyle(
                                  fontFamily: AppTheme.fontMono,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${pt.fromPoint.isEmpty ? '?' : pt.fromPoint} → ${pt.toPoint.isEmpty ? '-' : pt.toPoint}',
                                  style: theme.textTheme.titleSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.stationBlueSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  relGroundLabel,
                                  style: const TextStyle(
                                    fontFamily: AppTheme.fontMono,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.stationBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (telemetryParts.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              telemetryParts.join('  ·  '),
                              style: TextStyle(
                                fontFamily: AppTheme.fontMono,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          if (pt.notes.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              pt.notes.trim(),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (pt.screenImgPath != null &&
                                  mediaExistsSync(pt.screenImgPath!))
                                _ThumbChip(
                                  path: pt.screenImgPath!,
                                  label: 'Schermo',
                                ),
                              if (pt.refAImgPath != null &&
                                  mediaExistsSync(pt.refAImgPath!)) ...[
                                const SizedBox(width: 8),
                                _ThumbChip(
                                  path: pt.refAImgPath!,
                                  label: 'Rif. A',
                                ),
                              ],
                              const Spacer(),
                              if (!isClosed) ...[
                                IconButton(
                                  onPressed: () => onOpenPlanMarkerForPoint(pt),
                                  icon: Icon(
                                    Icons.my_location_rounded,
                                    size: 19,
                                    color: pt.planParams != null
                                        ? AppColors.stationBlue
                                        : scheme.onSurfaceVariant,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Simbolo Planimetria',
                                ),
                                IconButton(
                                  onPressed: () =>
                                      _openEditBottomSheet(context, pt, code),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 19,
                                    color: scheme.primary,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Modifica punto',
                                ),
                                IconButton(
                                  onPressed: () =>
                                      _confirmDeletePoint(context, pt, code),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 19,
                                    color: scheme.error,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Elimina punto',
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: FilledButton.icon(
        onPressed: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _ThumbChip extends StatelessWidget {
  const _ThumbChip({required this.path, required this.label});
  final String path;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => PhotoPreviewDialog(imagePath: path, title: label),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: buildMediaImage(
                  path,
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnnotatedPlanPreviewCard extends StatefulWidget {
  const _AnnotatedPlanPreviewCard({
    required this.title,
    required this.imagePath,
    required this.markers,
  });

  final String title;
  final String imagePath;
  final List<PlanExistingMarker> markers;

  @override
  State<_AnnotatedPlanPreviewCard> createState() =>
      _AnnotatedPlanPreviewCardState();
}

class _AnnotatedPlanPreviewCardState extends State<_AnnotatedPlanPreviewCard> {
  double _aspectRatio = 4 / 3;

  @override
  void initState() {
    super.initState();
    _resolveRatio();
  }

  @override
  void didUpdateWidget(covariant _AnnotatedPlanPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePath != widget.imagePath) _resolveRatio();
  }

  Future<void> _resolveRatio() async {
    try {
      final bytes = await readMediaBytes(widget.imagePath);
      if (bytes == null || bytes.isEmpty) return;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final h = frame.image.height;
      frame.image.dispose();
      if (mounted && w > 0 && h > 0) {
        setState(() => _aspectRatio = w / h);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${widget.markers.length} pin',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: AppTheme.fontMono,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          AspectRatio(
            aspectRatio: _aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                buildMediaImage(widget.imagePath, fit: BoxFit.cover),
                CustomPaint(
                  painter: PlanMarkersPainter(
                    existingMarkers: widget.markers,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
