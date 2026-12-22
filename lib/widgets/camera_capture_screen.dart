import 'dart:async';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../services/crosshair_renderer.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum CameraCaptureMode {
  screenOcr,
  refDaCrosshair,
  refACrosshair,
  plan,
}

class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({
    super.key,
    required this.mode,
    required this.distoModel,
    required this.onCaptured,
    this.onScreenBurstCaptured,
    required this.onPickFromGallery,
    required this.onClose,
    this.planNumber = 1,
    this.initialCrosshairParams = const CrosshairParams(),
  });

  final CameraCaptureMode mode;
  final DistoModel distoModel;
  final void Function(String path, CrosshairParams liveParams) onCaptured;
  final void Function(String primaryPath, List<String> burstPaths)?
      onScreenBurstCaptured;
  final VoidCallback onPickFromGallery;
  final VoidCallback onClose;
  final int planNumber;
  final CrosshairParams initialCrosshairParams;

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> {
  CameraController? _controller;
  String? _cameraError;
  bool _isTakingPhoto = false;
  String? _captureStatusText;
  late CrosshairParams _crosshairParams;
  CrosshairParams _gestureStartParams = const CrosshairParams();
  Offset? _lastFocalPoint;
  int _activePointers = 0;
  double _baseDetailsScale = 1.0;
  double _baseDetailsRotation = 0.0;
  bool _showReticleControls = true;
  Size _previewSize = Size.zero;

  bool _torchOn = false;
  bool _aeAfLocked = false;
  bool _evSupported = false;
  bool _isDisposed = false;
  double _minEv = -2.0;
  double _maxEv = 2.0;
  double _currentEv = -0.6;
  Offset? _roiFocusNorm;
  Timer? _aeLockTimer;

  bool get _isCrosshairMode =>
      widget.mode == CameraCaptureMode.refDaCrosshair ||
      widget.mode == CameraCaptureMode.refACrosshair;

  bool get _isPlanMode => widget.mode == CameraCaptureMode.plan;
  bool get _isScreenOcrMode => widget.mode == CameraCaptureMode.screenOcr;

  @override
  void initState() {
    super.initState();
    _crosshairParams = widget.initialCrosshairParams;
    if (_isCrosshairMode) {
      CrosshairReticleCache.ensureLoaded();
    }
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (_isDisposed || !mounted) return;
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
      if (_isDisposed || !mounted) {
        await ctrl.dispose();
        return;
      }

      // Regola 1: disattiva sempre il flash diretto all'avvio per evitare riflessi a specchio.
      try {
        await ctrl.setFlashMode(FlashMode.off);
      } catch (_) {}

      if (_isScreenOcrMode) {
        await _configureScreenOcrCamera(ctrl);
      }

      if (_isDisposed || !mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _controller = ctrl);
    } catch (e) {
      if (!_isDisposed && mounted) {
        setState(() => _cameraError = e.toString());
      }
    }
  }

  Future<void> _configureScreenOcrCamera(CameraController ctrl) async {
    // Regola 2: imposta EV leggermente negativo (-0.6) e blocco AE/AF sul ROI del display.
    try {
      final minEv = await ctrl.getMinExposureOffset();
      final maxEv = await ctrl.getMaxExposureOffset();
      if (maxEv > minEv) {
        final targetEv = (-0.6).clamp(minEv, maxEv).toDouble();
        await ctrl.setExposureOffset(targetEv);
        if (mounted) {
          _minEv = minEv;
          _maxEv = maxEv;
          _currentEv = targetEv;
          _evSupported = true;
        }
      }
    } catch (_) {}

    await _focusAndMeterOnRoi(ctrl, const Offset(0.5, 0.5), autoLockAfter: true);
  }

  Future<void> _focusAndMeterOnRoi(
    CameraController ctrl,
    Offset normPoint, {
    bool autoLockAfter = true,
  }) async {
    final safePt = Offset(
      normPoint.dx.clamp(0.05, 0.95).toDouble(),
      normPoint.dy.clamp(0.05, 0.95).toDouble(),
    );
    _aeLockTimer?.cancel();
    try {
      await ctrl.setExposureMode(ExposureMode.auto);
    } catch (_) {}
    try {
      await ctrl.setFocusMode(FocusMode.auto);
    } catch (_) {}
    try {
      await ctrl.setExposurePoint(safePt);
    } catch (_) {}
    try {
      await ctrl.setFocusPoint(safePt);
    } catch (_) {}

    if (mounted) {
      setState(() {
        _roiFocusNorm = safePt;
        _aeAfLocked = false;
      });
    }

    if (autoLockAfter) {
      _aeLockTimer = Timer(const Duration(milliseconds: 650), () async {
        if (!mounted || _controller != ctrl) return;
        await _setAeAfLock(true, ctrlOverride: ctrl);
      });
    }
  }

  Future<void> _setAeAfLock(
    bool lock, {
    CameraController? ctrlOverride,
  }) async {
    final ctrl = ctrlOverride ?? _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    _aeLockTimer?.cancel();
    try {
      await ctrl.setExposureMode(
        lock ? ExposureMode.locked : ExposureMode.auto,
      );
    } catch (_) {}
    try {
      await ctrl.setFocusMode(
        lock ? FocusMode.locked : FocusMode.auto,
      );
    } catch (_) {}
    if (mounted) {
      setState(() => _aeAfLocked = lock);
    }
  }

  Future<void> _toggleTorch() async {
    final ctrl = _controller;
    if (_isDisposed || ctrl == null || !ctrl.value.isInitialized) return;
    final next = !_torchOn;
    try {
      await ctrl.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (!_isDisposed && mounted) {
        setState(() => _torchOn = next);
      }
      HapticFeedback.selectionClick();
    } catch (_) {
      if (!_isDisposed && mounted) {
        setState(() => _torchOn = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Torcia hardware non disponibile su questa fotocamera.'),
              duration: Duration(seconds: 2),
            ),
          );
      }
    }
  }

  Future<void> _updateEv(double value) async {
    final ctrl = _controller;
    if (_isDisposed || ctrl == null || !ctrl.value.isInitialized || !_evSupported) {
      return;
    }
    final clamped = value.clamp(_minEv, _maxEv).toDouble();
    setState(() => _currentEv = clamped);
    try {
      await ctrl.setExposureOffset(clamped);
    } catch (_) {}
  }

  @override
  void dispose() {
    _isDisposed = true;
    _aeLockTimer?.cancel();
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      if (_torchOn) {
        unawaited(
          ctrl.setFlashMode(FlashMode.off).catchError((_) {}).whenComplete(
                ctrl.dispose,
              ),
        );
      } else {
        ctrl.dispose();
      }
    }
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

  void _handleScaleStart(ScaleStartDetails details) {
    _gestureStartParams = _crosshairParams;
    _lastFocalPoint = details.localFocalPoint;
    _activePointers = details.pointerCount;
    _baseDetailsScale = 1.0;
    _baseDetailsRotation = 0.0;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details, Size boxSize) {
    if (boxSize.width <= 0 || boxSize.height <= 0) return;

    if (details.pointerCount != _activePointers) {
      _activePointers = details.pointerCount;
      _lastFocalPoint = details.localFocalPoint;
      _gestureStartParams = _crosshairParams;
      _baseDetailsScale = details.scale > 0 ? details.scale : 1.0;
      _baseDetailsRotation = details.rotation;
      return;
    }

    final prev = _lastFocalPoint ?? details.localFocalPoint;
    final delta = details.localFocalPoint - prev;
    _lastFocalPoint = details.localFocalPoint;

    final nextX = (_crosshairParams.xPct + (delta.dx / boxSize.width) * 100.0)
        .clamp(5.0, 95.0);
    final nextY = (_crosshairParams.yPct + (delta.dy / boxSize.height) * 100.0)
        .clamp(5.0, 95.0);

    if (details.pointerCount >= 2) {
      final relScale =
          _baseDetailsScale > 0 ? (details.scale / _baseDetailsScale) : 1.0;
      final relRotDeg =
          (details.rotation - _baseDetailsRotation) * 180.0 / math.pi;
      final nextScale =
          (_gestureStartParams.scale * relScale).clamp(0.5, 2.5);
      final nextAngle =
          (_gestureStartParams.angleDeg + relRotDeg).clamp(-45.0, 45.0);
      setState(() {
        _crosshairParams = _crosshairParams.copyWith(
          xPct: nextX,
          yPct: nextY,
          scale: nextScale,
          angleDeg: nextAngle,
        );
      });
    } else {
      setState(() {
        _crosshairParams = _crosshairParams.copyWith(
          xPct: nextX,
          yPct: nextY,
        );
      });
    }
  }

  double _resolveCrosshairPreviewAspect(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return 3.0 / 4.0;
    final rawRatio = ctrl.value.aspectRatio;
    if (kIsWeb) {
      final ps = ctrl.value.previewSize;
      if (ps != null && ps.width > 0 && ps.height > 0) {
        return ps.width / ps.height;
      }
      return (rawRatio.isFinite && rawRatio > 0) ? rawRatio : (4.0 / 3.0);
    }
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return (rawRatio.isFinite && rawRatio > 0)
        ? (isLandscape ? rawRatio : (1.0 / rawRatio))
        : (3.0 / 4.0);
  }

  Future<String> _cropToLcdGuide(Uint8List rawBytes) async {
    var bytesToSave = rawBytes;
    try {
      if (_previewSize.width > 0 && _previewSize.height > 0) {
        final decoded = img.decodeImage(rawBytes);
        if (decoded != null) {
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

          if (rw >= 120 && rh >= 60) {
            final cropped =
                img.copyCrop(oriented, x: rx, y: ry, width: rw, height: rh);
            bytesToSave = Uint8List.fromList(img.encodeJpg(cropped, quality: 94));
          }
        }
      }
    } catch (_) {
      bytesToSave = rawBytes;
    }

    return writeMediaBytes(
      bytesToSave,
      prefix: 'nikon_lcd',
      ext: 'jpg',
      temporary: true,
    );
  }

  Future<void> _takePhoto() async {
    final ctrl = _controller;
    if (_isDisposed || ctrl == null || !ctrl.value.isInitialized || _isTakingPhoto) {
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _isTakingPhoto = true;
      _captureStatusText =
          _isScreenOcrMode ? 'Blocco AE/AF e scatto 1/3...' : null;
    });
    try {
      if (_isScreenOcrMode) {
        if (!_aeAfLocked) {
          await _setAeAfLock(true, ctrlOverride: ctrl);
        }
        // Capture up to 3 raw frames back-to-back first so JPEG cropping never
        // delays consecutive shutter releases or stalls on frame 1.
        final rawFrames = <Uint8List>[];
        final startedAt = DateTime.now();
        const targetFrames = 3;
        for (var i = 0; i < targetFrames; i++) {
          if (_isDisposed || !mounted) return;
          if (i > 0 &&
              DateTime.now().difference(startedAt).inMilliseconds > 2600) {
            break;
          }
          if (mounted) {
            setState(
              () => _captureStatusText = 'Scatto OCR ${i + 1}/$targetFrames...',
            );
          }
          try {
            final file = await ctrl.takePicture();
            final rawBytes = await file.readAsBytes();
            if (rawBytes.isNotEmpty) {
              rawFrames.add(rawBytes);
            }
          } catch (e) {
            if (rawFrames.isEmpty) rethrow;
            break;
          }
          if (i + 1 < targetFrames) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
        if (_isDisposed || !mounted || rawFrames.isEmpty) return;
        if (mounted) {
          setState(
            () => _captureStatusText = 'Ritaglio ROI (${rawFrames.length} frame)...',
          );
        }
        final burstPaths = <String>[];
        for (final rawBytes in rawFrames) {
          if (_isDisposed || !mounted) return;
          final croppedPath = await _cropToLcdGuide(rawBytes);
          burstPaths.add(croppedPath);
        }
        if (_isDisposed || !mounted || burstPaths.isEmpty) return;
        final primaryPath = burstPaths[burstPaths.length ~/ 2];
        if (widget.onScreenBurstCaptured != null) {
          widget.onScreenBurstCaptured!(primaryPath, burstPaths);
        } else {
          widget.onCaptured(primaryPath, _crosshairParams);
        }
        return;
      }

      final file = await ctrl.takePicture();
      final rawBytes = await file.readAsBytes();
      final outPath = await writeMediaBytes(
        rawBytes,
        prefix: 'cam_raw',
        ext: 'jpg',
        temporary: true,
      );
      if (_isDisposed || !mounted) return;
      widget.onCaptured(outPath, _crosshairParams);
    } catch (e) {
      if (!_isDisposed && mounted) {
        setState(() {
          _isTakingPhoto = false;
          _captureStatusText = null;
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
      CameraCaptureMode.refACrosshair => '5. Collima Rif. PUNTO RILEVATO',
      CameraCaptureMode.plan => 'Carica Planimetria ${widget.planNumber}',
    };

    final helperText = _isCrosshairMode
        ? 'Trascina, pizzica o usa i cursori per regolare il reticolo, poi scatta.'
        : _isPlanMode
            ? 'Inquadra tutta la planimetria o lo schizzo in piano, poi scatta.'
            : (_torchOn
                ? 'Torcia ON: illumina di lato a 45° (mai frontale sul vetro) · Acquisizione 3 frame OCR.'
                : 'Attiva la retroilluminazione del C-100 o la torcia a 45° · Tocca il display per ROI.');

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
            if (_controller != null && _controller!.value.isInitialized)
              IconButton(
                onPressed: _toggleTorch,
                icon: Icon(
                  _torchOn
                      ? Icons.flashlight_on_rounded
                      : Icons.flashlight_off_outlined,
                  color: _torchOn ? AppColors.nikonYellow : Colors.white,
                ),
                tooltip: _torchOn
                    ? 'Spegni torcia'
                    : 'Accendi torcia (luce a 45°)',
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
                              : _isCrosshairMode
                                  ? Center(
                                      child: AspectRatio(
                                        aspectRatio:
                                            _resolveCrosshairPreviewAspect(
                                          context,
                                        ),
                                        child: LayoutBuilder(
                                          builder: (context, constraints) {
                                            final boxSize = Size(
                                              constraints.maxWidth,
                                              constraints.maxHeight,
                                            );
                                            _previewSize = boxSize;
                                            final angleSign =
                                                _crosshairParams.angleDeg >= 0
                                                    ? '+'
                                                    : '';
                                            return GestureDetector(
                                              onTapUp: (d) =>
                                                  _updateCrosshair(
                                                d.localPosition,
                                                boxSize,
                                              ),
                                              onScaleStart: _handleScaleStart,
                                              onScaleUpdate: (d) =>
                                                  _handleScaleUpdate(
                                                d,
                                                boxSize,
                                              ),
                                              child: Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  CameraPreview(_controller!),
                                                  CustomPaint(
                                                    painter: CrosshairPainter(
                                                      _crosshairParams,
                                                    ),
                                                  ),
                                                  Positioned(
                                                    top: 10,
                                                    left: 10,
                                                    child: IgnorePointer(
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 10,
                                                          vertical: 5,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors.black
                                                              .withValues(
                                                            alpha: 0.62,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                          border: Border.all(
                                                            color: AppColors
                                                                .crosshairRed
                                                                .withValues(
                                                              alpha: 0.75,
                                                            ),
                                                          ),
                                                        ),
                                                        child: Text(
                                                          'X ${_crosshairParams.xPct.toStringAsFixed(0)}% · '
                                                          'Y ${_crosshairParams.yPct.toStringAsFixed(0)}% · '
                                                          '${_crosshairParams.scale.toStringAsFixed(1)}x · '
                                                          '$angleSign${_crosshairParams.angleDeg.toStringAsFixed(0)}°',
                                                          style:
                                                              const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 11,
                                                            fontFamily: AppTheme
                                                                .fontMono,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    )
                                  : Center(
                                      child: AspectRatio(
                                        aspectRatio:
                                            _resolveCrosshairPreviewAspect(
                                          context,
                                        ),
                                        child: LayoutBuilder(
                                          builder: (context, constraints) {
                                            final boxSize = Size(
                                              constraints.maxWidth,
                                              constraints.maxHeight,
                                            );
                                            _previewSize = boxSize;
                                            return GestureDetector(
                                              onTapUp: _isScreenOcrMode &&
                                                      _controller != null
                                                  ? (d) {
                                                      if (boxSize.width > 0 &&
                                                          boxSize.height > 0) {
                                                        _focusAndMeterOnRoi(
                                                          _controller!,
                                                          Offset(
                                                            d.localPosition.dx /
                                                                boxSize.width,
                                                            d.localPosition.dy /
                                                                boxSize.height,
                                                          ),
                                                          autoLockAfter: true,
                                                        );
                                                      }
                                                    }
                                                  : null,
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              CameraPreview(_controller!),
                                              if (_isPlanMode)
                                                CustomPaint(
                                                  painter: _PlanGuidePainter(),
                                                )
                                              else
                                                CustomPaint(
                                                  painter: _LcdGuidePainter(),
                                                ),
                                              if (_isScreenOcrMode &&
                                                  _roiFocusNorm != null)
                                                Positioned(
                                                  left: _roiFocusNorm!.dx *
                                                          boxSize.width -
                                                      18,
                                                  top: _roiFocusNorm!.dy *
                                                          boxSize.height -
                                                      18,
                                                  child: IgnorePointer(
                                                    child: Container(
                                                      width: 36,
                                                      height: 36,
                                                      decoration: BoxDecoration(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        border: Border.all(
                                                          color: _aeAfLocked
                                                              ? AppColors
                                                                  .nikonYellow
                                                              : Colors.white70,
                                                          width: 1.8,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              if (_isScreenOcrMode)
                                                Positioned(
                                                  top: 10,
                                                  left: 10,
                                                  right: 10,
                                                  child: IgnorePointer(
                                                    child: Row(
                                                      children: [
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: Colors.black
                                                                .withValues(
                                                              alpha: 0.65,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              8,
                                                            ),
                                                          ),
                                                          child: Text(
                                                            _aeAfLocked
                                                                ? 'AE/AF BLOCCATI'
                                                                : 'AE/AF AUTO',
                                                            style: TextStyle(
                                                              color: _aeAfLocked
                                                                  ? AppColors
                                                                      .nikonYellow
                                                                  : Colors
                                                                      .white,
                                                              fontSize: 10.5,
                                                              fontFamily:
                                                                  AppTheme
                                                                      .fontMono,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        const Spacer(),
                                                        if (_evSupported)
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 8,
                                                              vertical: 4,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: Colors
                                                                  .black
                                                                  .withValues(
                                                                alpha: 0.65,
                                                              ),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                8,
                                                              ),
                                                            ),
                                                            child: Text(
                                                              'EV ${_currentEv >= 0 ? '+' : ''}${_currentEv.toStringAsFixed(1)}',
                                                              style:
                                                                  const TextStyle(
                                                                color:
                                                                    Colors.white,
                                                                fontSize: 10.5,
                                                                fontFamily:
                                                                    AppTheme
                                                                        .fontMono,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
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
                ),
              ),
              if (_isScreenOcrMode)
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1917),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: (_controller != null &&
                                      _controller!.value.isInitialized)
                                  ? _toggleTorch
                                  : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _torchOn
                                    ? AppColors.nikonYellow
                                    : Colors.white,
                                backgroundColor: _torchOn
                                    ? AppColors.nikonYellow
                                        .withValues(alpha: 0.16)
                                    : null,
                                side: BorderSide(
                                  color: _torchOn
                                      ? AppColors.nikonYellow
                                      : Colors.white24,
                                ),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              icon: Icon(
                                _torchOn
                                    ? Icons.flashlight_on_rounded
                                    : Icons.flashlight_off_outlined,
                                size: 16,
                              ),
                              label: Text(
                                _torchOn ? 'Torcia ON (45°)' : 'Torcia OFF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: (_controller != null &&
                                      _controller!.value.isInitialized)
                                  ? () => _setAeAfLock(!_aeAfLocked)
                                  : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _aeAfLocked
                                    ? AppColors.nikonYellow
                                    : Colors.white,
                                backgroundColor: _aeAfLocked
                                    ? AppColors.nikonYellow
                                        .withValues(alpha: 0.16)
                                    : null,
                                side: BorderSide(
                                  color: _aeAfLocked
                                      ? AppColors.nikonYellow
                                      : Colors.white24,
                                ),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              icon: Icon(
                                _aeAfLocked
                                    ? Icons.lock_rounded
                                    : Icons.lock_open_rounded,
                                size: 16,
                              ),
                              label: Text(
                                _aeAfLocked ? 'AE/AF Lock ON' : 'Blocca AE/AF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_evSupported) ...[
                        const SizedBox(height: 4),
                        Builder(
                          builder: (context) {
                            final evMin = _minEv.clamp(-2.5, 2.4).toDouble();
                            final evMax = math
                                .max(evMin + 0.1, _maxEv.clamp(-2.4, 2.5))
                                .toDouble();
                            return _CompactReticleSlider(
                              label: 'Esposizione (EV anti-abbaglio)',
                              valueText:
                                  '${_currentEv >= 0 ? '+' : ''}${_currentEv.toStringAsFixed(1)} EV',
                              value: _currentEv.clamp(evMin, evMax).toDouble(),
                              min: evMin,
                              max: evMax,
                              onChanged: _updateEv,
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              if (_isCrosshairMode && _showReticleControls)
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1917),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _CompactReticleSlider(
                              label: 'X',
                              valueText:
                                  '${_crosshairParams.xPct.toStringAsFixed(0)}%',
                              value: _crosshairParams.xPct,
                              min: 5,
                              max: 95,
                              onChanged: (v) => setState(
                                () => _crosshairParams =
                                    _crosshairParams.copyWith(xPct: v),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _CompactReticleSlider(
                              label: 'Y',
                              valueText:
                                  '${_crosshairParams.yPct.toStringAsFixed(0)}%',
                              value: _crosshairParams.yPct,
                              min: 5,
                              max: 95,
                              onChanged: (v) => setState(
                                () => _crosshairParams =
                                    _crosshairParams.copyWith(yPct: v),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactReticleSlider(
                              label: 'Scala',
                              valueText:
                                  '${_crosshairParams.scale.toStringAsFixed(1)}x',
                              value: _crosshairParams.scale,
                              min: 0.5,
                              max: 2.5,
                              onChanged: (v) => setState(
                                () => _crosshairParams =
                                    _crosshairParams.copyWith(scale: v),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _CompactReticleSlider(
                              label: 'Angolo',
                              valueText:
                                  '${_crosshairParams.angleDeg >= 0 ? '+' : ''}${_crosshairParams.angleDeg.toStringAsFixed(0)}°',
                              value: _crosshairParams.angleDeg,
                              min: -45,
                              max: 45,
                              onChanged: (v) => setState(
                                () => _crosshairParams =
                                    _crosshairParams.copyWith(angleDeg: v),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  children: [
                    Text(
                      _captureStatusText ?? helperText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFD6D3D1),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isCrosshairMode) ...[
                          IconButton.filledTonal(
                            onPressed: () => setState(
                              () =>
                                  _showReticleControls = !_showReticleControls,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: _showReticleControls
                                  ? AppColors.distoOrange
                                      .withValues(alpha: 0.28)
                                  : Colors.white.withValues(alpha: 0.14),
                              foregroundColor: Colors.white,
                            ),
                            icon: Icon(
                              _showReticleControls
                                  ? Icons.tune
                                  : Icons.tune_outlined,
                            ),
                            tooltip: _showReticleControls
                                ? 'Nascondi controlli reticolo'
                                : 'Modifica reticolo',
                          ),
                          const SizedBox(width: 24),
                        ],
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
                                ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    color: Colors.white,
                                    size: 30,
                                  ),
                          ),
                        ),
                        if (_isCrosshairMode) ...[
                          const SizedBox(width: 24),
                          IconButton.filledTonal(
                            onPressed: () => setState(
                              () => _crosshairParams = const CrosshairParams(),
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.14),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.center_focus_strong),
                            tooltip: 'Centra mirino',
                          ),
                        ],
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

class _CompactReticleSlider extends StatelessWidget {
  const _CompactReticleSlider({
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
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFD6D3D1),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              valueText,
              style: const TextStyle(
                color: AppColors.distoOrangeDark,
                fontSize: 10.5,
                fontFamily: AppTheme.fontMono,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        SizedBox(
          height: 28,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2.8,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: AppColors.distoOrange,
              thumbColor: AppColors.crosshairRed,
              inactiveTrackColor: const Color(0xFF44403C),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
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
