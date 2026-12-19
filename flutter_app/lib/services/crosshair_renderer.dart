import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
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
    this.subLabel = '',
    this.color = PlanMarkerColor.red,
  });

  final CrosshairParams params;
  final String label;
  final String subLabel;
  final PlanMarkerColor color;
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
    this.activeSubLabel = '',
    this.activeColor = PlanMarkerColor.red,
  }) : super(repaint: CrosshairReticleCache.version);

  final List<PlanExistingMarker> existingMarkers;
  final CrosshairParams? activeParams;
  final String activeLabel;
  final String activeSubLabel;
  final PlanMarkerColor activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (final marker in existingMarkers) {
      drawPlanMarkerOnCanvas(
        canvas,
        size,
        marker.params,
        marker.label.trim().isNotEmpty ? marker.label : marker.code,
        subLabel: marker.subLabel,
        isSecondary: true,
        color: marker.color,
      );
    }
    if (activeParams != null) {
      drawPlanMarkerOnCanvas(
        canvas,
        size,
        activeParams!,
        activeLabel.trim().isNotEmpty ? activeLabel : 'Punto',
        subLabel: activeSubLabel,
        color: activeColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant PlanMarkersPainter oldDelegate) {
    return oldDelegate.existingMarkers != existingMarkers ||
        oldDelegate.activeParams?.xPct != activeParams?.xPct ||
        oldDelegate.activeParams?.yPct != activeParams?.yPct ||
        oldDelegate.activeParams?.scale != activeParams?.scale ||
        oldDelegate.activeLabel != activeLabel ||
        oldDelegate.activeSubLabel != activeSubLabel ||
        oldDelegate.activeColor != activeColor;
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

void _drawMapPinShape(
  Canvas canvas,
  double cx,
  double cy,
  double pinHeight,
  Color fillColor,
  Color strokeColor,
) {
  final radius = pinHeight * 0.42;
  final center = Offset(cx, cy - radius);

  final shadowPath = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  canvas.drawShadow(shadowPath, const Color(0xFF000000).withValues(alpha: 0.45), 3.0, false);

  final whitePaint = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.fill;
  canvas.drawCircle(center, radius, whitePaint);

  final redPaint = Paint()
    ..color = fillColor
    ..style = PaintingStyle.fill;

  // Top-right quadrant
  canvas.drawArc(
    Rect.fromCircle(center: center, radius: radius),
    -math.pi / 2,
    math.pi / 2,
    true,
    redPaint,
  );

  // Bottom-left quadrant
  canvas.drawArc(
    Rect.fromCircle(center: center, radius: radius),
    math.pi,
    math.pi / 2,
    true,
    redPaint,
  );

  // Outer border circle
  final borderPaint = Paint()
    ..color = strokeColor
    ..strokeWidth = math.max(1.5, radius * 0.12)
    ..style = PaintingStyle.stroke;
  canvas.drawCircle(center, radius, borderPaint);

  // Crosshair lines
  final ext = radius * 0.45;
  final crossPaint = Paint()
    ..color = strokeColor
    ..strokeWidth = math.max(1.2, radius * 0.08)
    ..style = PaintingStyle.stroke;

  canvas.drawLine(Offset(center.dx - radius - ext, center.dy), Offset(center.dx + radius + ext, center.dy), crossPaint);
  canvas.drawLine(Offset(center.dx, center.dy - radius - ext), Offset(center.dx, center.dy + radius + ext), crossPaint);

  // Center anchor
  canvas.drawCircle(
    center,
    math.max(1.5, radius * 0.1),
    Paint()..color = strokeColor,
  );
}

void _drawElevationSymbol(
  Canvas canvas,
  double x,
  double y,
  double size,
  Color color,
) {
  final w = size * 1.1;
  final triH = size * 0.82;
  final cx = x + w / 2.0;
  final apexY = y + triH;
  final datumY = y + size * 0.92;

  final triPath = Path()
    ..moveTo(x, y)
    ..lineTo(x + w, y)
    ..lineTo(cx, apexY)
    ..close();

  canvas.drawPath(
    triPath,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill,
  );

  final halfPath = Path()
    ..moveTo(x, y)
    ..lineTo(cx, y)
    ..lineTo(cx, apexY)
    ..close();

  canvas.drawPath(
    halfPath,
    Paint()
      ..color = color
      ..style = PaintingStyle.fill,
  );

  final strokePaint = Paint()
    ..color = color
    ..strokeWidth = math.max(1.1, size * 0.11)
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  canvas.drawPath(triPath, strokePaint);
  canvas.drawLine(
    Offset(x - w * 0.1, datumY),
    Offset(x + w * 1.1, datumY),
    strokePaint,
  );
}

void drawPlanMarkerOnCanvas(
  Canvas canvas,
  Size size,
  CrosshairParams params,
  String labelText, {
  String subLabel = '',
  bool isSecondary = false,
  PlanMarkerColor color = PlanMarkerColor.red,
}) {
  final w = size.width;
  final h = size.height;
  if (w <= 0 || h <= 0) return;

  final isBlue = color == PlanMarkerColor.blue;
  final fillColor = isBlue ? const Color(0xFF2563EB) : const Color(0xFFDC2626);
  final textColor = isBlue
      ? const Color(0xFF1D4ED8)
      : (isSecondary ? const Color(0xFF991B1B) : const Color(0xFFDC2626));

  if (isSecondary) {
    canvas.saveLayer(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.85),
    );
  } else {
    canvas.save();
  }

  final cx = (w * params.xPct) / 100.0;
  final cy = (h * params.yPct) / 100.0;
  final minSide = math.min(w, h);
  final double pinHeight =
      (minSide * 0.075 * params.scale).clamp(18.0, 84.0).toDouble();

  _drawMapPinShape(canvas, cx, cy, pinHeight, fillColor, textColor);

  final cleanLabel = labelText.trim();
  final cleanSub = subLabel.trim();
  if (cleanLabel.isNotEmpty || cleanSub.isNotEmpty) {
    final double fontSize = (minSide * 0.023).clamp(11.0, 30.0).toDouble();
    final double subFontSize = math.max(9.0, fontSize * 0.84);
    final double padX = math.max(6.0, fontSize * 0.45);
    final double padY = math.max(3.0, fontSize * 0.28);
    final double lineGap =
        (cleanLabel.isNotEmpty && cleanSub.isNotEmpty)
            ? math.max(3.0, fontSize * 0.2)
            : 0.0;
    final double maxTextW = math.max(80.0, w * 0.44);

    final double elevIconSize =
        cleanSub.isNotEmpty ? math.max(8.0, subFontSize * 0.95) : 0.0;
    final double elevIconW = cleanSub.isNotEmpty ? elevIconSize * 1.15 : 0.0;
    final double elevGap =
        cleanSub.isNotEmpty ? math.max(4.0, subFontSize * 0.35) : 0.0;

    TextPainter? mainTp;
    if (cleanLabel.isNotEmpty) {
      mainTp = TextPainter(
        text: TextSpan(
          text: cleanLabel,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxTextW);
    }

    TextPainter? subTp;
    if (cleanSub.isNotEmpty) {
      subTp = TextPainter(
        text: TextSpan(
          text: cleanSub,
          style: TextStyle(
            fontSize: subFontSize,
            fontWeight: FontWeight.w600,
            fontFamily: 'JetBrainsMono',
            color: const Color(0xFF1E293B),
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(40.0, maxTextW - elevIconW - elevGap));
    }

    final double subRowWidth =
        cleanSub.isNotEmpty ? elevIconW + elevGap + (subTp?.width ?? 0.0) : 0.0;
    final textW = math.max(mainTp?.width ?? 0.0, subRowWidth);
    final contentH = (mainTp?.height ?? 0.0) +
        lineGap +
        (subTp?.height ?? 0.0);
    final boxW = textW + padX * 2;
    final boxH = contentH + padY * 2;

    final double radiusPin = pinHeight * 0.42;
    final double bottomExtent = radiusPin * 0.45;
    final double topExtent = radiusPin * 2.45;
    final double gap = math.max(5.0, pinHeight * 0.18);

    final double boxX = (cx - boxW / 2.0)
        .clamp(4.0, math.max(4.0, w - boxW - 4.0))
        .toDouble();
    var boxY = cy + bottomExtent + gap;
    if (boxY + boxH > h - 4.0) {
      boxY = cy - topExtent - gap - boxH;
    }
    boxY = boxY.clamp(4.0, math.max(4.0, h - boxH - 4.0)).toDouble();

    final radius = Radius.circular(math.max(4.0, fontSize * 0.3));
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxX, boxY, boxW, boxH),
      radius,
    );

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFFFFFFF).withValues(alpha: isSecondary ? 0.90 : 0.97)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = fillColor
        ..strokeWidth = math.max(1.5, minSide * 0.0028)
        ..style = PaintingStyle.stroke,
    );

    var cursorY = boxY + padY;
    if (mainTp != null) {
      final labelX = boxX + (boxW - mainTp.width) / 2.0;
      mainTp.paint(canvas, Offset(labelX, cursorY));
      cursorY += mainTp.height + lineGap;
    }
    if (subTp != null) {
      final subStartX = boxX + (boxW - subRowWidth) / 2.0;
      final iconTopY = cursorY + math.max(0.0, (subTp.height - elevIconSize) / 2.0);
      _drawElevationSymbol(
        canvas,
        subStartX,
        iconTopY,
        elevIconSize,
        const Color(0xFF334155),
      );
      subTp.paint(canvas, Offset(subStartX + elevIconW + elevGap, cursorY));
    }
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
    drawPlanMarkerOnCanvas(
      canvas,
      Size(w, h),
      marker.params,
      marker.label,
      subLabel: marker.subLabel,
      color: marker.color,
    );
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
