import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';
import '../platform/media_store.dart';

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
          final alpha = decoded.hasAlpha ? origA : (rawAlpha < 10 ? 0 : math.min(255, rawAlpha));

          if (alpha == 0) {
            rgba[offset] = 0;
            rgba[offset + 1] = 0;
            rgba[offset + 2] = 0;
            rgba[offset + 3] = 0;
          } else if (decoded.hasAlpha) {
            rgba[offset] = r;
            rgba[offset + 1] = g;
            rgba[offset + 2] = b;
            rgba[offset + 3] = alpha;
          } else {
            final a = alpha / 255.0;
            rgba[offset] =
                ((r - (1.0 - a) * 255.0) / a).round().clamp(0, 255);
            rgba[offset + 1] =
                ((g - (1.0 - a) * 255.0) / a).round().clamp(0, 255);
            rgba[offset + 2] =
                ((b - (1.0 - a) * 255.0) / a).round().clamp(0, 255);
            rgba[offset + 3] = alpha.clamp(0, 255);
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
    this.label = '',
    this.subLabel = '',
    this.color = PlanMarkerColor.blue,
    this.kind,
  });

  final CrosshairParams params;
  final String label;
  final String subLabel;
  final PlanMarkerColor color;
  final PlanMarkerKind? kind;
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
    this.activeColor = PlanMarkerColor.blue,
    this.activeKind,
  }) : super(repaint: CrosshairReticleCache.version);

  final List<PlanExistingMarker> existingMarkers;
  final CrosshairParams? activeParams;
  final String activeLabel;
  final String activeSubLabel;
  final PlanMarkerColor activeColor;
  final PlanMarkerKind? activeKind;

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
        kind: marker.resolvedKind,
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
        kind: activeKind,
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
        oldDelegate.activeColor != activeColor ||
        oldDelegate.activeKind != activeKind;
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

  const reticleRed = Color(0xFFDC2626);
  final circleR = reticleSize * 0.36;
  final armHalf = reticleSize * 0.18;
  final thickW = math.max(3.0, reticleSize * 0.044);
  final thinW = math.max(1.2, reticleSize * 0.008);
  final pinR = math.max(1.2, reticleSize * 0.009);

  canvas.save();
  canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
  canvas.translate(cx, cy);
  canvas.rotate(params.angleDeg * math.pi / 180.0);

  final thinPaint = Paint()
    ..color = reticleRed
    ..strokeWidth = thinW
    ..strokeCap = StrokeCap.butt
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;

  // Cerchio sottile esterno
  canvas.drawCircle(Offset.zero, circleR, thinPaint);

  // Assi tratto-punto estesi oltre il cerchio (orizzontale e verticale)
  final gap = math.max(2.0, reticleSize * 0.0156);
  final dashShort = math.max(1.2, reticleSize * 0.010);
  final dash1 = reticleSize * 0.055;
  final dash2 = reticleSize * 0.072;
  final dash3 = reticleSize * 0.064;
  var pos = armHalf + gap;
  for (final segLen in [dash1, dashShort, dash2, dashShort, dash3]) {
    final end = pos + segLen;
    canvas.drawLine(Offset(pos, 0), Offset(end, 0), thinPaint);
    canvas.drawLine(Offset(-pos, 0), Offset(-end, 0), thinPaint);
    canvas.drawLine(Offset(0, pos), Offset(0, end), thinPaint);
    canvas.drawLine(Offset(0, -pos), Offset(0, -end), thinPaint);
    pos = end + gap;
  }

  // Croce centrale spessa rossa con foro trasparente di collimazione al centro
  final crossBounds = Rect.fromCircle(
    center: Offset.zero,
    radius: armHalf + thickW,
  );
  canvas.saveLayer(crossBounds, Paint());
  final thickPaint = Paint()
    ..color = reticleRed
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  canvas.drawRect(
    Rect.fromCenter(
      center: Offset.zero,
      width: armHalf * 2.0,
      height: thickW,
    ),
    thickPaint,
  );
  canvas.drawRect(
    Rect.fromCenter(
      center: Offset.zero,
      width: thickW,
      height: armHalf * 2.0,
    ),
    thickPaint,
  );
  canvas.drawCircle(
    Offset.zero,
    pinR + math.max(0.7, thinW * 0.35),
    Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.92)
      ..strokeWidth = math.max(0.9, reticleSize * 0.0032)
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true,
  );
  canvas.drawCircle(
    Offset.zero,
    pinR,
    Paint()
      ..blendMode = BlendMode.clear
      ..isAntiAlias = true,
  );
  canvas.restore();

  canvas.restore();
}

