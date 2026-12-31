import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../services/survey_geometry.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum _PreviewPlotMode { planXY, profileZ }

class SurveyPreviewPane extends StatefulWidget {
  const SurveyPreviewPane({
    super.key,
    required this.stations,
    required this.points,
    required this.geometry,
  });

  final List<SurveyStation> stations;
  final List<SurveyPoint> points;
  final SurveyGeometryResult geometry;

  @override
  State<SurveyPreviewPane> createState() => _SurveyPreviewPaneState();
}

class _SurveyPreviewPaneState extends State<SurveyPreviewPane> {
  final TransformationController _transformCtrl = TransformationController();
  _PreviewPlotMode _plotMode = _PreviewPlotMode.planXY;
  bool _showRays = true;
  bool _showElevations = true;
  int? _selectedPointIndex;
  int _selectedStationIndex = 0;
  Size _canvasSize = Size.zero;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  ComputedStationPose get _primaryStation {
    if (widget.geometry.stations.isNotEmpty) {
      return widget.geometry.stations.first;
    }
    return ComputedStationPose(
      index: 0,
      label: 'STAZIONE 1',
      height: 0.0,
      x: 0.0,
      y: 0.0,
      z: 0.0,
      hasExplicitPlanPin: false,
    );
  }

  double _stationDisplayZ(ComputedStationPose st) => st.z + st.height;

