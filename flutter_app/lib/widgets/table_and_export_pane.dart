import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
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
    required this.plan1ImgPath,
    required this.plan2ImgPath,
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
  final String? plan1ImgPath;
  final String? plan2ImgPath;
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

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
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
                        controller: haCtrl,
                        style: const TextStyle(fontFamily: AppTheme.fontMono),
                        decoration: const InputDecoration(labelText: 'HA'),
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
                    const SizedBox(width: 8),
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
                          labelText: '3. A punto',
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
    for (var i = 0; i < stations.length; i++) {
      final st = stations[i];
      if (st.planParams != null && st.planIndex == planIdx) {
        final z = i < geometry.stations.length ? geometry.stations[i].z : 0.0;
        list.add(
          PlanExistingMarker(
            id: -1000 - i,
            code: 'ST${i + 1}',
            label: st.name.trim().isNotEmpty ? st.name.trim() : 'STAZIONE ${i + 1}',
            subLabel: formatQuotaLabel(z),
            params: st.planParams!,
            color: PlanMarkerColor.blue,
          ),
        );
      }
    }
    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      if (pt.planIndex == planIdx && pt.planParams != null) {
        final code = 'P${(i + 1).toString().padLeft(2, '0')}';
        final z = i < geometry.points.length ? geometry.points[i].z : 0.0;
        list.add(
          PlanExistingMarker(
            id: pt.id,
            code: code,
            label: pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code,
            subLabel: formatQuotaLabel(z),
            params: pt.planParams!,
            color: PlanMarkerColor.red,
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
    final hasAnyData =
        points.isNotEmpty || plan1ImgPath != null || plan2ImgPath != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.ios_share_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ESPORTA RILIEVO (${points.length} punti)',
                    style: theme.textTheme.labelLarge,
                  ),
                ),
                if (points.isNotEmpty && !isClosed)
                  TextButton.icon(
                    onPressed: () => _confirmClearAll(context),
                    icon: const Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: AppColors.crosshairRed,
                    ),
                    label: const Text(
                      'Svuota',
                      style: TextStyle(
                        color: AppColors.crosshairRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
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
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            if (plan1ImgPath != null || plan2ImgPath != null) ...[
              const SizedBox(height: 16),
              Text(
                'PLANIMETRIE ANNOTATE (Pin BLU = Stazioni · Pin ROSSO = Punti)',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              if (plan1ImgPath != null && File(plan1ImgPath!).existsSync())
                _AnnotatedPlanPreviewCard(
                  title: 'Planimetria 1',
                  imagePath: plan1ImgPath!,
                  markers: _markersForPlan(1),
                ),
              if (plan2ImgPath != null && File(plan2ImgPath!).existsSync()) ...[
                const SizedBox(height: 10),
                _AnnotatedPlanPreviewCard(
                  title: 'Planimetria 2',
                  imagePath: plan2ImgPath!,
                  markers: _markersForPlan(2),
                ),
              ],
            ],
            const SizedBox(height: 16),
            Text('TABELLA PUNTI RILIEVO', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            if (points.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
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
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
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
                  final zLabel =
                      pose != null ? formatQuotaLabel(pose.z) : 'Q: 0.000 m';

                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: scheme.outline.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                code,
                                style: TextStyle(
                                  fontFamily: AppTheme.fontMono,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${pt.fromPoint.isEmpty ? '?' : pt.fromPoint} → ${pt.toPoint.isEmpty ? '-' : pt.toPoint}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              zLabel,
                              style: const TextStyle(
                                fontFamily: AppTheme.fontMono,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.excelGreen,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            if (pt.ha.trim().isNotEmpty)
                              _MonoChip(label: 'HA', val: pt.ha.trim()),
                            if (pt.effectiveHd.isNotEmpty)
                              _MonoChip(
                                  label: 'HD', val: '${pt.effectiveHd} m'),
                            if (pt.vd.trim().isNotEmpty)
                              _MonoChip(label: 'VD', val: '${pt.vd.trim()} m'),
                            if (pt.prismHeight.trim().isNotEmpty)
                              _MonoChip(
                                label: 'HP',
                                val: '${pt.prismHeight.trim()} m',
                              ),
                          ],
                        ),
                        if (pt.notes.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            pt.notes.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (pt.screenImgPath != null &&
                                File(pt.screenImgPath!).existsSync())
                              _ThumbChip(
                                path: pt.screenImgPath!,
                                label: 'Schermo',
                              ),
                            if (pt.refAImgPath != null &&
                                File(pt.refAImgPath!).existsSync()) ...[
                              const SizedBox(width: 6),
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
                                  Icons.location_on_outlined,
                                  size: 19,
                                  color: pt.planParams != null
                                      ? AppColors.crosshairRed
                                      : scheme.onSurfaceVariant,
                                ),
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Pin Planimetria',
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
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 19,
                                  color: AppColors.crosshairRed,
                                ),
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Elimina punto',
                              ),
                            ],
                          ],
                        ),
                      ],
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
      height: 46,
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
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _MonoChip extends StatelessWidget {
  const _MonoChip({required this.label, required this.val});
  final String label;
  final String val;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.25)),
      ),
      child: Text(
        '$label: $val',
        style: const TextStyle(
          fontFamily: AppTheme.fontMono,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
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
    return InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => PhotoPreviewDialog(imagePath: path, title: label),
      ),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Image.file(
                File(path),
                width: 24,
                height: 24,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 3),
          ],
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
      final bytes = await File(widget.imagePath).readAsBytes();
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
                Image.file(File(widget.imagePath), fit: BoxFit.cover),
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