void _drawDashedLine(
  Canvas canvas,
  Offset p1,
  Offset p2,
  double dashLen,
  double gapLen,
  Paint paint,
) {
  final dx = p2.dx - p1.dx;
  final dy = p2.dy - p1.dy;
  final dist = math.sqrt(dx * dx + dy * dy);
  if (dist <= 0) return;
  final ux = dx / dist;
  final uy = dy / dist;
  var pos = 0.0;
  while (pos < dist) {
    final endPos = math.min(pos + dashLen, dist);
    canvas.drawLine(
      Offset(p1.dx + ux * pos, p1.dy + uy * pos),
      Offset(p1.dx + ux * endPos, p1.dy + uy * endPos),
      paint,
    );
    pos += dashLen + gapLen;
  }
}

void _drawStationTriangleSymbol(
  Canvas canvas,
  double cx,
  double cy,
  double size,
  Color primaryColor,
) {
  final triR = size * 0.44;
  final topY = cy - triR;
  final baseY = cy + triR * 0.56;
  final halfBase = triR * 0.88;
  final armLength = size * 0.86;
  final centerCircleR = math.max(3.0, size * 0.145);
  final centerDotR = math.max(1.5, size * 0.055);
  final strokeW = math.max(1.8, size * 0.052);
  final dashW = math.max(1.0, size * 0.025);
  final dashLen = math.max(4.0, size * 0.14);
  final gapLen = math.max(2.5, size * 0.085);

  final haloDashPaint = Paint()
    ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.72)
    ..strokeWidth = dashW + 1.4
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  _drawDashedLine(
    canvas,
    Offset(cx, cy - armLength),
    Offset(cx, cy + armLength),
    dashLen,
    gapLen,
    haloDashPaint,
  );
  _drawDashedLine(
    canvas,
    Offset(cx - armLength, cy),
    Offset(cx + armLength, cy),
    dashLen,
    gapLen,
    haloDashPaint,
  );

  final redDashPaint = Paint()
    ..color = primaryColor.withValues(alpha: 0.78)
    ..strokeWidth = dashW
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  _drawDashedLine(
    canvas,
    Offset(cx, cy - armLength),
    Offset(cx, cy + armLength),
    dashLen,
    gapLen,
    redDashPaint,
  );
  _drawDashedLine(
    canvas,
    Offset(cx - armLength, cy),
    Offset(cx + armLength, cy),
    dashLen,
    gapLen,
    redDashPaint,
  );

  final triPath = Path()
    ..moveTo(cx, topY)
    ..lineTo(cx + halfBase, baseY)
    ..lineTo(cx - halfBase, baseY)
    ..close();

  canvas.drawPath(
    triPath,
    Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.52)
      ..style = PaintingStyle.fill,
  );
  canvas.drawPath(
    triPath,
    Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.85)
      ..strokeWidth = strokeW + 2.0
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke,
  );
  canvas.drawPath(
    triPath,
    Paint()
      ..color = primaryColor
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke,
  );

  final center = Offset(cx, cy);
  canvas.drawCircle(
    center,
    centerCircleR,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill,
  );
  canvas.drawCircle(
    center,
    centerCircleR,
    Paint()
      ..color = primaryColor
      ..strokeWidth = math.max(1.2, size * 0.036)
      ..style = PaintingStyle.stroke,
  );
  canvas.drawCircle(
    center,
    centerDotR,
    Paint()
      ..color = primaryColor
      ..style = PaintingStyle.fill,
  );
}