  _WorldBounds _computePlanBounds() {
    final xs = <double>[for (final s in widget.geometry.stations) s.x];
    final ys = <double>[for (final s in widget.geometry.stations) s.y];
    for (final p in widget.geometry.points) {
      xs.add(p.x);
      ys.add(p.y);
    }
    if (xs.isEmpty) {
      xs.add(0.0);
      ys.add(0.0);
    }
    final minX = xs.reduce(math.min);
    final maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min);
    final maxY = ys.reduce(math.max);
    final cx = (minX + maxX) * 0.5;
    final cy = (minY + maxY) * 0.5;
    final rawSpan = math.max(maxX - minX, maxY - minY);
    final span = math.max(4.0, rawSpan * 1.32);
    return _WorldBounds(
      minX: cx - span * 0.5,
      maxX: cx + span * 0.5,
      minY: cy - span * 0.5,
      maxY: cy + span * 0.5,
    );
  }

  _ProfileBounds _computeProfileBounds() {
    final st1 = _primaryStation;
    final st1Z = _stationDisplayZ(st1);
    final dists = <double>[0.0];
    final zs = <double>[st1.z, st1Z];

    for (final s in widget.geometry.stations) {
      final d = _hypot(s.x - st1.x, s.y - st1.y);
      dists.add(d);
      zs.add(s.z);
      zs.add(s.z + s.height);
    }
    for (final p in widget.geometry.points) {
      final d = _hypot(p.x - st1.x, p.y - st1.y);
      dists.add(d);
      zs.add(p.z);
    }

    final maxD = math.max(3.0, dists.reduce(math.max) * 1.18);
    final minZ = zs.reduce(math.min);
    final maxZ = zs.reduce(math.max);
    final zSpan = math.max(2.0, (maxZ - minZ) * 1.35);
    final zMid = (minZ + maxZ) * 0.5;
    return _ProfileBounds(
      minDist: -maxD * 0.08,
      maxDist: maxD,
      minZ: zMid - zSpan * 0.5,
      maxZ: zMid + zSpan * 0.5,
    );
  }

  void _handleCanvasTap(TapUpDetails details) {
    if (_canvasSize.width <= 0 || _canvasSize.height <= 0) return;
    final scenePt = _transformCtrl.toScene(details.localPosition);

    int? bestPt;
    var bestPtDist = 26.0;
    int? bestSt;
    var bestStDist = 28.0;

    if (_plotMode == _PreviewPlotMode.planXY) {
      final bounds = _computePlanBounds();
      final mapper = _PlanMapper(bounds, _canvasSize);
      for (final p in widget.geometry.points) {
        final pos = mapper.toCanvas(p.x, p.y);
        final d = (pos - scenePt).distance;
        if (d < bestPtDist) {
          bestPtDist = d;
          bestPt = p.index;
        }
      }
      for (final s in widget.geometry.stations) {
        final pos = mapper.toCanvas(s.x, s.y);
        final d = (pos - scenePt).distance;
        if (d < bestStDist) {
          bestStDist = d;
          bestSt = s.index;
        }
      }
    } else {
      final st1 = _primaryStation;
      final bounds = _computeProfileBounds();
      final mapper = _ProfileMapper(bounds, _canvasSize);
      for (final p in widget.geometry.points) {
        final radial = _hypot(p.x - st1.x, p.y - st1.y);
        final pos = mapper.toCanvas(radial, p.z);
        final d = (pos - scenePt).distance;
        if (d < bestPtDist) {
          bestPtDist = d;
          bestPt = p.index;
        }
      }
      for (final s in widget.geometry.stations) {
        final radial = _hypot(s.x - st1.x, s.y - st1.y);
        final pos = mapper.toCanvas(radial, _stationDisplayZ(s));
        final d = (pos - scenePt).distance;
        if (d < bestStDist) {
          bestStDist = d;
          bestSt = s.index;
        }
      }
    }

    if (bestPt != null && bestPtDist <= bestStDist) {
      final pickedPt = bestPt;
      setState(() => _selectedPointIndex = pickedPt);
    } else if (bestSt != null) {
      final pickedSt = bestSt;
      setState(() {
        _selectedPointIndex = null;
        _selectedStationIndex = pickedSt;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final st1 = _primaryStation;
    final st1Z = _stationDisplayZ(st1);
    final pts = widget.geometry.points;
    final sts = widget.geometry.stations;

    final selectedPoint = (_selectedPointIndex != null &&
            _selectedPointIndex! >= 0 &&
            _selectedPointIndex! < pts.length)
        ? pts[_selectedPointIndex!]
        : null;
    final selectedStation = (_selectedStationIndex >= 0 &&
            _selectedStationIndex < sts.length)
        ? sts[_selectedStationIndex]
        : st1;

    final planBounds = _computePlanBounds();
    final profileBounds = _computeProfileBounds();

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
                  children: [
                    Icon(
                      Icons.scatter_plot_rounded,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Anteprima rilievo (${pts.length} punti)',
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            '${st1.label}: X=${st1.x.toStringAsFixed(2)}  Y=${st1.y.toStringAsFixed(2)}  Z=${st1Z.toStringAsFixed(3)} m (H strum.)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: AppTheme.fontMono,
                              fontWeight: FontWeight.w700,
                              color: AppColors.crosshairRed,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<_PreviewPlotMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(
                          value: _PreviewPlotMode.planXY,
                          icon: Icon(Icons.explore_outlined, size: 16),
                          label: Text('Planimetria X-Y'),
                        ),
                        ButtonSegment(
                          value: _PreviewPlotMode.profileZ,
                          icon: Icon(Icons.stacked_line_chart_rounded, size: 16),
                          label: Text('Profilo Z'),
                        ),
                      ],
                      selected: {_plotMode},
                      onSelectionChanged: (s) {
                        setState(() => _plotMode = s.first);
                        _resetZoom();
                      },
                    ),
                    FilterChip(
                      label: const Text('Raggi'),
                      selected: _showRays,
                      visualDensity: VisualDensity.compact,
                      onSelected: (v) => setState(() => _showRays = v),
                    ),
                    FilterChip(
                      label: const Text('Quote Z'),
                      selected: _showElevations,
                      visualDensity: VisualDensity.compact,
                      onSelected: (v) => setState(() => _showElevations = v),
                    ),
                    OutlinedButton.icon(
                      onPressed: _resetZoom,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.fit_screen_rounded, size: 16),
                      label: const Text('Centra'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 360,
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? const Color(0xFF141619)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final boxSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      _canvasSize = boxSize;
                      return Stack(
                        children: [
                          GestureDetector(
                            onTapUp: _handleCanvasTap,
                            child: InteractiveViewer(
                              transformationController: _transformCtrl,
                              minScale: 0.6,
                              maxScale: 7.0,
                              boundaryMargin: const EdgeInsets.all(120),
                              child: SizedBox(
                                width: boxSize.width,
                                height: boxSize.height,
                                child: CustomPaint(
                                  painter: _plotMode == _PreviewPlotMode.planXY
                                      ? _SurveyPlanPainter(
                                          stations: sts,
                                          points: pts,
                                          bounds: planBounds,
                                          showRays: _showRays,
                                          showElevations: _showElevations,
                                          selectedPointIndex:
                                              _selectedPointIndex,
                                          selectedStationIndex:
                                              selectedPoint == null
                                                  ? _selectedStationIndex
                                                  : null,
                                          isDark: theme.brightness ==
                                              Brightness.dark,
                                        )
                                      : _SurveyProfilePainter(
                                          stations: sts,
                                          points: pts,
                                          bounds: profileBounds,
                                          showRays: _showRays,
                                          showElevations: _showElevations,
                                          selectedPointIndex:
                                              _selectedPointIndex,
                                          selectedStationIndex:
                                              selectedPoint == null
                                                  ? _selectedStationIndex
                                                  : null,
                                          isDark: theme.brightness ==
                                              Brightness.dark,
                                        ),
                                ),
                              ),
                            ),
                          ),
                          if (pts.isEmpty)
                            Positioned(
                              bottom: 12,
                              left: 12,
                              right: 12,
                              child: IgnorePointer(
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.surface
                                          .withValues(alpha: 0.90),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: scheme.outlineVariant,
                                      ),
                                    ),
                                    child: Text(
                                      'Stazione 1 ancorata a X=0, Y=0, Z=${st1Z.toStringAsFixed(2)} m · Aggiungi punti per vederli disegnati.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                const _LegendRow(),
                const SizedBox(height: 10),
                // Quick element selector (ST1..STn + P01..Pnn)
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final s in sts)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            avatar: const Icon(
                              Icons.change_history_rounded,
                              size: 14,
                              color: AppColors.crosshairRed,
                            ),
                            label: Text(
                              s.index == 0 ? 'ST1 (Origine)' : 'ST${s.index + 1}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            selected: selectedPoint == null &&
                                _selectedStationIndex == s.index,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() {
                              _selectedPointIndex = null;
                              _selectedStationIndex = s.index;
                            }),
                          ),
                        ),
                      for (final p in pts)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            avatar: const Icon(
                              Icons.my_location_rounded,
                              size: 14,
                              color: AppColors.stationBlue,
                            ),
                            label: Text(
                              p.label == p.code
                                  ? p.code
                                  : '${p.code} ${p.label}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            selected: _selectedPointIndex == p.index,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) =>
                                setState(() => _selectedPointIndex = p.index),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _InspectorBox(
                  selectedPoint: selectedPoint,
                  selectedStation: selectedStation,
                  primaryStation: st1,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        _LegendItem(
          color: AppColors.crosshairRed,
          icon: Icons.change_history_rounded,
          label: 'Stazione (X0, Y0, Z=H strum.)',
        ),
        _LegendItem(
          color: AppColors.stationBlue,
          icon: Icons.my_location_rounded,
          label: 'Punto rilevato',
        ),
        _LegendItem(
          color: AppColors.cadIndigo,
          icon: Icons.trending_flat_rounded,
          label: 'Vettore battuta',
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _InspectorBox extends StatelessWidget {
  const _InspectorBox({
    required this.selectedPoint,
    required this.selectedStation,
    required this.primaryStation,
  });

  final ComputedPointPose? selectedPoint;
  final ComputedStationPose selectedStation;
  final ComputedStationPose primaryStation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final pt = selectedPoint;
    if (pt != null) {
      final raw = pt.point;
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.stationBlue.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.my_location_rounded,
                  size: 16,
                  color: AppColors.stationBlue,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${pt.code} · ${pt.label}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  raw.fromPoint.trim().isNotEmpty
                      ? 'Da ${raw.fromPoint.trim()}'
                      : 'Da ${primaryStation.label}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'X: ${pt.x.toStringAsFixed(3)} m   Y: ${pt.y.toStringAsFixed(3)} m   Z: ${pt.z.toStringAsFixed(3)} m',
              style: const TextStyle(
                fontFamily: AppTheme.fontMono,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                if (raw.effectiveHd.trim().isNotEmpty)
                  Text(
                    'HD: ${raw.effectiveHd} m',
                    style: theme.textTheme.bodySmall,
                  ),
                if (raw.ha.trim().isNotEmpty)
                  Text('HA: ${raw.ha}', style: theme.textTheme.bodySmall),
                if (raw.vd.trim().isNotEmpty)
                  Text('VD: ${raw.vd} m', style: theme.textTheme.bodySmall),
                if (raw.prismHeight.trim().isNotEmpty)
                  Text(
                    'H prisma: ${raw.prismHeight} m',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ],
        ),
      );
    }

    final st = selectedStation;
    final stInstrumentZ = st.z + st.height;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.crosshairRed.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.change_history_rounded,
                size: 16,
                color: AppColors.crosshairRed,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'ST${st.index + 1} · ${st.label}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'H strum. ${st.height.toStringAsFixed(2)} m',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'X: ${st.x.toStringAsFixed(3)} m   Y: ${st.y.toStringAsFixed(3)} m   Z(strum.): ${stInstrumentZ.toStringAsFixed(3)} m',
            style: const TextStyle(
              fontFamily: AppTheme.fontMono,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (st.z.abs() > 0.0005) ...[
            const SizedBox(height: 2),
            Text(
              'Quota terreno base: ${st.z.toStringAsFixed(3)} m',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _WorldBounds {
  const _WorldBounds({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
}

class _ProfileBounds {
  const _ProfileBounds({
    required this.minDist,
    required this.maxDist,
    required this.minZ,
    required this.maxZ,
  });

  final double minDist;
  final double maxDist;
  final double minZ;
  final double maxZ;
}

class _PlanMapper {
  _PlanMapper(this.bounds, this.size) {
    const padLeft = 34.0;
    const padRight = 22.0;
    const padTop = 26.0;
    const padBottom = 34.0;
    final usableW = math.max(1.0, size.width - padLeft - padRight);
    final usableH = math.max(1.0, size.height - padTop - padBottom);
    final spanX = math.max(1e-3, bounds.maxX - bounds.minX);
    final spanY = math.max(1e-3, bounds.maxY - bounds.minY);
    scale = math.min(usableW / spanX, usableH / spanY);
    midX = (bounds.minX + bounds.maxX) * 0.5;
    midY = (bounds.minY + bounds.maxY) * 0.5;
    centerPx = Offset(
      padLeft + usableW * 0.5,
      padTop + usableH * 0.5,
    );
  }

  final _WorldBounds bounds;
  final Size size;
  late final double scale;
  late final double midX;
  late final double midY;
  late final Offset centerPx;

  Offset toCanvas(double x, double y) {
    return Offset(
      centerPx.dx + (x - midX) * scale,
      centerPx.dy - (y - midY) * scale,
    );
  }
}

class _ProfileMapper {
  _ProfileMapper(this.bounds, this.size) {
    padLeft = 44.0;
    padRight = 20.0;
    padTop = 24.0;
    padBottom = 34.0;
    usableW = math.max(1.0, size.width - padLeft - padRight);
    usableH = math.max(1.0, size.height - padTop - padBottom);
    spanD = math.max(1e-3, bounds.maxDist - bounds.minDist);
    spanZ = math.max(1e-3, bounds.maxZ - bounds.minZ);
  }

  final _ProfileBounds bounds;
  final Size size;
  late final double padLeft;
  late final double padRight;
  late final double padTop;
  late final double padBottom;
  late final double usableW;
  late final double usableH;
  late final double spanD;
  late final double spanZ;

  Offset toCanvas(double dist, double z) {
    final nx = (dist - bounds.minDist) / spanD;
    final nz = (z - bounds.minZ) / spanZ;
    return Offset(
      padLeft + nx * usableW,
      size.height - padBottom - nz * usableH,
    );
  }
}

double _hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

double _niceGridStep(double span) {
  final raw = math.max(0.2, span / 5.0);
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final norm = raw / mag;
  if (norm <= 1.2) return mag;
  if (norm <= 2.5) return 2.0 * mag;
  if (norm <= 5.5) return 5.0 * mag;
  return 10.0 * mag;
}

class _SurveyPlanPainter extends CustomPainter {
  const _SurveyPlanPainter({
    required this.stations,
    required this.points,
    required this.bounds,
    required this.showRays,
    required this.showElevations,
    required this.selectedPointIndex,
    required this.selectedStationIndex,
    required this.isDark,
  });

  final List<ComputedStationPose> stations;
  final List<ComputedPointPose> points;
  final _WorldBounds bounds;
  final bool showRays;
  final bool showElevations;
  final int? selectedPointIndex;
  final int? selectedStationIndex;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final mapper = _PlanMapper(bounds, size);
    final gridColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);
    final axisColor = isDark
        ? Colors.white.withValues(alpha: 0.22)
        : Colors.black.withValues(alpha: 0.18);
    final textColor = isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937);
    final mutedText = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    final span = math.max(bounds.maxX - bounds.minX, bounds.maxY - bounds.minY);
    final step = _niceGridStep(span);

    final xVisibleMin = mapper.midX - (mapper.centerPx.dx / mapper.scale);
    final xVisibleMax =
        mapper.midX + ((size.width - mapper.centerPx.dx) / mapper.scale);
    final yVisibleMin =
        mapper.midY - ((size.height - mapper.centerPx.dy) / mapper.scale);
    final yVisibleMax = mapper.midY + (mapper.centerPx.dy / mapper.scale);

    final firstGx = (xVisibleMin / step).floor() * step;
    for (var gx = firstGx; gx <= xVisibleMax; gx += step) {
      final p1 = mapper.toCanvas(gx, yVisibleMin);
      final p2 = mapper.toCanvas(gx, yVisibleMax);
      canvas.drawLine(p1, p2, gridPaint);
    }

    final firstGy = (yVisibleMin / step).floor() * step;
    for (var gy = firstGy; gy <= yVisibleMax; gy += step) {
      final p1 = mapper.toCanvas(xVisibleMin, gy);
      final p2 = mapper.toCanvas(xVisibleMax, gy);
      canvas.drawLine(p1, p2, gridPaint);
    }

    // Origin axes through Station 1 (0, 0)
    final originAxisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1.3;
    final oTop = mapper.toCanvas(0, yVisibleMax);
    final oBtm = mapper.toCanvas(0, yVisibleMin);
    final oLeft = mapper.toCanvas(xVisibleMin, 0);
    final oRight = mapper.toCanvas(xVisibleMax, 0);
    canvas.drawLine(oTop, oBtm, originAxisPaint);
    canvas.drawLine(oLeft, oRight, originAxisPaint);

    // North indicator (top-right)
    final nX = size.width - 24.0;
    const nY = 28.0;
    final nPaint = Paint()
      ..color = mutedText
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(nX, nY + 12), Offset(nX, nY - 8), nPaint);
    canvas.drawLine(Offset(nX, nY - 8), Offset(nX - 4, nY - 2), nPaint);
    canvas.drawLine(Offset(nX, nY - 8), Offset(nX + 4, nY - 2), nPaint);
    _paintText(
      canvas,
      'N (0G)',
      Offset(nX - 18, nY + 14),
      mutedText,
      fontSize: 9.5,
      weight: FontWeight.w700,
    );

    // Scale bar (bottom-left)
    final barPx = step * mapper.scale;
    final barW = barPx.clamp(28.0, 96.0);
    final barMeters = barW / mapper.scale;
    final scalePaint = Paint()
      ..color = mutedText
      ..strokeWidth = 2.0;
    final sy = size.height - 14.0;
    const sx = 14.0;
    canvas.drawLine(Offset(sx, sy), Offset(sx + barW, sy), scalePaint);
    canvas.drawLine(Offset(sx, sy - 4), Offset(sx, sy + 2), scalePaint);
    canvas.drawLine(Offset(sx + barW, sy - 4), Offset(sx + barW, sy + 2), scalePaint);
    _paintText(
      canvas,
      '${barMeters.toStringAsFixed(barMeters >= 10 ? 0 : 1)} m · Griglia ${step.toStringAsFixed(step >= 1 ? 0 : 1)} m',
      Offset(sx, sy - 16),
      mutedText,
      fontSize: 9.5,
      weight: FontWeight.w600,
    );

    // Sight rays
    if (showRays) {
      final rayPaint = Paint()
        ..color = AppColors.cadIndigo.withValues(alpha: isDark ? 0.55 : 0.42)
        ..strokeWidth = 1.4;
      final unmeasuredRayPaint = Paint()
        ..color = mutedText.withValues(alpha: 0.35)
        ..strokeWidth = 1.1;

      for (final pt in points) {
        final fromPos = mapper.toCanvas(pt.originX, pt.originY);
        final toPos = mapper.toCanvas(pt.x, pt.y);
        if (pt.hasMeasuredPolar) {
          canvas.drawLine(fromPos, toPos, rayPaint);
        } else {
          _drawDashedLine(canvas, fromPos, toPos, unmeasuredRayPaint);
        }
      }
    }

    // Stations (Red Triangle)
    for (final st in stations) {
      final pos = mapper.toCanvas(st.x, st.y);
      final isSel = selectedStationIndex == st.index;
      if (isSel) {
        canvas.drawCircle(
          pos,
          15,
          Paint()..color = AppColors.distoOrange.withValues(alpha: 0.24),
        );
      }

      const r = 9.0;
      final tri = Path()
        ..moveTo(pos.dx, pos.dy - r)
        ..lineTo(pos.dx + r * 0.88, pos.dy + r * 0.72)
        ..lineTo(pos.dx - r * 0.88, pos.dy + r * 0.72)
        ..close();

      canvas.drawPath(
        tri,
        Paint()
          ..color = AppColors.crosshairRed
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        tri,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );

      final stZ = st.z + st.height;
      final stCaption = st.index == 0
          ? 'ST1 (0,0) Z=${stZ.toStringAsFixed(2)}m'
          : '${st.label} Z=${stZ.toStringAsFixed(2)}m';
      _paintText(
        canvas,
        stCaption,
        Offset(pos.dx + 11, pos.dy - 14),
        AppColors.crosshairRed,
        fontSize: 10.5,
        weight: FontWeight.w800,
        bgColor: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.72),
      );
    }

    // Surveyed Points (Blue Cross + Circle)
    for (final pt in points) {
      final pos = mapper.toCanvas(pt.x, pt.y);
      final isSel = selectedPointIndex == pt.index;

      if (isSel) {
        canvas.drawCircle(
          pos,
          13,
          Paint()..color = AppColors.distoOrange.withValues(alpha: 0.30),
        );
      }

      final ptColor = isSel
          ? AppColors.distoOrange
          : (pt.hasMeasuredPolar ? AppColors.stationBlue : mutedText);

      canvas.drawCircle(
        pos,
        isSel ? 6.0 : 4.5,
        Paint()
          ..color = ptColor
          ..style = pt.hasMeasuredPolar
              ? PaintingStyle.fill
              : PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
      canvas.drawCircle(
        pos,
        isSel ? 6.0 : 4.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );

      final nameLabel = pt.label == pt.code ? pt.code : '${pt.code} ${pt.label}';
      final fullLabel = showElevations
          ? '$nameLabel (${pt.z.toStringAsFixed(2)}m)'
          : nameLabel;
      _paintText(
        canvas,
        fullLabel,
        Offset(pos.dx + 8, pos.dy - 7),
        isSel ? AppColors.distoOrange : textColor,
        fontSize: isSel ? 11.0 : 10.0,
        weight: isSel ? FontWeight.w800 : FontWeight.w700,
        bgColor: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.65),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SurveyPlanPainter oldDelegate) {
    return oldDelegate.stations != stations ||
        oldDelegate.points != points ||
        oldDelegate.bounds.minX != bounds.minX ||
        oldDelegate.bounds.maxX != bounds.maxX ||
        oldDelegate.bounds.minY != bounds.minY ||
        oldDelegate.bounds.maxY != bounds.maxY ||
        oldDelegate.showRays != showRays ||
        oldDelegate.showElevations != showElevations ||
        oldDelegate.selectedPointIndex != selectedPointIndex ||
        oldDelegate.selectedStationIndex != selectedStationIndex ||
        oldDelegate.isDark != isDark;
  }
}

class _SurveyProfilePainter extends CustomPainter {
  const _SurveyProfilePainter({
    required this.stations,
    required this.points,
    required this.bounds,
    required this.showRays,
    required this.showElevations,
    required this.selectedPointIndex,
    required this.selectedStationIndex,
    required this.isDark,
  });

  final List<ComputedStationPose> stations;
  final List<ComputedPointPose> points;
  final _ProfileBounds bounds;
  final bool showRays;
  final bool showElevations;
  final int? selectedPointIndex;
  final int? selectedStationIndex;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (stations.isEmpty) return;
    final st1 = stations.first;
    final mapper = _ProfileMapper(bounds, size);
    final gridColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);
    final textColor = isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937);
    final mutedText = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    final zStep = _niceGridStep(bounds.maxZ - bounds.minZ);
    final firstZ = (bounds.minZ / zStep).floor() * zStep;
    for (var gz = firstZ; gz <= bounds.maxZ; gz += zStep) {
      final left = mapper.toCanvas(bounds.minDist, gz);
      final right = mapper.toCanvas(bounds.maxDist, gz);
      canvas.drawLine(left, right, gridPaint);
      _paintText(
        canvas,
        '${gz.toStringAsFixed(zStep >= 1 ? 1 : 2)}m',
        Offset(4, left.dy - 6),
        mutedText,
        fontSize: 9.0,
        weight: FontWeight.w600,
      );
    }

    // Z=0 baseline
    if (bounds.minZ <= 0 && bounds.maxZ >= 0) {
      final z0L = mapper.toCanvas(bounds.minDist, 0.0);
      final z0R = mapper.toCanvas(bounds.maxDist, 0.0);
      canvas.drawLine(
        z0L,
        z0R,
        Paint()
          ..color = mutedText.withValues(alpha: 0.35)
          ..strokeWidth = 1.2,
      );
    }

    // Sight rays from instrument optical axis (radial, originZ + hi)
    final originPos = mapper.toCanvas(0.0, st1.z + st1.height);
    if (showRays) {
      final rayPaint = Paint()
        ..color = AppColors.cadIndigo.withValues(alpha: isDark ? 0.55 : 0.42)
        ..strokeWidth = 1.3;
      for (final pt in points) {
        final radial = _hypot(pt.x - st1.x, pt.y - st1.y);
        final ptPos = mapper.toCanvas(radial, pt.z);
        canvas.drawLine(originPos, ptPos, rayPaint);
      }
    }

    // Draw Stations (vertical tripod pole + optical center triangle at Z = z + height)
    for (final st in stations) {
      final radial = _hypot(st.x - st1.x, st.y - st1.y);
      final groundPos = mapper.toCanvas(radial, st.z);
      final instPos = mapper.toCanvas(radial, st.z + st.height);
      final isSel = selectedStationIndex == st.index;

      canvas.drawLine(
        groundPos,
        instPos,
        Paint()
          ..color = AppColors.crosshairRed
          ..strokeWidth = 2.2,
      );
      if (isSel) {
        canvas.drawCircle(
          instPos,
          14,
          Paint()..color = AppColors.distoOrange.withValues(alpha: 0.25),
        );
      }
      const r = 8.0;
      final tri = Path()
        ..moveTo(instPos.dx, instPos.dy - r)
        ..lineTo(instPos.dx + r * 0.88, instPos.dy + r * 0.72)
        ..lineTo(instPos.dx - r * 0.88, instPos.dy + r * 0.72)
        ..close();
      canvas.drawPath(tri, Paint()..color = AppColors.crosshairRed);
      canvas.drawPath(
        tri,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

      _paintText(
        canvas,
        'ST${st.index + 1} Z=${(st.z + st.height).toStringAsFixed(2)}m',
        Offset(instPos.dx + 10, instPos.dy - 12),
        AppColors.crosshairRed,
        fontSize: 10.0,
        weight: FontWeight.w800,
        bgColor: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.70),
      );
    }

    // Draw Surveyed Points
    for (final pt in points) {
      final radial = _hypot(pt.x - st1.x, pt.y - st1.y);
      final pos = mapper.toCanvas(radial, pt.z);
      final isSel = selectedPointIndex == pt.index;

      if (isSel) {
        canvas.drawCircle(
          pos,
          13,
          Paint()..color = AppColors.distoOrange.withValues(alpha: 0.30),
        );
      }
      final ptColor = isSel ? AppColors.distoOrange : AppColors.stationBlue;
      canvas.drawCircle(pos, isSel ? 6.0 : 4.5, Paint()..color = ptColor);
      canvas.drawCircle(
        pos,
        isSel ? 6.0 : 4.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      final label = showElevations
          ? '${pt.code} (${pt.z.toStringAsFixed(2)}m)'
          : pt.code;
      _paintText(
        canvas,
        label,
        Offset(pos.dx + 7, pos.dy - 7),
        isSel ? AppColors.distoOrange : textColor,
        fontSize: 10.0,
        weight: FontWeight.w700,
        bgColor: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.65),
      );
    }

    _paintText(
      canvas,
      'Distanza radiale da ST1 (m)',
      Offset(size.width * 0.5 - 75, size.height - 16),
      mutedText,
      fontSize: 9.5,
      weight: FontWeight.w600,
    );
  }

  @override
  bool shouldRepaint(covariant _SurveyProfilePainter oldDelegate) {
    return oldDelegate.stations != stations ||
        oldDelegate.points != points ||
        oldDelegate.bounds.minDist != bounds.minDist ||
        oldDelegate.bounds.maxDist != bounds.maxDist ||
        oldDelegate.bounds.minZ != bounds.minZ ||
        oldDelegate.bounds.maxZ != bounds.maxZ ||
        oldDelegate.showRays != showRays ||
        oldDelegate.showElevations != showElevations ||
        oldDelegate.selectedPointIndex != selectedPointIndex ||
        oldDelegate.selectedStationIndex != selectedStationIndex ||
        oldDelegate.isDark != isDark;
  }
}

void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
  final total = (p2 - p1).distance;
  if (total <= 1) return;
  final dir = (p2 - p1) / total;
  const dash = 5.0;
  const gap = 4.0;
  var d = 0.0;
  while (d < total) {
    final end = math.min(total, d + dash);
    canvas.drawLine(p1 + dir * d, p1 + dir * end, paint);
    d += dash + gap;
  }
}

void _paintText(
  Canvas canvas,
  String text,
  Offset offset,
  Color color, {
  double fontSize = 10.5,
  FontWeight weight = FontWeight.w700,
  Color? bgColor,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: weight,
        fontFamily: AppTheme.fontSans,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  if (bgColor != null) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          offset.dx - 3,
          offset.dy - 1,
          tp.width + 6,
          tp.height + 2,
        ),
        const Radius.circular(4),
      ),
      Paint()..color = bgColor,
    );
  }
  tp.paint(canvas, offset);
}
