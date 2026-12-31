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
    this.targetPointName = '',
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
  final String targetPointName;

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

  FlashMode _flashMode = FlashMode.off;
  final Set<FlashMode> _unsupportedFlashModes = <FlashMode>{};
  bool _flashSupported = true;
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

  bool get _isFlashActive => _flashMode != FlashMode.off;

  List<FlashMode> get _flashCycleOrder => _isScreenOcrMode
      ? const [
          FlashMode.off,
          FlashMode.torch,
          FlashMode.always,
          FlashMode.auto,
        ]
      : const [
          FlashMode.off,
          FlashMode.always,
          FlashMode.torch,
          FlashMode.auto,
        ];

  IconData _flashIconFor(FlashMode mode) => switch (mode) {
        FlashMode.off => Icons.flash_off_rounded,
        FlashMode.always => Icons.flash_on_rounded,
        FlashMode.torch => Icons.flashlight_on_rounded,
        FlashMode.auto => Icons.flash_auto_rounded,
      };

  String _flashLabelFor(FlashMode mode) => switch (mode) {
        FlashMode.off => 'Flash OFF',
        FlashMode.always => 'Flash ON',
        FlashMode.torch => _isScreenOcrMode ? 'Torcia ON (45°)' : 'Torcia ON',
        FlashMode.auto => 'Flash AUTO',
      };

  Future<bool> _applyFlashMode(
    CameraController ctrl,
    FlashMode mode,
  ) async {
    try {
      await ctrl.setFlashMode(mode);
      if (!_isDisposed && mounted) {
        setState(() {
          _flashMode = mode;
          if (mode != FlashMode.off) _flashSupported = true;
        });
      }
      return true;
    } catch (_) {
      if (mode != FlashMode.off) {
        _unsupportedFlashModes.add(mode);
      }
      return false;
    }
  }

  Future<void> _cycleFlashMode() async {
    final ctrl = _controller;
    if (_isDisposed || ctrl == null || !ctrl.value.isInitialized) return;

    final order = _flashCycleOrder;
    final curIdx = order.indexOf(_flashMode);
    for (var step = 1; step <= order.length; step++) {
      final candidate = order[(curIdx + step) % order.length];
      if (candidate != FlashMode.off &&
          _unsupportedFlashModes.contains(candidate)) {
        continue;
      }
      final ok = await _applyFlashMode(ctrl, candidate);
      if (ok) {
        HapticFeedback.selectionClick();
        return;
      }
    }

    if (!_isDisposed && mounted) {
      setState(() {
        _flashMode = FlashMode.off;
        _flashSupported = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Flash non disponibile su questo dispositivo.'),
            duration: Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _selectFlashMode(FlashMode target) async {
    final ctrl = _controller;
    if (_isDisposed || ctrl == null || !ctrl.value.isInitialized) return;
    final ok = await _applyFlashMode(ctrl, target);
    if (ok) {
      HapticFeedback.selectionClick();
      return;
    }
    if (!_isDisposed && mounted) {
      final allFailed = _flashCycleOrder
          .where((m) => m != FlashMode.off)
          .every(_unsupportedFlashModes.contains);
      setState(() {
        if (allFailed) _flashSupported = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              allFailed
                  ? 'Flash non supportato da questo dispositivo.'
                  : 'Modalità "${_flashLabelFor(target)}" non supportata su questa fotocamera.',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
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
      if (_flashMode != FlashMode.off) {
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
          var boxW = vw * 0.84;
          var boxH = boxW / targetRatio;
          if (boxH > vh * 0.56) {
            boxH = vh * 0.56;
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
            var cropped =
                img.copyCrop(oriented, x: rx, y: ry, width: rw, height: rh);
            if (cropped.width > 960) {
              cropped = img.copyResize(
                cropped,
                width: 960,
                interpolation: img.Interpolation.linear,
              );
            }
            bytesToSave = Uint8List.fromList(img.encodeJpg(cropped, quality: 90));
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
              DateTime.now().difference(startedAt).inMilliseconds > 1900) {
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
            await Future<void>.delayed(const Duration(milliseconds: 25));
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
    final trimmedTarget = widget.targetPointName.trim();
    final titleText = switch (widget.mode) {
      CameraCaptureMode.screenOcr => 'Schermo Nikon C-100 (VD / HA / HD)',
      CameraCaptureMode.refDaCrosshair => 'Collima Rif. punto DAL PUNTO',
      CameraCaptureMode.refACrosshair => trimmedTarget.isNotEmpty
          ? 'Foto punto $trimmedTarget con reticolo'
          : 'Foto punto rilevato con reticolo',
      CameraCaptureMode.plan => 'Carica Planimetria ${widget.planNumber}',
    };

    final String helperText;
    if (_isCrosshairMode) {
      helperText = switch (_flashMode) {
        FlashMode.always =>
          'Flash ON allo scatto · Allinea il reticolo e scatta.',
        FlashMode.torch =>
          'Torcia ON · Punta il punto al buio, regola il reticolo e scatta.',
        FlashMode.auto =>
          'Flash AUTO · Trascina, pizzica o usa i cursori per il reticolo.',
        FlashMode.off =>
          'Trascina, pizzica o usa i cursori per regolare il reticolo (puoi attivare il flash).',
      };
    } else if (_isPlanMode) {
      helperText = 'Inquadra tutta la planimetria o lo schizzo in piano, poi scatta.';
    } else {
      helperText = switch (_flashMode) {
        FlashMode.torch =>
          'Torcia ON: illumina di lato a 45° (mai frontale sul vetro) · 3 frame OCR.',
        FlashMode.always =>
          'Flash ON allo scatto · Evita riflessi frontali perpendicolari sul vetro.',
        FlashMode.auto =>
          'Flash AUTO · Tocca il display per ROI e scatta.',
        FlashMode.off =>
          'Usa retroilluminazione C-100 o tocca Flash/Torcia se serve luce · Tocca il display per ROI.',
      };
    }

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
            if (_controller != null && _controller!.value.isInitialized) ...[
              IconButton(
                onPressed: _cycleFlashMode,
                icon: Icon(
                  _flashIconFor(_flashMode),
                  color: !_flashSupported
                      ? Colors.white38
                      : (_isFlashActive ? AppColors.nikonYellow : Colors.white),
                ),
                tooltip: _flashSupported
                    ? '${_flashLabelFor(_flashMode)} · Tocca per cambiare'
                    : 'Flash non supportato sul dispositivo',
              ),
              PopupMenuButton<FlashMode>(
                tooltip: 'Scegli modalità flash',
                icon: const Icon(Icons.arrow_drop_down, color: Colors.white70),
                onSelected: _selectFlashMode,
                itemBuilder: (ctx) => [
                  for (final mode in _flashCycleOrder)
                    if (mode == FlashMode.off ||
                        !_unsupportedFlashModes.contains(mode))
                      PopupMenuItem<FlashMode>(
                        value: mode,
                        child: Row(
                          children: [
                            Icon(
                              _flashIconFor(mode),
                              size: 18,
                              color: _flashMode == mode
                                  ? AppColors.distoOrange
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              switch (mode) {
                                FlashMode.off => 'Flash spento',
                                FlashMode.always => 'Flash allo scatto',
                                FlashMode.torch => 'Torcia fissa',
                                FlashMode.auto => 'Flash automatico',
                              },
                              style: TextStyle(
                                fontWeight: _flashMode == mode
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ],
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
                                                    Positioned(
                                                      top: 10,
                                                      right: 10,
                                                      child: Material(
                                                        color: Colors.black
                                                            .withValues(
                                                          alpha: 0.68,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        child: InkWell(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                          onTap:
                                                              _cycleFlashMode,
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 10,
                                                              vertical: 6,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                8,
                                                              ),
                                                              border:
                                                                  Border.all(
                                                                color: _isFlashActive
                                                                    ? AppColors
                                                                        .nikonYellow
                                                                    : Colors
                                                                        .white24,
                                                              ),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                  _flashIconFor(
                                                                    _flashMode,
                                                                  ),
                                                                  size: 15,
                                                                  color: !_flashSupported
                                                                      ? Colors
                                                                          .white38
                                                                      : (_isFlashActive
                                                                          ? AppColors
                                                                              .nikonYellow
                                                                          : Colors
                                                                              .white),
                                                                ),
                                                                const SizedBox(
                                                                  width: 5,
                                                                ),
                                                                Text(
                                                                  _flashLabelFor(
                                                                    _flashMode,
                                                                  ),
                                                                  style:
                                                                      TextStyle(
                                                                    color: !_flashSupported
                                                                        ? Colors
                                                                            .white38
                                                                        : (_isFlashActive
                                                                            ? AppColors
                                                                                .nikonYellow
                                                                            : Colors
                                                                                .white),
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w800,
                                                                  ),
                                                                ),
                                                              ],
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
                                  ? _cycleFlashMode
                                  : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: !_flashSupported
                                    ? Colors.white38
                                    : (_isFlashActive
                                        ? AppColors.nikonYellow
                                        : Colors.white),
                                backgroundColor: _isFlashActive
                                    ? AppColors.nikonYellow
                                        .withValues(alpha: 0.16)
                                    : null,
                                side: BorderSide(
                                  color: _isFlashActive
                                      ? AppColors.nikonYellow
                                      : Colors.white24,
                                ),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              icon: Icon(
                                _flashIconFor(_flashMode),
                                size: 16,
                              ),
                              label: Text(
                                _flashLabelFor(_flashMode),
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
    // Nikon C-100 16x4 display guide (16:7.5 aspect ratio, synced with OCR crop)
    const targetRatio = 16.0 / 7.5;
    var boxW = size.width * 0.84;
    var boxH = boxW / targetRatio;
    if (boxH > size.height * 0.56) {
      boxH = size.height * 0.56;
      boxW = boxH * targetRatio;
    }
    final left = (size.width - boxW) / 2;
    final top = (size.height - boxH) / 2;
    final right = left + boxW;
    final bottom = top + boxH;
    final lcdRect = Rect.fromLTWH(left, top, boxW, boxH);

    // Outer frame margin where brackets & tick rulers live
    final framePadX = math.min(20.0, left * 0.72);
    final framePadY = math.min(24.0, top * 0.65);
    final outerLeft = left - framePadX;
    final outerTop = top - framePadY;
    final outerRight = right + framePadX;
    final outerBottom = bottom + framePadY;

    // Darkened vignette outside LCD frame
    final dimPaint = Paint()..color = Colors.black.withValues(alpha: 0.58);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, top), dimPaint);
    canvas.drawRect(
      Rect.fromLTWH(0, bottom, size.width, size.height - bottom),
      dimPaint,
    );
    canvas.drawRect(Rect.fromLTWH(0, top, left, boxH), dimPaint);
    canvas.drawRect(
      Rect.fromLTWH(right, top, size.width - right, boxH),
      dimPaint,
    );

    // Subtle LCD glass tint & hairline alignment grid inside lcdRect
    final lcdFramePaint = Paint()
      ..color = AppColors.distoOrange.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(lcdRect, const Radius.circular(8)),
      lcdFramePaint,
    );

    final gridPaint = Paint()
      ..color = AppColors.distoOrange.withValues(alpha: 0.22)
      ..strokeWidth = 0.9;
    const rows = 4;
    for (var r = 1; r < rows; r++) {
      final gy = top + (boxH * r / rows);
      canvas.drawLine(Offset(left + 4, gy), Offset(right - 4, gy), gridPaint);
    }
    const cols = 3;
    for (var c = 1; c < cols; c++) {
      final gx = left + (boxW * c / cols);
      canvas.drawLine(Offset(gx, top + 4), Offset(gx, bottom - 4), gridPaint);
    }

    // Thick rounded orange L-shaped corner brackets
    const orange = AppColors.distoOrange;
    final bracketLen = math.min(28.0, math.min(boxW, boxH) * 0.26);
    final bracketPaint = Paint()
      ..color = orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const br = 8.0;

    // Top-left bracket
    canvas.drawPath(
      Path()
        ..moveTo(outerLeft, outerTop + bracketLen)
        ..lineTo(outerLeft, outerTop + br)
        ..quadraticBezierTo(outerLeft, outerTop, outerLeft + br, outerTop)
        ..lineTo(outerLeft + bracketLen, outerTop),
      bracketPaint,
    );
    // Top-right bracket
    canvas.drawPath(
      Path()
        ..moveTo(outerRight - bracketLen, outerTop)
        ..lineTo(outerRight - br, outerTop)
        ..quadraticBezierTo(outerRight, outerTop, outerRight, outerTop + br)
        ..lineTo(outerRight, outerTop + bracketLen),
      bracketPaint,
    );
    // Bottom-left bracket
    canvas.drawPath(
      Path()
        ..moveTo(outerLeft, outerBottom - bracketLen)
        ..lineTo(outerLeft, outerBottom - br)
        ..quadraticBezierTo(
          outerLeft,
          outerBottom,
          outerLeft + br,
          outerBottom,
        )
        ..lineTo(outerLeft + bracketLen, outerBottom),
      bracketPaint,
    );
    // Bottom-right bracket
    canvas.drawPath(
      Path()
        ..moveTo(outerRight - bracketLen, outerBottom)
        ..lineTo(outerRight - br, outerBottom)
        ..quadraticBezierTo(
          outerRight,
          outerBottom,
          outerRight,
          outerBottom - br,
        )
        ..lineTo(outerRight, outerBottom - bracketLen),
      bracketPaint,
    );

    // Fine orange ruler tick paint
    final tickPaint = Paint()
      ..color = orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.butt;

    final cx = size.width / 2;
    final cy = top + boxH / 2;

    // --- TOP RULER: [tick scale] [SCAN] [camera icon] [tick scale] ---
    final topRulerY = outerTop + 10;
    const topTickCount = 12;

    // [SCAN] badge text on top edge (laid out first to avoid overlapping camera icon)
    final scanTp = TextPainter(
      text: const TextSpan(
        text: '[SCAN]',
        style: TextStyle(
          color: orange,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scanLeft = cx - 18 - scanTp.width;
    if (scanLeft > outerLeft + bracketLen + 2) {
      scanTp.paint(canvas, Offset(scanLeft, topRulerY - scanTp.height / 2 + 1));
    }

    final topSegStartL = outerLeft + bracketLen + 8;
    final topSegEndL = scanLeft - 8;
    if (topSegEndL > topSegStartL + 16) {
      for (var i = 0; i <= topTickCount; i++) {
        final tx = topSegStartL + (topSegEndL - topSegStartL) * i / topTickCount;
        final len = (i == 0 || i == topTickCount || i == topTickCount ~/ 2)
            ? 8.5
            : (i % 3 == 0 ? 6.5 : 4.2);
        canvas.drawLine(
          Offset(tx, topRulerY - 3),
          Offset(tx, topRulerY - 3 + len),
          tickPaint,
        );
      }
    }
    final topSegStartR = cx + 18;
    final topSegEndR = outerRight - bracketLen - 8;
    if (topSegEndR > topSegStartR + 16) {
      for (var i = 0; i <= topTickCount; i++) {
        final tx = topSegStartR + (topSegEndR - topSegStartR) * i / topTickCount;
        final len = (i == 0 || i == topTickCount || i == topTickCount ~/ 2)
            ? 8.5
            : (i % 3 == 0 ? 6.5 : 4.2);
        canvas.drawLine(
          Offset(tx, topRulerY - 3),
          Offset(tx, topRulerY - 3 + len),
          tickPaint,
        );
      }
    }

    // Tiny framed camera icon in top center
    final camCenter = Offset(cx, topRulerY + 1);
    final camBox = Rect.fromCenter(center: camCenter, width: 22, height: 18);
    final camCornerPaint = Paint()
      ..color = orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    const cb = 4.5;
    canvas.drawLine(camBox.topLeft, camBox.topLeft + const Offset(cb, 0), camCornerPaint);
    canvas.drawLine(camBox.topLeft, camBox.topLeft + const Offset(0, cb), camCornerPaint);
    canvas.drawLine(camBox.topRight, camBox.topRight + const Offset(-cb, 0), camCornerPaint);
    canvas.drawLine(camBox.topRight, camBox.topRight + const Offset(0, cb), camCornerPaint);
    canvas.drawLine(camBox.bottomLeft, camBox.bottomLeft + const Offset(cb, 0), camCornerPaint);
    canvas.drawLine(camBox.bottomLeft, camBox.bottomLeft + const Offset(0, -cb), camCornerPaint);
    canvas.drawLine(camBox.bottomRight, camBox.bottomRight + const Offset(-cb, 0), camCornerPaint);
    canvas.drawLine(camBox.bottomRight, camBox.bottomRight + const Offset(0, -cb), camCornerPaint);

    final camFill = Paint()..color = orange;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: camCenter + const Offset(0, 1), width: 12, height: 8.5),
      const Radius.circular(1.8),
    );
    canvas.drawRRect(bodyRect, camFill);
    canvas.drawRect(
      Rect.fromCenter(center: camCenter + const Offset(0, -3.5), width: 5, height: 2.2),
      camFill,
    );
    canvas.drawCircle(
      camCenter + const Offset(0, 1),
      2.4,
      Paint()..color = Colors.black.withValues(alpha: 0.75),
    );

    // --- LEFT & RIGHT VERTICAL RULER TICKS ---
    const sideTickCount = 14;
    final sideTop = outerTop + bracketLen + 8;
    final sideBottom = outerBottom - bracketLen - 8;
    if (sideBottom > sideTop + 20) {
      final leftBaseX = outerLeft + 7;
      final rightBaseX = outerRight - 7;
      canvas.drawLine(Offset(leftBaseX, sideTop), Offset(leftBaseX, sideBottom), tickPaint);
      canvas.drawLine(Offset(rightBaseX, sideTop), Offset(rightBaseX, sideBottom), tickPaint);
      for (var i = 0; i <= sideTickCount; i++) {
        final ty = sideTop + (sideBottom - sideTop) * i / sideTickCount;
        final isCenter = i == sideTickCount ~/ 2;
        final isMajor = i == 0 || i == sideTickCount || i % 4 == 0;
        final len = isCenter ? 8.0 : (isMajor ? 6.0 : 3.5);
        canvas.drawLine(Offset(leftBaseX, ty), Offset(leftBaseX - len, ty), tickPaint);
        canvas.drawLine(Offset(rightBaseX, ty), Offset(rightBaseX + len, ty), tickPaint);
      }
    }

    // --- BOTTOM RULER + CENTER ALIGNMENT BAR ---
    final botBaseY = outerBottom - 7;
    const botTickCount = 12;
    final botSegStartL = outerLeft + bracketLen + 8;
    final botSegEndL = cx - 32;
    if (botSegEndL > botSegStartL + 16) {
      canvas.drawLine(Offset(botSegStartL, botBaseY), Offset(botSegEndL, botBaseY), tickPaint);
      for (var i = 0; i <= botTickCount; i++) {
        final tx = botSegStartL + (botSegEndL - botSegStartL) * i / botTickCount;
        final len = (i == 0 || i == botTickCount || i == botTickCount ~/ 2)
            ? 7.5
            : (i % 3 == 0 ? 5.5 : 3.2);
        canvas.drawLine(Offset(tx, botBaseY), Offset(tx, botBaseY - len), tickPaint);
      }
    }
    final botSegStartR = cx + 32;
    final botSegEndR = outerRight - bracketLen - 8;
    if (botSegEndR > botSegStartR + 16) {
      canvas.drawLine(Offset(botSegStartR, botBaseY), Offset(botSegEndR, botBaseY), tickPaint);
      for (var i = 0; i <= botTickCount; i++) {
        final tx = botSegStartR + (botSegEndR - botSegStartR) * i / botTickCount;
        final len = (i == 0 || i == botTickCount || i == botTickCount ~/ 2)
            ? 7.5
            : (i % 3 == 0 ? 5.5 : 3.2);
        canvas.drawLine(Offset(tx, botBaseY), Offset(tx, botBaseY - len), tickPaint);
      }
    }

    // Bold center orange bar + vertical crosshair tick
    final barPaint = Paint()
      ..color = orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 24, botBaseY - 1), Offset(cx + 24, botBaseY - 1), barPaint);
    canvas.drawLine(
      Offset(cx, botBaseY - 8),
      Offset(cx, botBaseY + 6),
      Paint()
        ..color = orange
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Faint center crosshair hint at middle of LCD
    canvas.drawLine(
      Offset(cx - 7, cy),
      Offset(cx + 7, cy),
      Paint()..color = orange.withValues(alpha: 0.35)..strokeWidth = 1.0,
    );
    canvas.drawLine(
      Offset(cx, cy - 7),
      Offset(cx, cy + 7),
      Paint()..color = orange.withValues(alpha: 0.35)..strokeWidth = 1.0,
    );

    // Single non-overlapping prompt placed above the outer reticle frame
    if (outerTop > 22) {
      final tp = TextPainter(
        text: const TextSpan(
          text: 'Allinea lo schermo LCD (VD · HA · HD) nel reticolo',
          style: TextStyle(
            color: AppColors.nikonYellow,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: boxW);
      tp.paint(
        canvas,
        Offset(cx - tp.width / 2, outerTop - tp.height - 6),
      );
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
