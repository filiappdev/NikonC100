import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';

class CrosshairReticleCache {
  CrosshairReticleCache._();

  static const String assetPath = 'assets/images/reticle_crosshair.png';
  static final ValueNotifier<int> version = ValueNotifier<int>(0);
  static ui.Image? _cachedImage;
  static Future<ui.Image?>? _loadingFuture;

  static ui.Image? get image => _cachedImage;

  static Future<ui.Image?> ensureLoaded() {
    if (_cachedImage != null) {
      return Future<ui.Image?>.value(_cachedImage);
    }
    return _loadingFuture ??= _loadAndStripWhiteBackground();
  }

  static Future<ui.Image?> _loadAndStripWhiteBackground() async {
    try {
      final byteData = await rootBundle.load(assetPath);
      final decoded = img.decodePng(byteData.buffer.asUint8List());
      if (decoded == null) return null;

      final w = decoded.width;
      final h = decoded.height;
      final rgba = Uint8List(w * h * 4);
      var offset = 0;

      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final px = decoded.getPixel(x, y);
          final r = px.r.toInt();
          final g = px.g.toInt();
          final b = px.b.toInt();
          final origA = px.a.toInt();

          final minGB = math.min(g, b);
          final rawAlpha = ((255 - minGB) * 1.15).round();
          final alpha = rawAlpha < 10 ? 0 : math.min(255, rawAlpha);

          if (alpha == 0 || origA == 0) {
            rgba[offset] = 0;
            rgba[offset + 1] = 0;
            rgba[offset + 2] = 0;
            rgba[offset + 3] = 0;
          } else {
            final a = alpha / 255.0;
            rgba[offset] =
                ((r - (1.0 - a) * 255.0) / a).round().clamp(0, 255);
            rgba[offset + 1] =
                ((g - (1.0 - a) * 255.0) / a).round().clamp(0, 255);
            rgba[offset + 2] =
                ((b - (1.0 - a) * 255.0) / a).round().clamp(0, 255);
            rgba[offset + 3] = ((origA * alpha) / 255.0).round().clamp(0, 255);
          }
          offset += 4;
        }
      }

      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        rgba,
        w,
        h,
        ui.PixelFormat.rgba8888,
        (ui.Image result) => completer.complete(result),
      );
      final uiImg = await completer.future;
      _cachedImage = uiImg;
      version.value++;
      return uiImg;
    } catch (_) {
      _loadingFuture = null;
      return null;
    }
  }
}

class PlanCompositeMarker {
  const PlanCompositeMarker({
    required this.params,
    required this.label,
  });

  final CrosshairParams params;
  final String label;
}

class CrosshairPainter extends CustomPainter {
  CrosshairPainter(this.params, {this.sizeFactor = 0.56})
      : super(repaint: CrosshairReticleCache.version);

  final CrosshairParams params;
  final double sizeFactor;

  @override
  void paint(Canvas canvas, Size size) {
    drawCrosshairOnCanvas(canvas, size, params, sizeFactor: sizeFactor);
  }

  @override
  bool shouldRepaint(covariant CrosshairPainter oldDelegate) {
    return oldDelegate.params.xPct != params.xPct ||
        oldDelegate.params.yPct != params.yPct ||
        oldDelegate.params.scale != params.scale ||
        oldDelegate.params.angleDeg != params.angleDeg ||
        oldDelegate.sizeFactor != sizeFactor;
  }
}

class PlanMarkersPainter extends CustomPainter {
  PlanMarkersPainter({
    this.existingMarkers = const [],
    this.activeParams,
    this.activeLabel = '',
  }) : super(repaint: CrosshairReticleCache.version);

  final List<PlanExistingMarker> existingMarkers;
  final CrosshairParams? activeParams;
  final String activeLabel;

  @override
  void paint(Canvas canvas, Size size) {
    for (final marker in existingMarkers) {
      drawPlanMarkerOnCanvas(
        canvas,
        size,
        marker.params,
        marker.label.trim().isNotEmpty ? marker.label : marker.code,
        isSecondary: true,
      );
    }
    if (activeParams != null) {
      drawPlanMarkerOnCanvas(
        canvas,
        size,
        activeParams!,
        activeLabel.trim().isNotEmpty ? activeLabel : 'Punto',
      );
    }
  }

  @override
  bool shouldRepaint(covariant PlanMarkersPainter oldDelegate) {
    return oldDelegate.existingMarkers != existingMarkers ||
        oldDelegate.activeParams?.xPct != activeParams?.xPct ||
        oldDelegate.activeParams?.yPct != activeParams?.yPct ||
        oldDelegate.activeParams?.scale != activeParams?.scale ||
        oldDelegate.activeLabel != activeLabel;
  }
}

