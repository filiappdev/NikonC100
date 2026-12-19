import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/survey_models.dart';

class TotalStationOcrResult {
  const TotalStationOcrResult({
    this.ha = '',
    this.hd = '',
    this.vd = '',
  });

  final String ha;
  final String hd;
  final String vd;

  bool get isEmpty => ha.isEmpty && hd.isEmpty && vd.isEmpty;
}

// Standard HD44780 / KS0066 5x7 dot-matrix LCD glyphs used on the Nikon C-100 display
const Map<String, List<String>> _hd44780Glyphs = {
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11111', '00010', '00100', '00010', '00001', '10001', '01110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  'V': ['10001', '10001', '10001', '10001', '10001', '01010', '00100'],
  'D': ['11110', '10001', '10001', '10001', '10001', '10001', '11110'],
  'H': ['10001', '10001', '10001', '11111', '10001', '10001', '10001'],
  'A': ['01110', '10001', '10001', '10001', '11111', '10001', '10001'],
  'G': ['01110', '10001', '10000', '10111', '10001', '10001', '01111'],
  'm': ['00000', '00000', '11010', '10101', '10101', '10001', '10001'],
  ':': ['00000', '01100', '01100', '00000', '01100', '01100', '00000'],
};

class _BinaryLcdImage {
  const _BinaryLcdImage(this.width, this.height, this.bin);
  final int width;
  final int height;
  /// 1 = dark LCD dot, 0 = light background
  final Uint8List bin;
}

class _GlyphMatch {
  const _GlyphMatch(this.ch, this.score);
  final String ch;
  final double score;
}

class _DotMatrixResult {
  const _DotMatrixResult(this.reading, this.confidence, this.matchedLabels);
  final TotalStationOcrResult reading;
  final double confidence;
  final int matchedLabels;
}

class DistoOcrProcessor {
  TextRecognizer? _recognizer;

  TextRecognizer get recognizer =>
      _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

  Future<TotalStationOcrResult> extractTotalStationReading(
    String imagePath,
    DistoModel model,
  ) async {
    _ScreenBands? bands;
    _PreprocessResult? prepAdaptive;
    _PreprocessResult? prepContrast;
    _PreprocessResult? prepBinary;
    final passes = <_ParsedPass>[];

    try {
      final file = File(imagePath);
      if (!await file.exists()) return const TotalStationOcrResult();
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      final oriented = decoded != null ? img.bakeOrientation(decoded) : null;

      // Fast offline primary path: exact Nikon C-100 HD44780 5x7 dot-matrix reader
      // Immune to uneven flash glare and slashed-zero ('0' vs '8') OCR errors.
      TotalStationOcrResult? dotMatrixHit;
      if (oriented != null) {
        dotMatrixHit = _tryNikonDotMatrix(oriented);
        if (dotMatrixHit != null &&
            dotMatrixHit.vd.isNotEmpty &&
            dotMatrixHit.ha.isNotEmpty &&
            dotMatrixHit.hd.isNotEmpty) {
          return dotMatrixHit;
        }
        if (dotMatrixHit != null && !dotMatrixHit.isEmpty) {
          passes.add(_ParsedPass(dotMatrixHit, 8.0));
        }
      }

      // Pass 1 (ML Kit): Local adaptive mean binarized image with 1px dot closing
      if (oriented != null) {
        prepAdaptive = await _writeAdaptivePreprocessed(oriented);
        if (prepAdaptive != null) {
          final res = await recognizer
              .processImage(InputImage.fromFilePath(prepAdaptive.path));
          final parsed = _parseRecognized(res);
          passes.add(parsed);
          if (parsed.reading.vd.contains('.') &&
              parsed.reading.ha.isNotEmpty &&
              parsed.reading.hd.contains('.') &&
              parsed.score >= 10) {
            return parsed.reading;
          }
        }
      }

      // Pass 2 (ML Kit): 3-band targeted geometric ROI (VD row 1, HA row 2, HD row 3)
      // Row 4 (MSR 1/5 BAT) is strictly excluded. White padding preserves decimal '.'.
      if (oriented != null) {
        bands = await _cropScreenBands(oriented);
        if (bands != null) {
          final vdRes = bands.vdPath != null
              ? await recognizer
                  .processImage(InputImage.fromFilePath(bands.vdPath!))
              : null;
          final haRes = bands.haPath != null
              ? await recognizer
                  .processImage(InputImage.fromFilePath(bands.haPath!))
              : null;
          final hdRes = bands.hdPath != null
              ? await recognizer
                  .processImage(InputImage.fromFilePath(bands.hdPath!))
              : null;

          final vdStr = vdRes != null
              ? _extractSingleDistance(vdRes, allowNegative: true)
              : '';
          final haStr = haRes != null ? _extractSingleAngle(haRes) : '';
          final hdStr = hdRes != null
              ? _extractSingleDistance(hdRes, allowNegative: false)
              : '';

          if (vdStr.isNotEmpty && haStr.isNotEmpty && hdStr.isNotEmpty) {
            return TotalStationOcrResult(vd: vdStr, ha: haStr, hd: hdStr);
          }

          if (vdStr.isNotEmpty || haStr.isNotEmpty || hdStr.isNotEmpty) {
            var bandScore = 0.0;
            if (vdStr.isNotEmpty) bandScore += vdStr.contains('.') ? 4.0 : 2.0;
            if (haStr.isNotEmpty) bandScore += 4.0;
            if (hdStr.isNotEmpty) bandScore += hdStr.contains('.') ? 4.0 : 2.0;
            passes.add(
              _ParsedPass(
                TotalStationOcrResult(vd: vdStr, ha: haStr, hd: hdStr),
                bandScore,
              ),
            );
          }
        }
      }

      // Pass 3 (ML Kit): Upscaled grayscale contrast
      prepContrast =
          await _preprocessForScreen(imagePath, model, binary: false);
      if (prepContrast != null) {
        final res = await recognizer
            .processImage(InputImage.fromFilePath(prepContrast.path));
        final parsed = _parseRecognized(res);
        passes.add(parsed);
        if (parsed.reading.vd.contains('.') &&
            parsed.reading.ha.isNotEmpty &&
            parsed.reading.hd.contains('.') &&
            parsed.score >= 10) {
          return parsed.reading;
        }
      }

      // Pass 4 (ML Kit): Original image
      final origRes =
          await recognizer.processImage(InputImage.fromFilePath(imagePath));
      final origParsed = _parseRecognized(origRes);
      passes.add(origParsed);
      if (origParsed.reading.vd.contains('.') &&
          origParsed.reading.ha.isNotEmpty &&
          origParsed.reading.hd.contains('.') &&
          origParsed.score >= 10) {
        return origParsed.reading;
      }

      // Pass 5 (ML Kit): Otsu binary
      prepBinary = await _preprocessForScreen(imagePath, model, binary: true);
      if (prepBinary != null) {
        final binRes = await recognizer
            .processImage(InputImage.fromFilePath(prepBinary.path));
        passes.add(_parseRecognized(binRes));
      }

      passes.sort((a, b) => b.score.compareTo(a.score));
      final best = passes.isNotEmpty
          ? passes.first.reading
          : const TotalStationOcrResult();

      String firstNonEmpty(String Function(TotalStationOcrResult r) pick) {
        final primary = pick(best);
        if (primary.isNotEmpty) return primary;
        for (final p in passes) {
          final v = pick(p.reading);
          if (v.isNotEmpty) return v;
        }
        return '';
      }

      return TotalStationOcrResult(
        vd: firstNonEmpty((r) => r.vd),
        ha: firstNonEmpty((r) => r.ha),
        hd: firstNonEmpty((r) => r.hd),
      );
    } finally {
      for (final pItem in [prepAdaptive, prepContrast, prepBinary]) {
        if (pItem != null) {
          try {
            await File(pItem.path).delete();
          } catch (_) {}
        }
      }
      if (bands != null) {
        for (final bp in [bands.vdPath, bands.haPath, bands.hdPath]) {
          if (bp != null) {
            try {
              await File(bp).delete();
            } catch (_) {}
          }
        }
      }
    }
  }