void _drawQuarterShadedTarget(
  Canvas canvas,
  double cx,
  double cy,
  double size,
  Color primaryColor,
) {
  final center = Offset(cx, cy);
  final radius = size * 0.36;
  final armLength = size * 0.72;
  final hairW = math.max(1.2, size * 0.032);
  final ringW = math.max(1.5, size * 0.042);

  final haloHairPaint = Paint()
    ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.8)
    ..strokeWidth = hairW + 1.6
    ..style = PaintingStyle.stroke;
  canvas.drawLine(
    Offset(cx, cy - armLength),
    Offset(cx, cy + armLength),
    haloHairPaint,
  );
  canvas.drawLine(
    Offset(cx - armLength, cy),
    Offset(cx + armLength, cy),
    haloHairPaint,
  );

  final hairPaint = Paint()
    ..color = primaryColor
    ..strokeWidth = hairW
    ..style = PaintingStyle.stroke;
  canvas.drawLine(
    Offset(cx, cy - armLength),
    Offset(cx, cy + armLength),
    hairPaint,
  );
  canvas.drawLine(
    Offset(cx - armLength, cy),
    Offset(cx + armLength, cy),
    hairPaint,
  );

  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill,
  );
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.85)
      ..strokeWidth = ringW + 1.6
      ..style = PaintingStyle.stroke,
  );

  final fillPaint = Paint()
    ..color = primaryColor
    ..style = PaintingStyle.fill;
  final rect = Rect.fromCircle(center: center, radius: radius);
  // Top-left quadrant (PI -> 3PI/2)
  canvas.drawArc(rect, math.pi, math.pi * 0.5, true, fillPaint);
  // Bottom-right quadrant (0 -> PI/2)
  canvas.drawArc(rect, 0, math.pi * 0.5, true, fillPaint);

  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..color = primaryColor
      ..strokeWidth = ringW
      ..style = PaintingStyle.stroke,
  );

  final innerR = math.max(2.2, radius * 0.2);
  canvas.drawCircle(
    center,
    innerR,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill,
  );
  canvas.drawCircle(
    center,
    innerR,
    Paint()
      ..color = primaryColor
      ..strokeWidth = math.max(1.2, size * 0.032)
      ..style = PaintingStyle.stroke,
  );
}

void _drawCadHaloText(
  Canvas canvas,
  String text,
  double x,
  double centerY, {
  required Color fillColor,
  required double fontSize,
  required FontWeight fontWeight,
  String? fontFamily,
  required double maxWidth,
  required double haloWidth,
  required bool alignRight,
}) {
  final haloTp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontFamily: fontFamily,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = haloWidth
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.94),
      ),
    ),
    maxLines: 1,
    ellipsis: '…',
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);

  final fillTp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontFamily: fontFamily,
        color: fillColor,
      ),
    ),
    maxLines: 1,
    ellipsis: '…',
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);

  final drawX = alignRight ? (x - fillTp.width) : x;
  final drawY = centerY - fillTp.height / 2.0;
  haloTp.paint(canvas, Offset(drawX, drawY));
  fillTp.paint(canvas, Offset(drawX, drawY));
}

