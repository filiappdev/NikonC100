import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class CrosshairEditorScreen extends StatefulWidget {
  const CrosshairEditorScreen({
    super.key,
    required this.target,
    required this.onConfirm,
    required this.onCancel,
  });

  final CrosshairEditTarget target;
  final ValueChanged<CrosshairParams> onConfirm;
  final VoidCallback onCancel;

  @override
  State<CrosshairEditorScreen> createState() => _CrosshairEditorScreenState();
}

class _CrosshairEditorScreenState extends State<CrosshairEditorScreen> {
  late CrosshairParams _params;
  double _aspectRatio = 4 / 3;

  @override
  void initState() {
    super.initState();
    _params = widget.target.initialParams;
    CrosshairReticleCache.ensureLoaded();
    _resolveAspectRatio();
  }

  Future<void> _resolveAspectRatio() async {
    try {
      final bytes = await readMediaBytes(widget.target.rawPath);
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
        xPct: ((localPos.dx / boxSize.width) * 100.0).clamp(5.0, 95.0),
        yPct: ((localPos.dy / boxSize.height) * 100.0).clamp(5.0, 95.0),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final angleSign = _params.angleDeg >= 0 ? '+' : '';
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
                      child: Text(
                        widget.target.isDa
                            ? 'Calibra Mirino - Punto DAL PUNTO'
                            : (widget.target.pointName.trim().isNotEmpty
                                ? 'Calibra Mirino - Punto ${widget.target.pointName.trim()}'
                                : 'Calibra Mirino - PUNTO RILEVATO'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  'Trascina sulla foto o usa i cursori per collimare il reticolo',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFD6D3D1), fontSize: 13),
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
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildMediaImage(
                                      widget.target.rawPath,
                                      fit: BoxFit.cover,
                                    ),
                                    CustomPaint(
                                      painter: CrosshairPainter(_params),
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
                    _SliderRow(
                      label: 'Posizione X',
                      valueText: '${_params.xPct.toStringAsFixed(1)}%',
                      value: _params.xPct,
                      min: 5,
                      max: 95,
                      onChanged: (v) =>
                          setState(() => _params = _params.copyWith(xPct: v)),
                    ),
                    _SliderRow(
                      label: 'Posizione Y',
                      valueText: '${_params.yPct.toStringAsFixed(1)}%',
                      value: _params.yPct,
                      min: 5,
                      max: 95,
                      onChanged: (v) =>
                          setState(() => _params = _params.copyWith(yPct: v)),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _SliderRow(
                            label: 'Scala',
                            valueText: '${_params.scale.toStringAsFixed(1)}x',
                            value: _params.scale,
                            min: 0.5,
                            max: 2.5,
                            onChanged: (v) => setState(
                              () => _params = _params.copyWith(scale: v),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _SliderRow(
                            label: 'Angolo',
                            valueText:
                                '$angleSign${_params.angleDeg.toStringAsFixed(1)}°',
                            value: _params.angleDeg,
                            min: -45,
                            max: 45,
                            onChanged: (v) => setState(
                              () => _params = _params.copyWith(angleDeg: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            onPressed: () => setState(
                              () => _params = const CrosshairParams(),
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
                              label: const Text(
                                'Conferma e Salva Foto',
                                style: TextStyle(fontWeight: FontWeight.w800),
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

class _SliderRow extends StatelessWidget {
  const _SliderRow({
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