void drawCrosshairOnCanvas(
  Canvas canvas,
  Size size,
  CrosshairParams params, {
  double sizeFactor = 0.56,
}) {
  final w = size.width;
  final h = size.height;
  if (w <= 0 || h <= 0) return;

  final cx = (w * params.xPct) / 100.0;
  final cy = (h * params.yPct) / 100.0;
  final minSide = math.min(w, h);
  final reticleSize = minSide * sizeFactor * params.scale;

  canvas.save();
  canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
  canvas.translate(cx, cy);
  canvas.rotate(params.angleDeg * math.pi / 180.0);

  final reticleImg = CrosshairReticleCache.image;
  if (reticleImg != null) {
    final src = Rect.fromLTWH(
      0,
      0,
      reticleImg.width.toDouble(),
      reticleImg.height.toDouble(),
    );
    final dst = Rect.fromCenter(
      center: Offset.zero,
      width: reticleSize,
      height: reticleSize,
    );
    final paint = Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true;
    canvas.drawImageRect(reticleImg, src, dst, paint);
  } else {
    unawaited(CrosshairReticleCache.ensureLoaded());
    const distoRed = Color(0xFFDC2626);
    final arm = reticleSize * 0.45;
    final fallbackPaint = Paint()
      ..color = distoRed
      ..strokeWidth = math.max(2.5, minSide * 0.006)
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset.zero, reticleSize * 0.42, fallbackPaint);
    canvas.drawLine(Offset(0, -arm), Offset(0, arm), fallbackPaint);
    canvas.drawLine(Offset(-arm, 0), Offset(arm, 0), fallbackPaint);
  }

  canvas.restore();
}

void drawPlanMarkerOnCanvas(
  Canvas canvas,
  Size size,
  CrosshairParams params,
  String labelText, {
  bool isSecondary = false,
}) {
  final w = size.width;
  final h = size.height;
  if (w <= 0 || h <= 0) return;

  if (isSecondary) {
    canvas.saveLayer(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = Colors.white.withValues(alpha: 0.72),
    );
  } else {
    canvas.save();
  }

  drawCrosshairOnCanvas(canvas, size, params, sizeFactor: 0.16);

  final cleanLabel = labelText.trim();
  if (cleanLabel.isNotEmpty) {
    final cx = (w * params.xPct) / 100.0;
    final cy = (h * params.yPct) / 100.0;
    final minSide = math.min(w, h);
    final reticleSize = minSide * 0.16 * params.scale;
    final double fontSize = (minSide * 0.025).clamp(11.0, 34.0).toDouble();
    final padX = math.max(6.0, fontSize * 0.42);
    final padY = math.max(3.0, fontSize * 0.24);
    final maxTextW = math.max(60.0, w * 0.42);

    final tp = TextPainter(
      text: TextSpan(
        text: cleanLabel,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: isSecondary ? const Color(0xFF991B1B) : const Color(0xFFDC2626),
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextW);

    final boxW = tp.width + padX * 2;
    final boxH = tp.height + padY * 2;
    final gap = math.max(6.0, reticleSize * 0.56);

    var boxX = cx + gap;
    if (boxX + boxW > w - 4) {
      boxX = cx - gap - boxW;
    }
    boxX = boxX.clamp(4.0, math.max(4.0, w - boxW - 4.0)).toDouble();
    final double boxY =
        (cy - boxH / 2.0).clamp(4.0, math.max(4.0, h - boxH - 4.0)).toDouble();

    final radius = Radius.circular(math.max(4.0, fontSize * 0.3));
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxX, boxY, boxW, boxH),
      radius,
    );

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white.withValues(alpha: isSecondary ? 0.86 : 0.96)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = isSecondary
            ? const Color(0xFFDC2626).withValues(alpha: 0.75)
            : const Color(0xFFDC2626)
        ..strokeWidth = math.max(1.5, minSide * 0.0028)
        ..style = PaintingStyle.stroke,
    );

    tp.paint(canvas, Offset(boxX + padX, boxY + padY));
  }

  canvas.restore();
}

Future<Uint8List?> renderBurnedCrosshairJpeg(
  String rawImagePath,
  CrosshairParams params, {
  int quality = 88,
}) async {
  final file = File(rawImagePath);
  if (!await file.exists()) return null;

  await CrosshairReticleCache.ensureLoaded();

  final bytes = await file.readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final uiImage = frame.image;

  final w = uiImage.width.toDouble();
  final h = uiImage.height.toDouble();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(uiImage, Offset.zero, Paint());
  drawCrosshairOnCanvas(canvas, Size(w, h), params);

  final picture = recorder.endRecording();
  final rendered = await picture.toImage(uiImage.width, uiImage.height);
  final byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
  uiImage.dispose();
  rendered.dispose();
  if (byteData == null) return null;

  final decoded = img.decodePng(byteData.buffer.asUint8List());
  if (decoded == null) return null;
  return Uint8List.fromList(img.encodeJpg(decoded, quality: quality));
}

Future<Uint8List?> renderCompositePlanJpeg(
  String planImagePath,
  List<PlanCompositeMarker> markers, {
  int quality = 90,
}) async {
  final file = File(planImagePath);
  if (!await file.exists()) return null;

  await CrosshairReticleCache.ensureLoaded();

  final bytes = await file.readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final uiImage = frame.image;

  final w = uiImage.width.toDouble();
  final h = uiImage.height.toDouble();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(uiImage, Offset.zero, Paint());
  for (final marker in markers) {
    drawPlanMarkerOnCanvas(canvas, Size(w, h), marker.params, marker.label);
  }

  final picture = recorder.endRecording();
  final rendered = await picture.toImage(uiImage.width, uiImage.height);
  final byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
  uiImage.dispose();
  rendered.dispose();
  if (byteData == null) return null;

  final decoded = img.decodePng(byteData.buffer.asUint8List());
  if (decoded == null) return null;
  return Uint8List.fromList(img.encodeJpg(decoded, quality: quality));
}
