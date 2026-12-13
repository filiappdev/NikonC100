import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/survey_models.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';

enum CameraCaptureMode {
  screenOcr,
  refDaCrosshair,
  refACrosshair,
  plan1,
  plan2,
}

class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({
    super.key,
    required this.mode,
    required this.distoModel,
    required this.onCaptured,
    required this.onPickFromGallery,
    required this.onClose,
  });

  final CameraCaptureMode mode;
  final DistoModel distoModel;
  final void Function(String path, CrosshairParams liveParams) onCaptured;
  final VoidCallback onPickFromGallery;
  final VoidCallback onClose;

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> {
  CameraController? _controller;
  String? _cameraError;
  bool _isTakingPhoto = false;
  CrosshairParams _crosshairParams = const CrosshairParams();

  bool get _isCrosshairMode =>
      widget.mode == CameraCaptureMode.refDaCrosshair ||
      widget.mode == CameraCaptureMode.refACrosshair;

  bool get _isPlanMode =>
      widget.mode == CameraCaptureMode.plan1 ||
      widget.mode == CameraCaptureMode.plan2;

  @override
  void initState() {
    super.initState();
    if (_isCrosshairMode) {
      CrosshairReticleCache.ensureLoaded();
    }
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _cameraError = 'Nessuna fotocamera disponibile.');
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _controller = ctrl);
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = e.toString());
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _updateCrosshair(Offset localPos, Size boxSize) {
    if (boxSize.width <= 0 || boxSize.height <= 0) return;
    setState(() {
      _crosshairParams = _crosshairParams.copyWith(
        xPct: ((localPos.dx / boxSize.width) * 100.0).clamp(5.0, 95.0),
        yPct: ((localPos.dy / boxSize.height) * 100.0).clamp(5.0, 95.0),
      );
    });
  }

  Future<void> _takePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _isTakingPhoto) return;
    HapticFeedback.mediumImpact();
    setState(() => _isTakingPhoto = true);
    try {
      final file = await ctrl.takePicture();
      widget.onCaptured(file.path, _crosshairParams);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isTakingPhoto = false;
          _cameraError = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleText = switch (widget.mode) {
      CameraCaptureMode.screenOcr => '1. Schermo Nikon C-100 (HA / HD / VD)',
      CameraCaptureMode.refDaCrosshair => 'Collima Rif. punto DAL PUNTO',
      CameraCaptureMode.refACrosshair => '5. Collima Rif. punto AL PUNTO',
      CameraCaptureMode.plan1 => 'Carica Planimetria 1',
      CameraCaptureMode.plan2 => 'Carica Planimetria 2',
    };

    final helperText = _isCrosshairMode
        ? 'Tocca o trascina per spostare il mirino live, poi scatta.'
        : _isPlanMode
            ? 'Inquadra tutta la planimetria o lo schizzo in piano, poi scatta.'
            : 'Inquadra le 3 righe HA, HD e VD del display Nikon C-100 nel riquadro.';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onClose();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(
            onPressed: widget.onClose,
            icon: const Icon(Icons.close),
          ),
          title: Text(
            titleText,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          actions: [
            if (_isCrosshairMode)
              IconButton(
                onPressed: () => setState(
                  () => _crosshairParams = const CrosshairParams(),
                ),
                icon: const Icon(Icons.center_focus_strong),
                tooltip: 'Centra mirino',
              ),
            IconButton(
              onPressed: widget.onPickFromGallery,
              icon: const Icon(Icons.photo_library_outlined),
              tooltip: 'Galleria',
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      color: const Color(0xFF1C1917),
                      child: _cameraError != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Fotocamera non disponibile ($_cameraError)',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      onPressed: widget.onPickFromGallery,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.resedaGreen,
                                      ),
                                      icon: const Icon(Icons.photo_library),
                                      label: const Text('Scegli foto da Galleria'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : (_controller == null || !_controller!.value.isInitialized)
                              ? const Center(child: CircularProgressIndicator())
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    final boxSize = Size(
                                      constraints.maxWidth,
                                      constraints.maxHeight,
                                    );
                                    return GestureDetector(
                                      onTapDown: _isCrosshairMode
                                          ? (d) => _updateCrosshair(
                                              d.localPosition, boxSize)
                                          : null,
                                      onPanUpdate: _isCrosshairMode
                                          ? (d) => _updateCrosshair(
                                              d.localPosition, boxSize)
                                          : null,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          CameraPreview(_controller!),
                                          if (_isCrosshairMode)
                                            CustomPaint(
                                              painter: CrosshairPainter(
                                                _crosshairParams,
                                              ),
                                            )
                                          else if (_isPlanMode)
                                            CustomPaint(
                                              painter: _PlanGuidePainter(),
                                            )
                                          else
                                            CustomPaint(
                                              painter: _LcdGuidePainter(),
                                            ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  children: [
                    Text(
                      helperText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFD6D3D1), fontSize: 12.5),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: 72,
                      height: 72,
                      child: ElevatedButton(
                        onPressed: (_controller != null &&
                                _controller!.value.isInitialized &&
                                !_isTakingPhoto)
                            ? _takePhoto
                            : null,
                        style: ElevatedButton.styleFrom(
                          shape: const CircleBorder(
                            side: BorderSide(color: Colors.white, width: 3),
                          ),
                          backgroundColor: AppColors.distoOrange,
                          padding: EdgeInsets.zero,
                        ),
                        child: _isTakingPhoto
                            ? const CircularProgressIndicator(color: Colors.white)
                            : const Icon(Icons.camera_alt,
                                color: Colors.white, size: 30),
                      ),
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

class _LcdGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final boxW = size.width * 0.82;
    final boxH = size.height * 0.48;
    final left = (size.width - boxW) / 2;
    final top = (size.height - boxH) / 2;
    final paint = Paint()
      ..color = AppColors.distoOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, boxW, boxH),
        const Radius.circular(12),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PlanGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final padW = size.width * 0.05;
    final padH = size.height * 0.05;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          padW,
          padH,
          size.width - padW * 2,
          size.height - padH * 2,
        ),
        const Radius.circular(14),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
