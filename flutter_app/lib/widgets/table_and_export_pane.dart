import 'dart:io';
import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class TableAndExportPane extends StatelessWidget {
  const TableAndExportPane({
    super.key,
    required this.points,
    required this.projectStatus,
    this.plan1ImgPath,
    this.plan2ImgPath,
    required this.isExporting,
    required this.onExport,
    required this.onUpdatePoint,
    required this.onEditPointPlanMarker,
    required this.onDeletePoint,
    required this.onClearAll,
    required this.onPreviewPhoto,
  });

  final List<SurveyPoint> points;
  final ProjectStatus projectStatus;
  final String? plan1ImgPath;
  final String? plan2ImgPath;
  final bool isExporting;
  final ValueChanged<ExportFormat> onExport;
  final ValueChanged<SurveyPoint> onUpdatePoint;
  final ValueChanged<SurveyPoint> onEditPointPlanMarker;
  final ValueChanged<SurveyPoint> onDeletePoint;
  final VoidCallback onClearAll;
  final void Function(String path, String title) onPreviewPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isClosed = projectStatus == ProjectStatus.closed;
    final canExport =
        points.isNotEmpty || plan1ImgPath != null || plan2ImgPath != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'ESPORTA DATI & PLANIMETRIE',
                      style: theme.textTheme.labelLarge,
                    ),
                    Text(
                      '${points.length} ${points.length == 1 ? 'punto' : 'punti'}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontFamily: AppTheme.fontMono,
                      ),
                    ),
                  ],
                ),
                if (isExporting) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: canExport && !isExporting
                              ? () => onExport(ExportFormat.xlsx)
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.excelGreen,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.table_chart, size: 16),
                          label: const Text('Excel (.xlsx)',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: canExport && !isExporting
                              ? () => onExport(ExportFormat.csv)
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF44403C),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.description, size: 16),
                          label: const Text('Esporta CSV',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: canExport && !isExporting
                              ? () => onExport(ExportFormat.zip)
                              : null,
                          icon: const Icon(Icons.folder_zip, size: 16),
                          label: const Text('ZIP + Foto/Plan',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed:
                              points.isNotEmpty && !isExporting && !isClosed
                                  ? () => _confirmClearAll(context)
                                  : null,
                          icon: const Icon(Icons.delete_outline,
                              color: AppColors.crosshairRed, size: 16),
                          label: const Text(
                            'Svuota',
                            style: TextStyle(
                              color: AppColors.crosshairRed,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (plan1ImgPath != null || plan2ImgPath != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (plan1ImgPath != null)
                        Expanded(
                          child: _CompositePlanPreviewCard(
                            planNumber: 1,
                            planImgPath: plan1ImgPath!,
                            points: points,
                          ),
                        ),
                      if (plan1ImgPath != null && plan2ImgPath != null)
                        const SizedBox(width: 8),
                      if (plan2ImgPath != null)
                        Expanded(
                          child: _CompositePlanPreviewCard(
                            planNumber: 2,
                            planImgPath: plan2ImgPath!,
                            points: points,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'TABELLA RILIEVO',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 10),
                if (points.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: 18, horizontal: 12),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            height: 150,
                            width: 260,
                            child: Image.asset(
                              'assets/images/img_empty_survey.jpg',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: scheme.surfaceContainerLow,
                                child: const Icon(Icons.table_chart, size: 40),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text('Nessun punto registrato',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          'Acquisisci la misura dal display DISTO, detta i riferimenti e aggiungi il primo punto.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: scheme.outline.withValues(alpha: 0.45),
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            color: scheme.surfaceContainerHighest,
                            padding: const EdgeInsets.symmetric(
                                vertical: 10, horizontal: 8),
                            child: const Row(
                              children: [
                                _HeaderCell('#', 42),
                                _HeaderCell('1. Schermo', 132),
                                _HeaderCell('2. Da punto', 140),
                                _HeaderCell('3. A punto', 140),
                                _HeaderCell('4. Note', 150),
                                _HeaderCell('Plan.', 96),
                                _HeaderCell('5. Rif. DA', 84),
                                _HeaderCell('6. Rif. A', 84),
                                _HeaderCell('Azioni', 96),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          for (var idx = 0; idx < points.length; idx++) ...[
                            _buildRow(context, idx, points[idx], isClosed),
                            if (idx < points.length - 1)
                              Divider(
                                height: 1,
                                color: scheme.outline.withValues(alpha: 0.25),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    int idx,
    SurveyPoint pt,
    bool isClosed,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final hasPlanPin = pt.planParams != null;
    final hasPlanImg = pt.planIndex == 1
        ? plan1ImgPath != null
        : plan2ImgPath != null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        children: [
          SizedBox(
            width: 42,
            child: Text(
              '${idx + 1}',
              style: const TextStyle(
                fontFamily: AppTheme.fontMono,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          SizedBox(
            width: 132,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    pt.measure.trim().isEmpty ? '-' : '${pt.measure} m',
                    style: TextStyle(
                      fontFamily: AppTheme.fontMono,
                      fontWeight: FontWeight.bold,
                      color: scheme.primary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (pt.screenImgPath != null) ...[
                  const SizedBox(width: 6),
                  _ThumbCell(
                    path: pt.screenImgPath!,
                    onTap: () =>
                        onPreviewPhoto(pt.screenImgPath!, 'Schermo #${idx + 1}'),
                  ),
                ],
              ],
            ),
          ),
          _BodyCell(pt.fromPoint.trim().isEmpty ? '-' : pt.fromPoint, 140),
          _BodyCell(pt.toPoint.trim().isEmpty ? '-' : pt.toPoint, 140),
          _BodyCell(pt.notes.trim().isEmpty ? '-' : pt.notes, 150),
          SizedBox(
            width: 96,
            child: InkWell(
              onTap: (!isClosed && hasPlanImg)
                  ? () => onEditPointPlanMarker(pt)
                  : null,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: hasPlanPin
                      ? AppColors.crosshairRed.withValues(alpha: 0.1)
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: hasPlanPin
                        ? AppColors.crosshairRed.withValues(alpha: 0.45)
                        : scheme.outline.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'PLAN ${pt.planIndex}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: hasPlanPin
                            ? AppColors.crosshairRed
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (hasPlanPin) ...[
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.check,
                        size: 12,
                        color: AppColors.crosshairRed,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 84,
            child: pt.refDaImgPath != null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: _ThumbCell(
                      path: pt.refDaImgPath!,
                      onTap: () =>
                          onPreviewPhoto(pt.refDaImgPath!, 'Rif. DA #${idx + 1}'),
                    ),
                  )
                : Text('-', style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
          SizedBox(
            width: 84,
            child: pt.refAImgPath != null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: _ThumbCell(
                      path: pt.refAImgPath!,
                      onTap: () =>
                          onPreviewPhoto(pt.refAImgPath!, 'Rif. A #${idx + 1}'),
                    ),
                  )
                : Text('-', style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
          SizedBox(
            width: 96,
            child: Row(
              children: [
                IconButton(
                  onPressed: isClosed ? null : () => _showEditDialog(context, pt),
                  icon: const Icon(Icons.edit),
                ),
                IconButton(
                  onPressed: isClosed ? null : () => onDeletePoint(pt),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.crosshairRed,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Svuotare tutta la tabella?'),
        content: const Text(
          'Tutti i punti registrati in questo progetto e le relative foto verranno rimossi.',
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
            child: const Text('Sì, svuota'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onClearAll();
    }
  }

  Future<void> _showEditDialog(BuildContext context, SurveyPoint pt) async {
    final measureCtrl = TextEditingController(text: pt.measure);
    final fromCtrl = TextEditingController(text: pt.fromPoint);
    final toCtrl = TextEditingController(text: pt.toPoint);
    final notesCtrl = TextEditingController(text: pt.notes);
    var selectedPlan = pt.planIndex;

    final updated = await showDialog<SurveyPoint>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final hasPlanImg =
              selectedPlan == 1 ? plan1ImgPath != null : plan2ImgPath != null;
          return AlertDialog(
            title: const Text('Modifica punto'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: measureCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Misura (m)'),
                  ),
                  TextField(
                    controller: fromCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Misura da punto'),
                  ),
                  TextField(
                    controller: toCtrl,
                    decoration: const InputDecoration(labelText: 'A punto'),
                  ),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Note'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('PLAN 1'),
                        selected: selectedPlan == 1,
                        onSelected: (_) =>
                            setDialogState(() => selectedPlan = 1),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('PLAN 2'),
                        selected: selectedPlan == 2,
                        onSelected: (_) =>
                            setDialogState(() => selectedPlan = 2),
                      ),
                    ],
                  ),
                  if (hasPlanImg) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        final draftEdit = pt.copyWith(
                          measure: measureCtrl.text,
                          fromPoint: fromCtrl.text,
                          toPoint: toCtrl.text,
                          notes: notesCtrl.text,
                          planIndex: selectedPlan,
                          clearPlanParams: selectedPlan != pt.planIndex,
                        );
                        Navigator.of(ctx).pop();
                        onUpdatePoint(draftEdit);
                        onEditPointPlanMarker(draftEdit);
                      },
                      icon: const Icon(Icons.my_location, size: 16),
                      label: Text('Posiziona su Plan $selectedPlan'),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Annulla'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop(
                    pt.copyWith(
                      measure: measureCtrl.text,
                      fromPoint: fromCtrl.text,
                      toPoint: toCtrl.text,
                      notes: notesCtrl.text,
                      planIndex: selectedPlan,
                      clearPlanParams: selectedPlan != pt.planIndex,
                    ),
                  );
                },
                child: const Text('Salva'),
              ),
            ],
          );
        },
      ),
    );

    measureCtrl.dispose();
    fromCtrl.dispose();
    toCtrl.dispose();
    notesCtrl.dispose();

    if (updated != null) {
      onUpdatePoint(updated);
    }
  }
}

class _CompositePlanPreviewCard extends StatelessWidget {
  const _CompositePlanPreviewCard({
    required this.planNumber,
    required this.planImgPath,
    required this.points,
  });

  final int planNumber;
  final String planImgPath;
  final List<SurveyPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final markers = <PlanExistingMarker>[];
    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      if (pt.planIndex == planNumber && pt.planParams != null) {
        final code = 'P${(i + 1).toString().padLeft(2, '0')}';
        markers.add(
          PlanExistingMarker(
            id: pt.id,
            code: code,
            label: pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code,
            params: pt.planParams!,
          ),
        );
      }
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Plan $planNumber',
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
              Text(
                '${markers.length} ${markers.length == 1 ? 'p.' : 'p.ti'}',
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: AppTheme.fontMono,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 64,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(planImgPath), fit: BoxFit.cover),
                  CustomPaint(
                    painter: PlanMarkersPainter(existingMarkers: markers),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text, this.width);
  final String text;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(text, style: Theme.of(context).textTheme.labelLarge),
      ),
    );
  }
}

class _BodyCell extends StatelessWidget {
  const _BodyCell(this.text, this.width);
  final String text;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _ThumbCell extends StatelessWidget {
  const _ThumbCell({required this.path, required this.onTap});
  final String path;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(path),
          width: 54,
          height: 54,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
