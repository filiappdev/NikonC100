import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';
import '../platform/media_store.dart';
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
  Size _previewSize = Size.zero;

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

  Future<String> _cropToLcdGuide(Uint8List rawBytes) async {
    try {
      if (_previewSize.width <= 0 || _previewSize.height <= 0) {
        return writeMediaBytes(
          rawBytes,
          prefix: 'nikon_lcd',
          ext: 'jpg',
          temporary: true,
        );
      }
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) {
        return writeMediaBytes(
          rawBytes,
          prefix: 'nikon_lcd',
          ext: 'jpg',
          temporary: true,
        );
      }
      final oriented = img.bakeOrientation(decoded);
      final iw = oriented.width.toDouble();
      final ih = oriented.height.toDouble();
      final vw = _previewSize.width;
      final vh = _previewSize.height;

      // Mirror _LcdGuidePainter's exact 16:7.5 centered rectangle
      const targetRatio = 16.0 / 7.5;
      var boxW = vw * 0.88;
      var boxH = boxW / targetRatio;
      if (boxH > vh * 0.65) {
        boxH = vh * 0.65;
        boxW = boxH * targetRatio;
      }
      final left = (vw - boxW) / 2.0;
      final top = (vh - boxH) / 2.0;

      // Map view coordinates to source image coordinates with generous 4% pad
      final viewAspect = vw / vh;
      final imgAspect = iw / ih;
      double sx, sy, sw, sh;
      if (imgAspect > viewAspect) {
        final scale = ih / vh;
        final drawW = vw * scale;
        final offX = (iw - drawW) / 2.0;
        sx = offX + left * scale;
        sy = top * scale;
        sw = boxW * scale;
        sh = boxH * scale;
      } else {
        final scale = iw / vw;
        final drawH = vh * scale;
        final offY = (ih - drawH) / 2.0;
        sx = left * scale;
        sy = offY + top * scale;
        sw = boxW * scale;
        sh = boxH * scale;
      }

      final padX = sw * 0.04;
      final padY = sh * 0.06;
      final rx = (sx - padX).floor().clamp(0, oriented.width - 1);
      final ry = (sy - padY).floor().clamp(0, oriented.height - 1);
      final rw = (sw + padX * 2).ceil().clamp(1, oriented.width - rx);
      final rh = (sh + padY * 2).ceil().clamp(1, oriented.height - ry);

      if (rw < 120 || rh < 60) {
        return writeMediaBytes(
          rawBytes,
          prefix: 'nikon_lcd',
          ext: 'jpg',
          temporary: true,
        );
      }
      final cropped = img.copyCrop(oriented, x: rx, y: ry, width: rw, height: rh);
      final jpgBytes = Uint8List.fromList(img.encodeJpg(cropped, quality: 94));
      return writeMediaBytes(
        jpgBytes,
        prefix: 'nikon_lcd',
        ext: 'jpg',
        temporary: true,
      );
    } catch (_) {
      return writeMediaBytes(
        rawBytes,
        prefix: 'nikon_lcd',
        ext: 'jpg',
        temporary: true,
      );
    }
  }

  Future<void> _takePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _isTakingPhoto) return;
    HapticFeedback.mediumImpact();
    setState(() => _isTakingPhoto = true);
    try {
      final file = await ctrl.takePicture();
      final rawBytes = await file.readAsBytes();
      final outPath = widget.mode == CameraCaptureMode.screenOcr
          ? await _cropToLcdGuide(rawBytes)
          : await writeMediaBytes(
              rawBytes,
              prefix: 'cam_raw',
              ext: 'jpg',
              temporary: true,
            );
      widget.onCaptured(outPath, _crosshairParams);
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
      CameraCaptureMode.screenOcr => '1. Schermo Nikon C-100 (VD / HA / HD)',
      CameraCaptureMode.refDaCrosshair => 'Collima Rif. punto DAL PUNTO',
      CameraCaptureMode.refACrosshair => '5. Collima Rif. punto AL PUNTO',
      CameraCaptureMode.plan1 => 'Carica Planimetria 1',
      CameraCaptureMode.plan2 => 'Carica Planimetria 2',
    };

    final helperText = _isCrosshairMode
        ? 'Tocca o trascina per spostare il mirino live, poi scatta.'
        : _isPlanMode
            ? 'Inquadra tutta la planimetria o lo schizzo in piano, poi scatta.'
            : 'Allinea le 3 righe nel riquadro: 1ª VD (m), 2ª HA (G), 3ª HD (m).';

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
                                    _previewSize = boxSize;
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
    // Nikon C-100 16x4 display guide (16:7.5 aspect ratio)
    const targetRatio = 16.0 / 7.5;
    var boxW = size.width * 0.88;
    var boxH = boxW / targetRatio;
    if (boxH > size.height * 0.65) {
      boxH = size.height * 0.65;
      boxW = boxH * targetRatio;
    }
    final left = (size.width - boxW) / 2;
    final top = (size.height - boxH) / 2;
    final lcdRect = Rect.fromLTWH(left, top, boxW, boxH);

    // Darkened vignette outside LCD frame
    final dimPaint = Paint()..color = Colors.black.withValues(alpha: 0.45);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, top), dimPaint);
    canvas.drawRect(
      Rect.fromLTWH(0, top + boxH, size.width, size.height - (top + boxH)),
      dimPaint,
    );
    canvas.drawRect(Rect.fromLTWH(0, top, left, boxH), dimPaint);
    canvas.drawRect(
      Rect.fromLTWH(left + boxW, top, size.width - (left + boxW), boxH),
      dimPaint,
    );

    // Outer orange frame
    final framePaint = Paint()
      ..color = AppColors.distoOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas.drawRRect(
      RRect.fromRectAndRadius(lcdRect, const Radius.circular(10)),
      framePaint,
    );

    // 4 horizontal row guides (1ª VD, 2ª HA, 3ª HD, 4ª MSR excluded)
    final rowH = boxH / 4.0;
    const labels = [
      '1ª VD (Dislivello · m)',
      '2ª HA (Angolo · G)',
      '3ª HD (Distanza · m)',
      '4ª MSR 1/5 (Esclusa da OCR)',
    ];

    for (var r = 0; r < 4; r++) {
      final rowY = top + r * rowH;
      if (r > 0) {
        final divPaint = Paint()
          ..color = r == 3
              ? Colors.white.withValues(alpha: 0.35)
              : AppColors.distoOrange.withValues(alpha: 0.55)
          ..strokeWidth = 1.0;
        const dashW = 6.0;
        const dashGap = 4.0;
        var x = left + 8.0;
        final maxX = left + boxW - 8.0;
        while (x < maxX) {
          final endX = (x + dashW < maxX) ? x + dashW : maxX;
          canvas.drawLine(Offset(x, rowY), Offset(endX, rowY), divPaint);
          x += dashW + dashGap;
        }
      }

      final tp = TextPainter(
        text: TextSpan(
          text: labels[r],
          style: TextStyle(
            color: r == 3
                ? Colors.white.withValues(alpha: 0.65)
                : AppColors.distoOrange.withValues(alpha: 0.95),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: boxW - 16);
      tp.paint(canvas, Offset(left + 9, rowY + 4));
    }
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
