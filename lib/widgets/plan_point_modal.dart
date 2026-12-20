import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class PlanPointModal extends StatefulWidget {
  const PlanPointModal({
    super.key,
    required this.target,
    required this.onConfirm,
    required this.onSwitchPlan,
    required this.onRemove,
    required this.onCancel,
  });

  final PlanEditTarget target;
  final ValueChanged<CrosshairParams> onConfirm;
  final ValueChanged<int> onSwitchPlan;
  final VoidCallback onRemove;
  final VoidCallback onCancel;

  @override
  State<PlanPointModal> createState() => _PlanPointModalState();
}

class _PlanPointModalState extends State<PlanPointModal> {
  late CrosshairParams _params;
  double _aspectRatio = 4 / 3;

  bool get _isStation => widget.target.resolvedKind == PlanMarkerKind.station;
  Color get _accentColor =>
      _isStation ? AppColors.crosshairRed : AppColors.stationBlue;

  List<int> get _uploadedPlanIndices {
    final res = <int>[];
    final plans = widget.target.availablePlans;
    for (var i = 0; i < plans.length; i++) {
      final p = plans[i];
      if (p != null && p.isNotEmpty) {
        res.add(i + 1);
      }
    }
    if (res.isEmpty) {
      res.add(widget.target.planIndex);
    }
    return res;
  }

  bool get _canSwitchPlans => _uploadedPlanIndices.length > 1;

  @override
  void initState() {
    super.initState();
    _params = widget.target.initialParams ?? kDefaultPlanCrosshairParams;
    _resolveAspectRatio();
  }

  @override
  void didUpdateWidget(covariant PlanPointModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.planImgPath != widget.target.planImgPath) {
      _resolveAspectRatio();
    }
  }

  Future<void> _resolveAspectRatio() async {
    try {
      final bytes = await readMediaBytes(widget.target.planImgPath);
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

  void _updateFromPointer(Offset localPos, Size boxSize) {
    if (boxSize.width <= 0 || boxSize.height <= 0) return;
    setState(() {
      _params = _params.copyWith(
        xPct: ((localPos.dx / boxSize.width) * 100.0).clamp(2.0, 98.0),
        yPct: ((localPos.dy / boxSize.height) * 100.0).clamp(2.0, 98.0),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.target.labelText.trim().isNotEmpty
        ? widget.target.labelText.trim()
        : (_isStation ? 'STAZIONE' : 'Punto');
    final uploadedPlans = _uploadedPlanIndices;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onCancel();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: const Color(0xFF141210),
          foregroundColor: Colors.white,
          leading: IconButton(
            onPressed: widget.onCancel,
            icon: const Icon(Icons.close),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isStation
                    ? 'Stazione su Planimetria ${widget.target.planIndex}'
                    : 'Punto su Planimetria ${widget.target.planIndex}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                widget.target.subLabel.isNotEmpty
                    ? '$label (${widget.target.subLabel})'
                    : label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: _isStation
                      ? const Color(0xFFFCA5A5)
                      : const Color(0xFF93C5FD),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (_canSwitchPlans)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemCount: uploadedPlans.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final planIdx = uploadedPlans[idx];
                      final selected = widget.target.planIndex == planIdx;
                      return ChoiceChip(
                        label: Text(
                          'Plan $planIdx',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : Colors.white70,
                          ),
                        ),
                        selected: selected,
                        showCheckmark: false,
                        backgroundColor: const Color(0xFF292420),
                        selectedColor: _accentColor,
                        side: BorderSide(
                          color: selected
                              ? _accentColor
                              : const Color(0xFF44403C),
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          widget.onSwitchPlan(planIdx);
                        },
                      );
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text(
                  _isStation
                      ? 'Triangolo ROSSO stazione: tocca o trascina sulla planimetria'
                      : 'Target BLU punto: tocca o trascina sulla planimetria',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFD6D3D1), fontSize: 12),
                ),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: AspectRatio(
                      aspectRatio: _aspectRatio,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          );
                          return GestureDetector(
                            onTapDown: (d) =>
                                _updateFromPointer(d.localPosition, size),
                            onPanUpdate: (d) =>
                                _updateFromPointer(d.localPosition, size),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _accentColor,
                                  width: 2,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildMediaImage(
                                      widget.target.planImgPath,
                                      fit: BoxFit.cover,
                                    ),
                                    CustomPaint(
                                      painter: PlanMarkersPainter(
                                        existingMarkers:
                                            widget.target.existingMarkers,
                                        activeParams: _params,
                                        activeLabel: label,
                                        activeSubLabel: widget.target.subLabel,
                                        activeColor: widget.target.markerColor,
                                        activeKind: widget.target.resolvedKind,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                decoration: const BoxDecoration(
                  color: Color(0xFF1C1917),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'X: ${_params.xPct.toStringAsFixed(1)}% · Y: ${_params.yPct.toStringAsFixed(1)}%',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontFamily: AppTheme.fontMono,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          'Dim: ${_params.scale.toStringAsFixed(2)}x',
                          style: const TextStyle(
                            color: AppColors.distoOrangeDark,
                            fontFamily: AppTheme.fontMono,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _params.scale.clamp(0.45, 1.8),
                      min: 0.45,
                      max: 1.8,
                      activeColor: _accentColor,
                      inactiveColor: const Color(0xFF44403C),
                      onChanged: (v) =>
                          setState(() => _params = _params.copyWith(scale: v)),
                    ),
                    Row(
                      children: [
                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _params = kDefaultPlanCrosshairParams);
                            },
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF57534E)),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: const Text('Centra'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (widget.target.initialParams != null) ...[
                          SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: widget.onRemove,
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppColors.crosshairRed,
                                ),
                                foregroundColor: const Color(0xFFFCA5A5),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('Rimuovi'),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                widget.onConfirm(_params);
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: _accentColor,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.check_rounded),
                              label: Text(
                                _isStation
                                    ? 'Conferma Stazione'
                                    : 'Conferma Punto',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