  /// Local adaptive mean thresholding using an integral image.
  /// Completely immune to uneven flash glare across the Nikon C-100 LCD.
  _BinaryLcdImage _buildAdaptiveBinaryFromRegion(
    img.Image src,
    int rx,
    int ry,
    int rw,
    int rh, {
    double ratio = 0.87,
    int targetW = 960,
  }) {
    final safeX = rx.clamp(0, math.max(0, src.width - 1)).toInt();
    final safeY = ry.clamp(0, math.max(0, src.height - 1)).toInt();
    final safeW = rw.clamp(1, src.width - safeX).toInt();
    final safeH = rh.clamp(1, src.height - safeY).toInt();

    final cropped = (safeX == 0 &&
            safeY == 0 &&
            safeW == src.width &&
            safeH == src.height)
        ? src
        : img.copyCrop(src, x: safeX, y: safeY, width: safeW, height: safeH);

    final scale = targetW / math.max(1, safeW);
    final width = math.max(64, (safeW * scale).round());
    final height = math.max(32, (safeH * scale).round());

    final resized = (cropped.width == width && cropped.height == height)
        ? cropped
        : img.copyResize(
            cropped,
            width: width,
            height: height,
            interpolation: img.Interpolation.linear,
          );

    final gray = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      final rowOff = y * width;
      for (var x = 0; x < width; x++) {
        final px = resized.getPixel(x, y);
        gray[rowOff + x] =
            (0.299 * px.r + 0.587 * px.g + 0.114 * px.b).round().clamp(0, 255);
      }
    }

    final stride = width + 1;
    final integral = Float64List(stride * (height + 1));
    for (var y = 0; y < height; y++) {
      var rowSum = 0.0;
      final rowOff = (y + 1) * stride;
      final prevOff = y * stride;
      final gOff = y * width;
      for (var x = 0; x < width; x++) {
        rowSum += gray[gOff + x];
        integral[rowOff + x + 1] = integral[prevOff + x + 1] + rowSum;
      }
    }