void drawPlanMarkerOnCanvas(
  Canvas canvas,
  Size size,
  CrosshairParams params,
  String labelText, {
  String subLabel = '',
  bool isSecondary = false,
  PlanMarkerColor color = PlanMarkerColor.blue,
  PlanMarkerKind? kind,
}) {
  final w = size.width;
  final h = size.height;
  if (w <= 0 || h <= 0) return;

  final isStation = kind != null
      ? kind == PlanMarkerKind.station
      : color != PlanMarkerColor.blue;
  final fillColor =
      isStation ? const Color(0xFFDC2626) : const Color(0xFF2563EB);
  final labelColor = isStation
      ? (isSecondary ? const Color(0xFF7F1D1D) : const Color(0xFF111827))
      : (isSecondary ? const Color(0xFF1E3A8A) : const Color(0xFF111827));
  final subColor =
      isStation ? const Color(0xFF991B1B) : const Color(0xFF1D4ED8);

  if (isSecondary) {
    canvas.saveLayer(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.88),
    );
  } else {
    canvas.save();
  }

  final cx = (w * params.xPct) / 100.0;
  final cy = (h * params.yPct) / 100.0;
  final minSide = math.min(w, h);
  final double symbolSize =
      (minSide * 0.088 * params.scale).clamp(24.0, 96.0).toDouble();

  if (isStation) {
    _drawStationTriangleSymbol(canvas, cx, cy, symbolSize, fillColor);
  } else {
    _drawQuarterShadedTarget(canvas, cx, cy, symbolSize, fillColor);
  }

  final cleanLabel = labelText.trim();
  final rawSub = subLabel.trim();
  final cleanSub = rawSub.replaceFirst(
    RegExp(r'^q\s*=\s*', caseSensitive: false),
    '',
  );

  if (cleanLabel.isNotEmpty || cleanSub.isNotEmpty) {
    final mainFontSize = (symbolSize * 0.4).clamp(11.0, 28.0).toDouble();
    final subFontSize = (symbolSize * 0.3).clamp(9.0, 22.0).toDouble();
    final haloW = math.max(3.0, (mainFontSize * 0.28).roundToDouble());
    final maxTextW = math.max(70.0, w * 0.35);

    double mainW = 0.0;
    if (cleanLabel.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: cleanLabel,
          style: TextStyle(
            fontSize: mainFontSize,
            fontWeight: FontWeight.w700,
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxTextW);
      mainW = math.min(maxTextW, tp.width);
    }

    double subW = 0.0;
    if (cleanSub.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: cleanSub,
          style: TextStyle(
            fontSize: subFontSize,
            fontWeight: FontWeight.w600,
            fontFamily: 'JetBrainsMono',
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxTextW);
      subW = math.min(maxTextW, tp.width);
    }

    final neededW = math.max(mainW, subW);
    final sideOffset = symbolSize * (isStation ? 0.52 : 0.46);
    final placeLeft = cx + sideOffset + neededW + 6.0 > w &&
        cx - sideOffset - neededW - 6.0 >= 4.0;
    final textX = placeLeft ? cx - sideOffset : cx + sideOffset;

    if (cleanLabel.isNotEmpty) {
      final labelY = (cy - symbolSize * (isStation ? 0.42 : 0.46))
          .clamp(mainFontSize * 0.65, h - mainFontSize * 0.65)
          .toDouble();
      _drawCadHaloText(
        canvas,
        cleanLabel,
        textX,
        labelY,
        fillColor: labelColor,
        fontSize: mainFontSize,
        fontWeight: FontWeight.w700,
        maxWidth: maxTextW,
        haloWidth: haloW,
        alignRight: placeLeft,
      );
    }

    if (cleanSub.isNotEmpty) {
      final subY = (cy + symbolSize * 0.48)
          .clamp(subFontSize * 0.65, h - subFontSize * 0.65)
          .toDouble();
      _drawCadHaloText(
        canvas,
        cleanSub,
        textX,
        subY,
        fillColor: subColor,
        fontSize: subFontSize,
        fontWeight: FontWeight.w600,
        fontFamily: 'JetBrainsMono',
        maxWidth: maxTextW,
        haloWidth: math.max(2.5, haloW * 0.85),
        alignRight: placeLeft,
      );
    }
  }

  canvas.restore();
}

Future<Uint8List?> renderBurnedCrosshairJpeg(
  String rawImagePath,
  CrosshairParams params, {
  int quality = 88,
}) async {
  final bytes = await readMediaBytes(rawImagePath);
  if (bytes == null || bytes.isEmpty) return null;

  await CrosshairReticleCache.ensureLoaded();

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
  final bytes = await readMediaBytes(planImagePath);
  if (bytes == null || bytes.isEmpty) return null;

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
      kind: marker.kind,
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
