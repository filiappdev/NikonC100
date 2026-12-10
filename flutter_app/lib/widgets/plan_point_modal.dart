import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class PlanPointModal extends StatefulWidget {
  const PlanPointModal({
    super.key,
    required this.target,
    required this.onConfirm,
    this.onRemoveMarker,
    required this.onCancel,
  });

  final PlanEditTarget target;
  final ValueChanged<CrosshairParams> onConfirm;
  final VoidCallback? onRemoveMarker;
  final VoidCallback onCancel;

  @override
  State<PlanPointModal> createState() => _PlanPointModalState();
}

class _PlanPointModalState extends State<PlanPointModal> {
  late CrosshairParams _params;
  double _aspectRatio = 4 / 3;

  @override
  void initState() {
    super.initState();
    _params = widget.target.initialParams ?? kDefaultPlanCrosshairParams;
    CrosshairReticleCache.ensureLoaded();
    _resolveAspectRatio();
  }

  Future<void> _resolveAspectRatio() async {
    try {
      final bytes = await File(widget.target.planImgPath).readAsBytes();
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
        xPct: ((localPos.dx / boxSize.width) * 100.0).clamp(3.0, 97.0),
        yPct: ((localPos.dy / boxSize.height) * 100.0).clamp(3.0, 97.0),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final labelPreview = widget.target.labelText.trim().isNotEmpty
        ? widget.target.labelText.trim()
        : 'Punto';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onCancel();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: widget.onCancel,
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Posiziona su Planimetria ${widget.target.planIndex}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Etichetta casella 3: "$labelPreview"',
                            style: const TextStyle(
                              color: Color(0xFFD6D3D1),
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (widget.onRemoveMarker != null &&
                        widget.target.initialParams != null)
                      TextButton.icon(
                        onPressed: widget.onRemoveMarker,
                        icon: const Icon(Icons.delete_outline,
                            color: Color(0xFFFCA5A5), size: 18),
                        label: const Text(
                          'Rimuovi',
                          style: TextStyle(
                            color: Color(0xFFFCA5A5),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                child: Text(
                  'Tocca o trascina sulla planimetria per posizionare il reticolo e la relativa etichetta',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFD6D3D1), fontSize: 12),
                ),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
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
                                  color: AppColors.crosshairRed,
                                  width: 2,
                                ),
                                color: const Color(0xFF1C1917),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(widget.target.planImgPath),
                                      fit: BoxFit.contain,
                                    ),
                                    CustomPaint(
                                      painter: PlanMarkersPainter(
                                        existingMarkers:
                                            widget.target.existingMarkers,
                                        activeParams: _params,
                                        activeLabel: labelPreview,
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _PlanSliderRow(
                            label: 'Posizione X',
                            valueText: '${_params.xPct.toStringAsFixed(1)}%',
                            value: _params.xPct,
                            min: 3,
                            max: 97,
                            onChanged: (v) => setState(
                              () => _params = _params.copyWith(xPct: v),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PlanSliderRow(
                            label: 'Posizione Y',
                            valueText: '${_params.yPct.toStringAsFixed(1)}%',
                            value: _params.yPct,
                            min: 3,
                            max: 97,
                            onChanged: (v) => setState(
                              () => _params = _params.copyWith(yPct: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _PlanSliderRow(
                      label: 'Dimensione reticolo',
                      valueText: '${_params.scale.toStringAsFixed(2)}x',
                      value: _params.scale,
                      min: 0.3,
                      max: 2.0,
                      onChanged: (v) => setState(
                        () => _params = _params.copyWith(scale: v),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            onPressed: () => setState(
                              () => _params = kDefaultPlanCrosshairParams,
                            ),
                            icon: const Icon(Icons.center_focus_strong,
                                color: Colors.white),
                            label: const Text(
                              'Centra',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: () => widget.onConfirm(_params),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.resedaGreen,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.check),
                              label: Text(
                                'Conferma su Planimetria ${widget.target.planIndex}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                                overflow: TextOverflow.ellipsis,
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

class _PlanSliderRow extends StatelessWidget {
  const _PlanSliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFD6D3D1),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              valueText,
              style: const TextStyle(
                color: AppColors.distoOrangeDark,
                fontSize: 11,
                fontFamily: AppTheme.fontMono,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          activeColor: AppColors.distoOrange,
          thumbColor: AppColors.crosshairRed,
          inactiveColor: const Color(0xFF44403C),
          onChanged: onChanged,
        ),
      ],
    );
  }
}