    final radius = math.max(12, (math.min(width, height) * 0.05).round());
    final raw = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(height - 1, y + radius);
      final r0 = y0 * stride;
      final r1 = (y1 + 1) * stride;
      for (var x = 0; x < width; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(width - 1, x + radius);
        final area = (x1 - x0 + 1) * (y1 - y0 + 1);
        final sum = integral[r1 + x1 + 1] -
            integral[r0 + x1 + 1] -
            integral[r1 + x0] +
            integral[r0 + x0];
        if (gray[y * width + x] < (sum / area) * ratio) {
          raw[y * width + x] = 1;
        }
      }
    }

    // Filter isolated 1px dust specks while keeping all 2x2 LCD dots intact
    final bin = Uint8List(width * height);
    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        final idx = y * width + x;
        if (raw[idx] == 0) continue;
        var nb = 0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            if (raw[(y + dy) * width + (x + dx)] != 0) nb++;
          }
        }
        if (nb >= 3) bin[idx] = 1;
      }
    }

    return _BinaryLcdImage(width, height, bin);
  }

  List<List<int>> _findLcdRowBands(_BinaryLcdImage lcd) {
    final w = lcd.width;
    final h = lcd.height;
    final bin = lcd.bin;
    final x0 = (w * 0.06).round();
    final x1 = (w * 0.94).round();
    // Strictly restrict to top 3 rows (VD, HA, HD) and exclude Row 4 (MSR 1/5 BAT)
    final yStart = (h * 0.08).round();
    final yEnd = (h * 0.74).round();

    final rowSums = Int32List(h);
    for (var y = yStart; y < yEnd; y++) {
      var s = 0;
      final off = y * w;
      for (var x = x0; x < x1; x++) {
        s += bin[off + x];
      }
      rowSums[y] = s;
    }

    final thresh = math.max(12, ((x1 - x0) * 0.025).round());
    final bands = <List<int>>[];
    var inBand = false;
    var bStart = 0;
    var gap = 0;

    for (var y = yStart; y < yEnd; y++) {
      if (rowSums[y] >= thresh) {
        if (!inBand) {
          inBand = true;
          bStart = y;
        }
        gap = 0;
      } else if (inBand) {
        gap++;
        if (gap > 6) {
          final bEnd = y - gap;
          if (bEnd - bStart >= h * 0.08) {
            bands.add([bStart, bEnd + 1]);
          }
          inBand = false;
        }
      }
    }
    if (inBand) {
      final bEnd = yEnd - gap - 1;
      if (bEnd - bStart >= h * 0.08) {
        bands.add([bStart, bEnd + 1]);
      }
    }

    return bands;
  }

  List<List<int>> _findCharSpansInBand(
    _BinaryLcdImage lcd,
    int ry0,
    int ry1,
    int x0,
    int x1,
  ) {
    final w = lcd.width;
    final bin = lcd.bin;
    final ch = ry1 - ry0;
    final colSums = Int32List(x1 - x0);
    for (var x = x0; x < x1; x++) {
      var s = 0;
      for (var y = ry0; y < ry1; y++) {
        s += bin[y * w + x];
      }
      colSums[x - x0] = s;
    }

    final maxGap = math.max(2, (ch * 0.055).round());
    final minW = math.max(5, (ch * 0.14).round());
    final spans = <List<int>>[];
    var inSpan = false;
    var start = 0;
    var gap = 0;

    for (var i = 0; i < colSums.length; i++) {
      if (colSums[i] >= 3) {
        if (!inSpan) {
          inSpan = true;
          start = i;
        }
        gap = 0;
      } else if (inSpan) {
        gap++;
        if (gap > maxGap) {
          final end = i - gap;
          if (end - start + 1 >= minW) {
            spans.add([x0 + start, x0 + end + 1]);
          }
          inSpan = false;
        }
      }
    }
    if (inSpan) {
      final end = colSums.length - gap - 1;
      if (end - start + 1 >= minW) {
        spans.add([x0 + start, x0 + end + 1]);
      }
    }
    return spans;
  }

  _GlyphMatch _matchDotMatrixGlyph(
    _BinaryLcdImage lcd,
    int cx0,
    int cx1,
    int ry0,
    int ry1,
    String allowed,
  ) {
    final w = lcd.width;
    final bin = lcd.bin;
    final cw = cx1 - cx0;
    final ch = ry1 - ry0;

    var iy0 = ry1;
    var iy1 = ry0;
    var ink = 0;
    var bottomInk = 0;
    var midInk = 0;
    final bottomCut = ry0 + ch * 0.55;
    final midTop = ry0 + ch * 0.25;
    final midBot = ry0 + ch * 0.78;
    for (var y = ry0; y < ry1; y++) {
      for (var x = cx0; x < cx1; x++) {
        if (bin[y * w + x] != 0) {
          ink++;
          if (y >= bottomCut) bottomInk++;
          if (y >= midTop && y <= midBot) midInk++;
          if (y < iy0) iy0 = y;
          if (y > iy1) iy1 = y;
        }
      }
    }

    final ih = iy1 - iy0 + 1;
    if (ink < math.max(12, ch * 0.3)) {
      return const _GlyphMatch('', -1);
    }

    final relTop = (iy0 - ry0) / math.max(1, ch);
    final relBottom = (iy1 - ry0) / math.max(1, ch);

    // Solid dot '.' sits on the bottom baseline (immune to stray top specks)
    if (allowed.contains('.') &&
        cw <= ch * 0.48 &&
        ink <= ch * ch * 0.16 &&
        ((ih <= ch * 0.44 && relTop >= 0.46) || bottomInk >= ink * 0.85)) {
      return const _GlyphMatch('.', 0.99);
    }

    // Minus sign '-' sits vertically centered across the 5x7 cell
    if (allowed.contains('-') &&
        cw >= ch * 0.32 &&
        ink <= ch * ch * 0.22 &&
        ((ih <= ch * 0.28 && relTop >= 0.24 && relBottom <= 0.78) ||
            midInk >= ink * 0.9)) {
      return const _GlyphMatch('-', 0.99);
    }

    Float32List sampleGrid(int yStart, int yEnd) {
      final g = Float32List(35);
      final cellW = cw / 5.0;
      final cellH = (yEnd - yStart) / 7.0;
      for (var r = 0; r < 7; r++) {
        for (var c = 0; c < 5; c++) {
          var on = 0;
          var tot = 0;
          final px0 = (cx0 + c * cellW).floor();
          final px1 = math.max(px0 + 1, (cx0 + (c + 1) * cellW).floor());
          final py0 = (yStart + r * cellH).floor();
          final py1 = math.max(py0 + 1, (yStart + (r + 1) * cellH).floor());
          for (var py = py0; py < py1; py++) {
            final rowOff = py * w;
            for (var px = px0; px < px1; px++) {
              tot++;
              if (bin[rowOff + px] != 0) on++;
            }
          }
          g[r * 5 + c] = tot > 0 ? on / tot : 0.0;
        }
      }
      return g;
    }

    final gTight = sampleGrid(iy0, iy1 + 1);
    final gFull = sampleGrid(ry0, ry1);

    var bestCh = '';
    var bestScore = -1.0;
    for (var i = 0; i < allowed.length; i++) {
      final key = allowed[i];
      final pat = _hd44780Glyphs[key];
      if (pat == null) continue;
      final g = (key == 'm' || key == ':') ? gFull : gTight;
      var dot = 0.0;
      var normG = 0.0;
      var normP = 0.0;
      for (var r = 0; r < 7; r++) {
        for (var c = 0; c < 5; c++) {
          final pVal = pat[r][c] == '1' ? 1.0 : 0.0;
          final v = g[r * 5 + c];
          dot += v * pVal;
          normG += v * v;
          normP += pVal * pVal;
        }
      }
      final score = dot / math.sqrt(math.max(1e-6, normG * normP));
      if (score > bestScore) {
        bestScore = score;
        bestCh = key;
      }
    }

    return _GlyphMatch(bestCh, bestScore);
  }

  _DotMatrixResult? _tryReadNikonDotMatrixRegion(
    img.Image src,
    int rx,
    int ry,
    int rw,
    int rh,
  ) {
    if (rw < 120 || rh < 50) return null;
    final lcd = _buildAdaptiveBinaryFromRegion(src, rx, ry, rw, rh);
    final rows = _findLcdRowBands(lcd);
    if (rows.length < 3) return null;

    final w = lcd.width;
    final sx0 = (w * 0.06).round();
    final sx1 = (w * 0.94).round();

    var vd = '';
    var ha = '';
    var hd = '';
    var matchedLabels = 0;
    var scoreSum = 0.0;
    var scoredRows = 0;

    // Strictly process top 3 rows: 1ª = VD (m), 2ª = HA (G), 3ª = HD (m). Row 4 (MSR) excluded.
    for (var i = 0; i < 3; i++) {
      final ry0 = rows[i][0];
      final ry1 = rows[i][1];
      final spans = _findCharSpansInBand(lcd, ry0, ry1, sx0, sx1);
      if (spans.length < 3) continue;

      final labelChars = spans
          .where((s) => s[1] <= w * 0.22)
          .map((s) => _matchDotMatrixGlyph(lcd, s[0], s[1], ry0, ry1, 'VDHA:'))
          .where((m) => m.score >= 0.6)
          .map((m) => m.ch)
          .join('');

      final isVdLabel = RegExp(r'^V?D', caseSensitive: false).hasMatch(labelChars);
      final isHaLabel = RegExp(r'^H?A', caseSensitive: false).hasMatch(labelChars);
      final isHdLabel = RegExp(r'^H?D', caseSensitive: false).hasMatch(labelChars);

      // Inspect right unit (column 15, >= 85% width) and exclude only the matched unit span
      // so full 16-char values (-1250.450, 399.9998, 9999.999) never lose their last digit.
      final lastSpan = spans.last;
      final hasRightUnit = lastSpan[0] >= w * 0.85;
      final unitChar = hasRightUnit
          ? _matchDotMatrixGlyph(lcd, lastSpan[0], lastSpan[1], ry0, ry1, 'mG')
          : const _GlyphMatch('', 0);
      final unitSpan =
          (hasRightUnit && unitChar.score >= 0.45) ? lastSpan : null;

      final numMatches = spans
          .where((s) => s[0] > w * 0.22 && !identical(s, unitSpan) && s[1] < w * 0.9)
          .map((s) =>
              _matchDotMatrixGlyph(lcd, s[0], s[1], ry0, ry1, '0123456789.-'))
          .where((m) => m.ch.isNotEmpty && m.score >= 0.72)
          .toList();

      final rawNum = numMatches.map((m) => m.ch).join('');
      if (rawNum.isEmpty) continue;

      final avgRowScore =
          numMatches.fold<double>(0.0, (acc, m) => acc + m.score) /
              numMatches.length;

      if (i == 0) {
        final normalized = _normalizeDistanceValue(rawNum, allowNegative: true);
        if (normalized != null) {
          vd = normalized;
          if (isVdLabel) matchedLabels++;
          scoreSum += avgRowScore;
          scoredRows++;
        }
      } else if (i == 1) {
        final angle = _normalizeAngleValue(
          '$rawNum${unitChar.ch == 'G' ? ' G' : ''}',
        );
        if (angle != null && angle.isNotEmpty) {
          ha = angle;
          if (isHaLabel || unitChar.ch == 'G') matchedLabels++;
          scoreSum += avgRowScore;
          scoredRows++;
        }
      } else if (i == 2) {
        final normalized =
            _normalizeDistanceValue(rawNum, allowNegative: false);
        if (normalized != null) {
          hd = normalized;
          if (isHdLabel) matchedLabels++;
          scoreSum += avgRowScore;
          scoredRows++;
        }
      }
    }

    if (scoredRows == 0) return null;
    return _DotMatrixResult(
      TotalStationOcrResult(vd: vd, ha: ha, hd: hd),
      scoreSum / scoredRows,
      matchedLabels,
    );
  }

  TotalStationOcrResult? _tryNikonDotMatrix(img.Image src) {
    final sw = math.max(1, src.width);
    final sh = math.max(1, src.height);

    final candidates = <List<int>>[
      [0, 0, sw, sh],
    ];

    if (sh >= sw) {
      candidates.addAll([
        [
          (sw * 0.14).round(),
          (sh * 0.36).round(),
          (sw * 0.56).round(),
          (sh * 0.19).round(),
        ],
        [
          (sw * 0.12).round(),
          (sh * 0.34).round(),
          (sw * 0.72).round(),
          (sh * 0.24).round(),
        ],
        [
          (sw * 0.10).round(),
          (sh * 0.30).round(),
          (sw * 0.80).round(),
          (sh * 0.36).round(),
        ],
      ]);
    } else {
      candidates.add([
        (sw * 0.12).round(),
        (sh * 0.18).round(),
        (sw * 0.76).round(),
        (sh * 0.64).round(),
      ]);
    }

    _DotMatrixResult? best;
    for (final c in candidates) {
      final res = _tryReadNikonDotMatrixRegion(src, c[0], c[1], c[2], c[3]);
      if (res == null) continue;

      final complete = res.reading.vd.contains('.') &&
          res.reading.ha.isNotEmpty &&
          res.reading.hd.contains('.');

      if (complete && res.matchedLabels >= 2 && res.confidence >= 0.85) {
        return res.reading;
      }

      if (best == null ||
          res.matchedLabels > best.matchedLabels ||
          (res.matchedLabels == best.matchedLabels &&
              res.confidence > best.confidence)) {
        best = res;
      }
    }

    if (best != null &&
        best.matchedLabels >= 2 &&
        best.confidence >= 0.82 &&
        !best.reading.isEmpty) {
      return best.reading;
    }
    return null;
  }

  img.Image _renderAdaptiveDilatedImage(_BinaryLcdImage lcd, {int pad = 28}) {
    final out = img.Image(width: lcd.width + pad * 2, height: lcd.height + pad * 2);
    img.fill(out, color: img.ColorRgb8(255, 255, 255));
    for (var y = 0; y < lcd.height; y++) {
      for (var x = 0; x < lcd.width; x++) {
        final idx = y * lcd.width + x;
        var black = lcd.bin[idx] == 1;
        if (!black && x > 0 && x < lcd.width - 1 && y > 0 && y < lcd.height - 1) {
          black = lcd.bin[idx - 1] == 1 ||
              lcd.bin[idx + 1] == 1 ||
              lcd.bin[idx - lcd.width] == 1 ||
              lcd.bin[idx + lcd.width] == 1;
        }
        if (black) {
          out.setPixelRgb(x + pad, y + pad, 0, 0, 0);
        }
      }
    }
    return out;
  }

  Future<_PreprocessResult?> _writeAdaptivePreprocessed(img.Image oriented) async {
    try {
      final lcd = _buildAdaptiveBinaryFromRegion(
        oriented,
        0,
        0,
        oriented.width,
        oriented.height,
        ratio: 0.87,
        targetW: 960,
      );
      final outImg = _renderAdaptiveDilatedImage(lcd, pad: 28);
      final tmpDir = await getTemporaryDirectory();
      final outPath = p.join(
        tmpDir.path,
        'disto_prep_adp_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await File(outPath).writeAsBytes(img.encodePng(outImg));
      return _PreprocessResult(outPath);
    } catch (_) {
      return null;
    }
  }

  Future<_PreprocessResult?> _preprocessForScreen(
    String srcPath,
    DistoModel model, {
    required bool binary,
  }) async {
    try {
      final file = File(srcPath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      var processed = img.bakeOrientation(decoded);
      final srcW = math.max(1, processed.width);
      final srcH = math.max(1, processed.height);

      const minTargetW = 800;
      const minTargetH = 420;
      const maxDim = 1600;
      var scale = 1.0;
      if (srcW < minTargetW || srcH < minTargetH) {
        scale = math.min(
          4.5,
          math.max(minTargetW / srcW, minTargetH / srcH),
        );
      } else if (math.max(srcW, srcH) > maxDim) {
        scale = maxDim / math.max(srcW, srcH);
      }

      if ((scale - 1.0).abs() > 0.05) {
        processed = img.copyResize(
          processed,
          width: math.max(1, (srcW * scale).round()),
          height: math.max(1, (srcH * scale).round()),
          interpolation: img.Interpolation.cubic,
        );
      }

      processed = img.grayscale(processed);

      if (!binary) {
        final contrast = model == DistoModel.classic ? 1.45 : 1.3;
        processed = img.adjustColor(processed, contrast: contrast);
      } else {
        final w = processed.width;
        final h = processed.height;
        final total = w * h;
        final hist = List<int>.filled(256, 0);
        final lumValues = List<int>.filled(total, 0);

        var idx = 0;
        var sum = 0;
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final lum = processed.getPixel(x, y).r.toInt().clamp(0, 255);
            lumValues[idx++] = lum;
            hist[lum]++;
            sum += lum;
          }
        }

        var sumB = 0;
        var wB = 0;
        var maxVar = -1.0;
        var threshold = 128;

        for (var t = 0; t < 256; t++) {
          wB += hist[t];
          if (wB == 0) continue;
          final wF = total - wB;
          if (wF == 0) break;

          sumB += t * hist[t];
          final mB = sumB / wB;
          final mF = (sum - sumB) / wF;
          final betweenVar = wB * wF * (mB - mF) * (mB - mF);
          if (betweenVar > maxVar) {
            maxVar = betweenVar;
            threshold = t;
          }
        }

        var darkCount = 0;
        for (final lum in lumValues) {
          if (lum < threshold) darkCount++;
        }
        final invert = darkCount > total * 0.55;

        idx = 0;
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final isDark = lumValues[idx++] < threshold;
            final black = invert ? !isDark : isDark;
            final v = black ? 0 : 255;
            processed.setPixelRgba(x, y, v, v, v, 255);
          }
        }
      }

      final tmpDir = await getTemporaryDirectory();
      final tag = binary ? 'bin' : 'ctr';
      final outPath = p.join(
        tmpDir.path,
        'disto_prep_${tag}_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      await File(outPath).writeAsBytes(img.encodeJpg(processed, quality: 92));
      return _PreprocessResult(outPath);
    } catch (_) {
      return null;
    }
  }

  /// Crops horizontal bands for Rows 1-3 (VD, HA, HD) with generous bottom margin
  /// so the decimal point '.' is never clipped, strictly excluding Row 4 (MSR).
  Future<_ScreenBands?> _cropScreenBands(img.Image oriented) async {
    try {
      final w = oriented.width;
      final h = oriented.height;
      if (w <= 100 || h <= 60) return null;

      final tmpDir = await getTemporaryDirectory();
      final stamp = DateTime.now().microsecondsSinceEpoch;

      Future<String> writeBand(double topPct, double bottomPct, String tag) async {
        final cropY = (h * topPct).floor().clamp(0, math.max(0, h - 1)).toInt();
        final cropH = ((h * (bottomPct - topPct)).ceil()).clamp(1, h - cropY).toInt();
        final lcd = _buildAdaptiveBinaryFromRegion(
          oriented,
          0,
          cropY,
          w,
          cropH,
          ratio: 0.87,
          targetW: 920,
        );
        final rendered = _renderAdaptiveDilatedImage(lcd, pad: 24);
        final f = File(p.join(tmpDir.path, 'band_${tag}_$stamp.png'));
        await f.writeAsBytes(img.encodePng(rendered));
        return f.path;
      }

      final vdPath = await writeBand(0.06, 0.34, 'vd');
      final haPath = await writeBand(0.28, 0.55, 'ha');
      final hdPath = await writeBand(0.49, 0.76, 'hd');

      return _ScreenBands(vdPath, haPath, hdPath);
    } catch (_) {
      return null;
    }
  }

  String _extractSingleDistance(
    RecognizedText res, {
    required bool allowNegative,
  }) {
    for (final block in res.blocks) {
      for (final line in block.lines) {
        final parsed = _normalizeDistanceValue(
          line.text,
          allowNegative: allowNegative,
        );
        if (parsed != null && parsed.isNotEmpty) {
          return parsed;
        }
      }
    }
    return '';
  }

  String _extractSingleAngle(RecognizedText res) {
    for (final block in res.blocks) {
      for (final line in block.lines) {
        final parsed = _normalizeAngleValue(line.text);
        if (parsed != null && parsed.isNotEmpty) {
          return parsed;
        }
      }
    }
    return '';
  }

  _ParsedPass _parseRecognized(RecognizedText recognized) {
    final rawLines = <_OcrLineBox>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        final t = line.text.trim();
        if (t.isNotEmpty) {
          rawLines.add(_OcrLineBox(t, line.boundingBox.center.dy));
        }
      }
    }
    rawLines.sort((a, b) => a.centerY.compareTo(b.centerY));

    var orderedTexts = rawLines.map((l) => l.text).toList();
    if (orderedTexts.isEmpty && recognized.text.trim().isNotEmpty) {
      orderedTexts = recognized.text
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final expandedLines = <String>[];
    for (final line in orderedTexts) {
      final parts = line
          .split(RegExp(r'(?=(?:VD|HA|HD|UD)\s*[:;])', caseSensitive: false))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty);
      expandedLines.addAll(parts);
    }

    // Strictly exclude Row 4 (MSR 1/5 BAT status bar)
    final dataLines = expandedLines
        .where((l) => !RegExp(r'(?:MSR|BAT|\b1\/5\b)', caseSensitive: false)
            .hasMatch(l.trim()))
        .toList();

    var vd = '';
    var ha = '';
    var hd = '';
    var score = 0.0;
    final consumed = <int>{};

    // Pass A: Match explicit labels (1ª riga VD, 2ª riga HA, 3ª riga HD)
    for (var i = 0; i < dataLines.length; i++) {
      final line = dataLines[i];

      final vdMatch = RegExp(
        r'^(?:V\s*[DO0]|U\s*[DO0]|Y\s*[DO0]|7\s*[DO0]|1\s*D)\s*[:;.\-]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (vdMatch != null && vd.isEmpty) {
        final parsed = _normalizeDistanceValue(
          vdMatch.group(1)!,
          allowNegative: true,
        );
        if (parsed != null) {
          vd = parsed;
          score += parsed.contains('.') ? 4.0 : 2.0;
          consumed.add(i);
          continue;
        }
      }

      final haMatch = RegExp(
        r'^(?:H\s*[A4]|4\s*A|N\s*A|11\s*A)\s*[:;.\-]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (haMatch != null && ha.isEmpty) {
        final parsed = _normalizeAngleValue(haMatch.group(1)!);
        if (parsed != null) {
          ha = parsed;
          score += 4.0;
          consumed.add(i);
          continue;
        }
      }

      final hdMatch = RegExp(
        r'^(?:H\s*[DO0]|4\s*[DO0]|M\s*[DO0]|N\s*[DO0])\s*[:;.\-]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (hdMatch != null && hd.isEmpty) {
        final parsed = _normalizeDistanceValue(
          hdMatch.group(1)!,
          allowNegative: false,
        );
        if (parsed != null) {
          hd = parsed;
          score += parsed.contains('.') ? 4.0 : 2.0;
          consumed.add(i);
          continue;
        }
      }
    }

    // Pass B: Strict top-to-bottom Nikon C-100 positional order:
    // 1ª riga = VD (m) · 2ª riga = HA (G) · 3ª riga = HD (m)
    if (vd.isEmpty || ha.isEmpty || hd.isEmpty) {
      if (ha.isEmpty) {
        for (var i = 0; i < dataLines.length; i++) {
          if (consumed.contains(i)) continue;
          final hasUnit =
              RegExp(r'\bG\b|°', caseSensitive: false).hasMatch(dataLines[i]);
          if (hasUnit || (dataLines.length >= 3 && i == 1)) {
            final ang = _normalizeAngleValue(dataLines[i]);
            if (ang != null) {
              ha = ang;
              score += 2.5;
              consumed.add(i);
              break;
            }
          }
        }
      }

      final distCandidates = <_DistCandidate>[];
      for (var i = 0; i < dataLines.length; i++) {
        if (consumed.contains(i)) continue;
        final dist = _normalizeDistanceValue(dataLines[i]);
        if (dist != null) {
          distCandidates.add(_DistCandidate(dist, i));
        }
      }

      // Top remaining line fills VD (1ª riga)
      if (vd.isEmpty && distCandidates.isNotEmpty) {
        final topCand = distCandidates.removeAt(0);
        vd = topCand.val;
        consumed.add(topCand.idx);
        score += vd.contains('.') ? 2.0 : 1.0;
      }

      // Next remaining line fills HD (3ª riga)
      if (hd.isEmpty && distCandidates.isNotEmpty) {
        final btmCand = distCandidates.removeAt(0);
        hd = btmCand.val;
        consumed.add(btmCand.idx);
        score += hd.contains('.') ? 2.0 : 1.0;
      }

      if (ha.isEmpty) {
        for (var i = 0; i < dataLines.length; i++) {
          if (consumed.contains(i)) continue;
          final ang = _normalizeAngleValue(dataLines[i]);
          if (ang != null) {
            ha = ang;
            score += 2.0;
            consumed.add(i);
            break;
          }
        }
      }
    }

    return _ParsedPass(
      TotalStationOcrResult(vd: vd, ha: ha, hd: hd),
      score,
    );
  }

  String? _normalizeAngleValue(String raw) {
    var cleaned = raw
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'[º˚*]'), '°')
        .replaceAll(RegExp(r'[’‘`]'), "'")
        .replaceAll(RegExp(r'[”″“]'), '"')
        .replaceAll("''", '"')
        .trim();

    final buf = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      final ch = cleaned[i];
      if (ch == 'o' || ch == 'O') {
        final prev = i > 0 ? cleaned[i - 1] : '';
        final next = i + 1 < cleaned.length ? cleaned[i + 1] : '';
        final isDigitPrev = RegExp(r'\d').hasMatch(prev);
        final isDigitNext = RegExp(r'\d').hasMatch(next);
        buf.write((isDigitPrev && isDigitNext) ? '°' : '0');
      } else {
        buf.write(ch);
      }
    }
    cleaned = buf.toString().trim();

    // Gon angle (0.0000 G to 399.9998 G), tolerant of OCR-corrupted trailing G/6/C.
    // Leading boundary prevents matching substrings inside 4-digit or negative distances (e.g. -1250.450).
    final gonMatch = RegExp(
      r'(?:^|[^\d+-])(\d{1,3}\.\d{2,4})\s*(?:([gG6C])\b)?',
    ).firstMatch(cleaned);
    if (gonMatch != null && !RegExp(r'''[°'"]''').hasMatch(cleaned)) {
      final val = double.tryParse(gonMatch.group(1)!);
      final hasExplicitG = gonMatch.group(2) != null;
      final maxGon = hasExplicitG ? 400.0 : 399.9999;
      if (val != null && val >= 0.0 && val <= maxGon) {
        return '${gonMatch.group(1)!} G';
      }
    }

    // DMS fallback
    final dmsMatch =
        RegExp(r'''(\d{1,4})\s*[°]?\s*(\d{2})\s*['’,]\s*(\d{2})\s*"?''')
            .firstMatch(cleaned);
    if (dmsMatch != null) {
      var deg = dmsMatch.group(1)!;
      final min = dmsMatch.group(2)!;
      final sec = dmsMatch.group(3)!;
      if (deg.length == 4 &&
          (int.tryParse(deg) ?? 999) > 360 &&
          deg.endsWith('0')) {
        deg = deg.substring(0, 3);
      }
      final degN = int.tryParse(deg) ?? 999;
      final minN = int.tryParse(min) ?? 99;
      final secN = int.tryParse(sec) ?? 99;
      if (degN <= 360 && minN < 60 && secN < 60) {
        return "$deg°$min'$sec\"";
      }
    }

    final degOnlyMatch =
        RegExp(r"(\d{1,3})\s*°\s*(\d{2})\s*['\s]*(\d{2})").firstMatch(cleaned);
    if (degOnlyMatch != null) {
      final deg = degOnlyMatch.group(1)!;
      final min = degOnlyMatch.group(2)!;
      final sec = degOnlyMatch.group(3)!;
      if ((int.tryParse(deg) ?? 999) <= 360 &&
          (int.tryParse(min) ?? 99) < 60 &&
          (int.tryParse(sec) ?? 99) < 60) {
        return "$deg°$min'$sec\"";
      }
    }

    final spacedMatch =
        RegExp(r'(\d{1,3})\s+(\d{2})\s+(\d{2})').firstMatch(cleaned);
    if (spacedMatch != null) {
      final deg = spacedMatch.group(1)!;
      final min = spacedMatch.group(2)!;
      final sec = spacedMatch.group(3)!;
      if ((int.tryParse(deg) ?? 999) <= 360 &&
          (int.tryParse(min) ?? 99) < 60 &&
          (int.tryParse(sec) ?? 99) < 60) {
        return "$deg°$min'$sec\"";
      }
    }

    return null;
  }

  String? _normalizeDistanceValue(
    String raw, {
    bool allowNegative = true,
  }) {
    final cleaned = raw
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'[oO]'), '0')
        .replaceAllMapped(
          RegExp(r'([+-])\s+(\d)'),
          (m) => '${m.group(1)}${m.group(2)}',
        )
        .replaceAllMapped(
          RegExp(r'(\d)\s*\.\s*(\d)'),
          (m) => '${m.group(1)}.${m.group(2)}',
        )
        .replaceAll(RegExp(r'[mM]'), ' ')
        .trim();

    // Nikon C-100: max 4 integer digits + 3 decimals (0.000..9999.999 m, signed for VD)
    final decMatch = RegExp(
      r'(?:^|[^\d])([+-]?\d{1,4}\.\d{1,3})(?!\d)',
    ).firstMatch(cleaned);
    if (decMatch != null) {
      final token = decMatch.group(1)!;
      final val = double.tryParse(token);
      if (val != null && val.abs() <= 9999.999 && (allowNegative || val >= 0)) {
        return allowNegative
            ? token
            : token.replaceFirst(RegExp(r'^[+-]'), '');
      }
    }

    final intMatch = RegExp(
      r'(?:^|[^\d.])([+-]?\d{1,4})(?![\d.])',
    ).firstMatch(cleaned);
    if (intMatch != null) {
      final token = intMatch.group(1)!;
      final val = double.tryParse(token);
      if (val != null && val.abs() <= 9999 && (allowNegative || val >= 0)) {
        return allowNegative
            ? token
            : token.replaceFirst(RegExp(r'^[+-]'), '');
      }
    }

    return null;
  }

  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}

class _ScreenBands {
  const _ScreenBands(this.vdPath, this.haPath, this.hdPath);
  final String? vdPath;
  final String? haPath;
  final String? hdPath;
}

class _PreprocessResult {
  const _PreprocessResult(this.path);
  final String path;
}

class _OcrLineBox {
  const _OcrLineBox(this.text, this.centerY);
  final String text;
  final double centerY;
}

class _DistCandidate {
  const _DistCandidate(this.val, this.idx);
  final String val;
  final int idx;
}

class _ParsedPass {
  const _ParsedPass(this.reading, this.score);
  final TotalStationOcrResult reading;
  final double score;
}
