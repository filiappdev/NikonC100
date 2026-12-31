import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import '../platform/ocr_engine.dart';
import '../platform/ocr_types.dart';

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

// Exact 5x7 dot-matrix LCD glyphs for the Nikon C-100 display
const Map<String, List<String>> _hd44780Glyphs = {
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00110', '01000', '10000', '11111'],
  '3': ['01110', '10001', '00001', '00110', '00001', '10001', '01110'],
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
  'M': ['10001', '11011', '10101', '10101', '10001', '10001', '10001'],
  'S': ['01110', '10001', '10000', '01110', '00001', '10001', '01110'],
  'R': ['11110', '10001', '10001', '11110', '10100', '10010', '10001'],
  ':': ['00000', '01100', '01100', '00000', '01100', '01100', '00000'],
};

final Map<String, Float64List> _glyphUnitTemplates = {
  for (final entry in _hd44780Glyphs.entries)
    entry.key: _buildZeroMeanUnitTemplate(entry.value),
};

Float64List _buildZeroMeanUnitTemplate(List<String> rows) {
  final raw = Float64List(35);
  var sum = 0.0;
  for (var r = 0; r < 7; r++) {
    for (var c = 0; c < 5; c++) {
      final v = rows[r][c] == '1' ? 1.0 : 0.0;
      raw[r * 5 + c] = v;
      sum += v;
    }
  }
  final mean = sum / 35.0;
  var normSq = 0.0;
  for (var i = 0; i < 35; i++) {
    final centered = raw[i] - mean;
    raw[i] = centered;
    normSq += centered * centered;
  }
  final invNorm = 1.0 / math.sqrt(math.max(1e-6, normSq));
  for (var i = 0; i < 35; i++) {
    raw[i] *= invNorm;
  }
  return raw;
}

class _ClaheRegionData {
  const _ClaheRegionData(this.width, this.height, this.claheGray, this.avgRawLum);
  final int width;
  final int height;
  final Uint8List claheGray;
  final double avgRawLum;
}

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

class _DotMatrixOutcome {
  const _DotMatrixOutcome({this.reading, this.primaryBinary});
  final TotalStationOcrResult? reading;
  final _BinaryLcdImage? primaryBinary;
}

class DistoOcrProcessor {
  Future<TotalStationOcrResult> extractTotalStationReading(
    String imagePath,
    DistoModel model,
  ) {
    return extractTotalStationReadingFromFrames([imagePath], model);
  }

  static bool _isCompleteReading(TotalStationOcrResult r) {
    return r.vd.contains('.') && r.ha.isNotEmpty && r.hd.contains('.');
  }

  static bool _readingsAgree(TotalStationOcrResult a, TotalStationOcrResult b) {
    if (!_isCompleteReading(a) || !_isCompleteReading(b)) return false;
    final vdA = double.tryParse(a.vd);
    final vdB = double.tryParse(b.vd);
    final hdA = double.tryParse(a.hd);
    final hdB = double.tryParse(b.hd);
    if (vdA == null || vdB == null || hdA == null || hdB == null) return false;
    if ((vdA - vdB).abs() > 0.0005 || (hdA - hdB).abs() > 0.0005) {
      return false;
    }
    return a.ha.replaceAll(RegExp(r'\s+'), '').toUpperCase() ==
        b.ha.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  }

  /// Regola 4: voto temporale su 3-5 frame con uscita rapida su accordo certo tra i primi 2 frame.
  Future<TotalStationOcrResult> extractTotalStationReadingFromFrames(
    List<String> imagePaths,
    DistoModel model,
  ) async {
    final validPaths =
        imagePaths.where((p) => p.trim().isNotEmpty).take(5).toList();
    if (validPaths.isEmpty) return const TotalStationOcrResult();

    if (validPaths.length == 1) {
      return _extractSingleFrame(validPaths.first, model);
    }

    final frameResults = <_ParsedPass>[];
    for (final path in validPaths) {
      final res = await _extractSingleFrameScored(path, model);
      if (!res.reading.isEmpty) {
        frameResults.add(res);
        // Fast exit: once 2 high-confidence frames read the exact same VD, HA and HD, return immediately
        if (frameResults.length == 2 &&
            frameResults[0].score >= 11.0 &&
            frameResults[1].score >= 11.0 &&
            _readingsAgree(frameResults[0].reading, frameResults[1].reading)) {
          return frameResults[0].reading;
        }
      }
    }

    if (frameResults.isEmpty) return const TotalStationOcrResult();
    if (frameResults.length == 1) return frameResults.first.reading;

    return _temporalVoteReadings(frameResults);
  }

  Future<TotalStationOcrResult> _extractSingleFrame(
    String imagePath,
    DistoModel model,
  ) async {
    final res = await _extractSingleFrameScored(imagePath, model);
    return res.reading;
  }

  Future<_ParsedPass> _extractSingleFrameScored(
    String imagePath,
    DistoModel model,
  ) async {
    final passes = <_ParsedPass>[];

    final bytes = await readMediaBytes(imagePath);
    if (bytes == null || bytes.isEmpty) {
      return const _ParsedPass(TotalStationOcrResult(), 0);
    }

    final decoded = img.decodeImage(bytes);
    final oriented = decoded != null ? img.bakeOrientation(decoded) : null;

    TotalStationOcrResult mergePasses() {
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
    }

    // Fast offline primary path: single-CLAHE dual-polarity Nikon C-100 5x7 dot-matrix reader.
    _BinaryLcdImage? cachedPrimaryBinary;
    if (oriented != null) {
      final dm = _tryNikonDotMatrixWithCache(oriented);
      cachedPrimaryBinary = dm.primaryBinary;
      final dotMatrixHit = dm.reading;
      if (dotMatrixHit != null && _isCompleteReading(dotMatrixHit)) {
        return _ParsedPass(dotMatrixHit, 14.0);
      }
      if (dotMatrixHit != null && !dotMatrixHit.isEmpty) {
        passes.add(_ParsedPass(dotMatrixHit, 9.0));
      }
    }

    // Pass 1: CLAHE + local adaptive thresholding (reusing primaryBinary if computed)
    if (oriented != null) {
      final prepAdaptiveBytes = _encodeAdaptivePreprocessed(
        oriented,
        cachedBinary: cachedPrimaryBinary,
      );
      if (prepAdaptiveBytes != null) {
        final res = await recognizeTextFromImageBytes(
          prepAdaptiveBytes,
          ext: 'png',
        );
        final parsed = _parseRecognized(res);
        passes.add(parsed);
        if (_isCompleteReading(parsed.reading) && parsed.score >= 10) {
          return parsed;
        }
        final combined = mergePasses();
        if (_isCompleteReading(combined)) {
          return _ParsedPass(combined, 11.5);
        }
      }
    }

    // Pass 2: 3-band targeted geometric ROI with CLAHE + polarity normalization
    if (oriented != null) {
      final bands = _cropScreenBands(oriented);
      if (bands != null) {
        final vdRes = bands.vdBytes != null
            ? await recognizeTextFromImageBytes(bands.vdBytes!, ext: 'png')
            : null;
        final haRes = bands.haBytes != null
            ? await recognizeTextFromImageBytes(bands.haBytes!, ext: 'png')
            : null;
        final hdRes = bands.hdBytes != null
            ? await recognizeTextFromImageBytes(bands.hdBytes!, ext: 'png')
            : null;

        final vdStr = vdRes != null
            ? _extractSingleDistance(vdRes, allowNegative: true)
            : '';
        final haStr = haRes != null ? _extractSingleAngle(haRes) : '';
        final hdStr = hdRes != null
            ? _extractSingleDistance(hdRes, allowNegative: false)
            : '';

        if (vdStr.isNotEmpty && haStr.isNotEmpty && hdStr.isNotEmpty) {
          final complete = _ParsedPass(
            TotalStationOcrResult(vd: vdStr, ha: haStr, hd: hdStr),
            12.0,
          );
          if (vdStr.contains('.') && hdStr.contains('.')) {
            return complete;
          }
          passes.add(complete);
        } else if (vdStr.isNotEmpty || haStr.isNotEmpty || hdStr.isNotEmpty) {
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
          final combined = mergePasses();
          if (_isCompleteReading(combined)) {
            return _ParsedPass(combined, 11.0);
          }
        }
      }
    }

    // Pass 3: Upscaled grayscale + CLAHE contrast
    if (oriented != null) {
      final prepContrastBytes = _preprocessForScreen(
        oriented,
        model,
        binary: false,
      );
      if (prepContrastBytes != null) {
        final res = await recognizeTextFromImageBytes(
          prepContrastBytes,
          ext: 'jpg',
        );
        final parsed = _parseRecognized(res);
        passes.add(parsed);
        if (_isCompleteReading(parsed.reading) && parsed.score >= 10) {
          return parsed;
        }
        final combined = mergePasses();
        if (_isCompleteReading(combined)) {
          return _ParsedPass(combined, 10.5);
        }
      }
    }

    // Pass 4: Original image bytes
    final origRes = await recognizeTextFromImageBytes(bytes, ext: 'jpg');
    final origParsed = _parseRecognized(origRes);
    passes.add(origParsed);
    if (_isCompleteReading(origParsed.reading) && origParsed.score >= 10) {
      return origParsed;
    }
    final combinedAfterOrig = mergePasses();
    if (_isCompleteReading(combinedAfterOrig)) {
      return _ParsedPass(combinedAfterOrig, 10.0);
    }

    // Pass 5: CLAHE + Otsu binary with polarity auto-inversion
    if (oriented != null) {
      final prepBinaryBytes = _preprocessForScreen(
        oriented,
        model,
        binary: true,
      );
      if (prepBinaryBytes != null) {
        final binRes = await recognizeTextFromImageBytes(
          prepBinaryBytes,
          ext: 'jpg',
        );
        passes.add(_parseRecognized(binRes));
      }
    }

    final merged = mergePasses();
    final bestScore = passes.isNotEmpty ? passes.first.score : 0.0;
    return _ParsedPass(merged, bestScore);
  }

  TotalStationOcrResult _temporalVoteReadings(List<_ParsedPass> frames) {
    String voteField(
      String Function(TotalStationOcrResult r) pick, {
      required bool isAngle,
    }) {
      final votes = <String, double>{};
      final rawDisplay = <String, String>{};
      final numericByKey = <String, double>{};

      for (final f in frames) {
        final val = pick(f.reading).trim();
        if (val.isEmpty) continue;
        final weight = math.max(1.0, f.score) +
            (val.contains('.') ? 2.5 : 0.0) +
            (isAngle && val.endsWith('G') ? 1.0 : 0.0);

        final canonKey = isAngle
            ? val.replaceAll(RegExp(r'\s+'), ' ').toUpperCase()
            : (double.tryParse(val)?.toStringAsFixed(3) ?? val);
        votes[canonKey] = (votes[canonKey] ?? 0.0) + weight;
        if (!rawDisplay.containsKey(canonKey) ||
            val.length > rawDisplay[canonKey]!.length) {
          rawDisplay[canonKey] = val;
        }
        if (!isAngle) {
          final parsedNum = double.tryParse(val);
          if (parsedNum != null) numericByKey[canonKey] = parsedNum;
        } else {
          final parsedAng = double.tryParse(
            val.replaceAll(RegExp(r'[^\d.\-]'), ''),
          );
          if (parsedAng != null && val.endsWith('G')) {
            numericByKey[canonKey] = parsedAng;
          }
        }
      }

      if (votes.isEmpty) return '';
      final ranked = votes.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      // If multiple numeric values differ only slightly (e.g. dark frame 1-digit jitter),
      // prefer the median numeric value among readings within 0.025 of the leader.
      if (ranked.length >= 2 && numericByKey.containsKey(ranked.first.key)) {
        final leaderVal = numericByKey[ranked.first.key]!;
        final leaderScore = ranked.first.value;
        final secondScore = ranked[1].value;
        if (secondScore >= leaderScore * 0.75) {
          final cluster = ranked
              .where((e) =>
                  numericByKey.containsKey(e.key) &&
                  (numericByKey[e.key]! - leaderVal).abs() <= 0.025)
              .toList()
            ..sort((a, b) =>
                numericByKey[a.key]!.compareTo(numericByKey[b.key]!));
          if (cluster.length >= 2) {
            return rawDisplay[cluster[cluster.length ~/ 2].key]!;
          }
        }
      }

      return rawDisplay[ranked.first.key]!;
    }

    return TotalStationOcrResult(
      vd: voteField((r) => r.vd, isAngle: false),
      ha: voteField((r) => r.ha, isAngle: true),
      hd: voteField((r) => r.hd, isAngle: false),
    );
  }

  /// Regola 3: CLAHE (Contrast Limited Adaptive Histogram Equalization) su griglia locale
  /// per compensare illuminazione non uniforme o luce laterale al buio.
  Uint8List _applyClahe(
    Uint8List gray,
    int width,
    int height, {
    int tilesX = 8,
    int tilesY = 4,
    double clipFactor = 2.6,
  }) {
    if (width < 32 || height < 24) return gray;
    final gx = math.max(2, math.min(tilesX, width ~/ 16));
    final gy = math.max(2, math.min(tilesY, height ~/ 12));

    final luts = List<Uint8List>.generate(gx * gy, (tileIdx) {
      final tx = tileIdx % gx;
      final ty = tileIdx ~/ gx;
      final x0 = (tx * width) ~/ gx;
      final x1 = ((tx + 1) * width) ~/ gx;
      final y0 = (ty * height) ~/ gy;
      final y1 = ((ty + 1) * height) ~/ gy;

      final hist = Int32List(256);
      var count = 0;
      for (var y = y0; y < y1; y++) {
        final off = y * width;
        for (var x = x0; x < x1; x++) {
          hist[gray[off + x]]++;
          count++;
        }
      }
      if (count == 0) {
        return Uint8List.fromList(List<int>.generate(256, (i) => i));
      }

      final clipLimit = math.max(1, ((clipFactor * count) / 256.0).round());
      var excess = 0;
      for (var b = 0; b < 256; b++) {
        if (hist[b] > clipLimit) {
          excess += hist[b] - clipLimit;
          hist[b] = clipLimit;
        }
      }
      final inc = excess ~/ 256;
      final rem = excess % 256;
      for (var b = 0; b < 256; b++) {
        hist[b] += inc + (b < rem ? 1 : 0);
      }

      final lut = Uint8List(256);
      var cdf = 0;
      for (var b = 0; b < 256; b++) {
        cdf += hist[b];
        lut[b] = ((cdf * 255) / count).round().clamp(0, 255);
      }
      return lut;
    });

    final out = Uint8List(width * height);
    final tileW = width / gx;
    final tileH = height / gy;
    for (var y = 0; y < height; y++) {
      final fy = ((y + 0.5) / tileH) - 0.5;
      final ty0 = fy.floor().clamp(0, gy - 1);
      final ty1 = (ty0 + 1).clamp(0, gy - 1);
      final wy = (fy - ty0).clamp(0.0, 1.0);
      final rowOff = y * width;

      for (var x = 0; x < width; x++) {
        final fx = ((x + 0.5) / tileW) - 0.5;
        final tx0 = fx.floor().clamp(0, gx - 1);
        final tx1 = (tx0 + 1).clamp(0, gx - 1);
        final wx = (fx - tx0).clamp(0.0, 1.0);

        final v = gray[rowOff + x];
        final v00 = luts[ty0 * gx + tx0][v];
        final v10 = luts[ty0 * gx + tx1][v];
        final v01 = luts[ty1 * gx + tx0][v];
        final v11 = luts[ty1 * gx + tx1][v];

        final top = v00 + (v10 - v00) * wx;
        final btm = v01 + (v11 - v01) * wx;
        out[rowOff + x] = (top + (btm - top) * wy).round().clamp(0, 255);
      }
    }
    return out;
  }

  _ClaheRegionData _extractClaheDataFromRegion(
    img.Image src,
    int rx,
    int ry,
    int rw,
    int rh, {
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

    final total = width * height;
    final gray = Uint8List(total);
    var lumSum = 0;
    for (var y = 0; y < height; y++) {
      final rowOff = y * width;
      for (var x = 0; x < width; x++) {
        final px = resized.getPixel(x, y);
        final lum =
            (0.299 * px.r + 0.587 * px.g + 0.114 * px.b).round().clamp(0, 255);
        gray[rowOff + x] = lum;
        lumSum += lum;
      }
    }
    final avgRawLum = total > 0 ? lumSum / total : 128.0;
    final claheGray = _applyClahe(gray, width, height);
    return _ClaheRegionData(width, height, claheGray, avgRawLum);
  }

  /// Local adaptive mean thresholding using CLAHE grayscale + integral image.
  /// Supports both dark-on-light LCDs and inverted light-on-dark backlit LCDs.
  _BinaryLcdImage _buildAdaptiveBinaryFromRegion(
    img.Image src,
    int rx,
    int ry,
    int rw,
    int rh, {
    double ratio = 0.87,
    int targetW = 960,
    bool? forceInvertPolarity,
  }) {
    final claheData = _extractClaheDataFromRegion(
      src,
      rx,
      ry,
      rw,
      rh,
      targetW: targetW,
    );

    if (forceInvertPolarity != null) {
      return _binarizeClaheGray(
        claheData.claheGray,
        claheData.width,
        claheData.height,
        ratio: ratio,
        invertPolarity: forceInvertPolarity,
      );
    }

    final normal = _binarizeClaheGray(
      claheData.claheGray,
      claheData.width,
      claheData.height,
      ratio: ratio,
      invertPolarity: false,
    );

    var normalInk = 0;
    for (final v in normal.bin) {
      if (v != 0) normalInk++;
    }
    final normalDensity = normalInk / math.max(1, normal.bin.length);

    if (claheData.avgRawLum < 92.0 || normalDensity > 0.36) {
      final inverted = _binarizeClaheGray(
        claheData.claheGray,
        claheData.width,
        claheData.height,
        ratio: ratio,
        invertPolarity: true,
      );
      var invInk = 0;
      for (final v in inverted.bin) {
        if (v != 0) invInk++;
      }
      final invDensity = invInk / math.max(1, inverted.bin.length);
      if (invDensity >= 0.025 && invDensity <= 0.34) {
        return inverted;
      }
    }

    return normal;
  }

  _BinaryLcdImage _binarizeClaheGray(
    Uint8List gray,
    int width,
    int height, {
    double ratio = 0.87,
    required bool invertPolarity,
  }) {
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
        final mean = sum / area;
        final val = gray[y * width + x];
        // Exact symmetric inverted-polarity threshold: (255 - val) < (255 - mean) * ratio
        final isForeground = invertPolarity
            ? ((255.0 - val) < (255.0 - mean) * ratio)
            : (val < mean * ratio);
        if (isForeground) {
          raw[y * width + x] = 1;
        }
      }
    }

    // Filter isolated 1px noise while keeping 2x2 LCD dots intact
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

  /// Fast bright-LCD bounding box detector for uncropped full-body photos (dark bezel + bright LCD glass).
  List<int>? _detectBrightLcdBox(img.Image src) {
    final sw = src.width;
    final sh = src.height;
    if (sw < 160 || sh < 120) return null;

    const gridW = 72;
    const gridH = 72;
    final grid = Float64List(gridW * gridH);
    final vals = <double>[];
    for (var gy = 0; gy < gridH; gy++) {
      final sy = ((gy + 0.5) * sh / gridH).floor().clamp(0, sh - 1);
      for (var gx = 0; gx < gridW; gx++) {
        final sx = ((gx + 0.5) * sw / gridW).floor().clamp(0, sw - 1);
        final px = src.getPixel(sx, sy);
        // Weight green higher since backlit/daylight Nikon LCD glass peaks in G/Y
        final lum = 0.25 * px.r + 0.60 * px.g + 0.15 * px.b;
        grid[gy * gridW + gx] = lum;
        vals.add(lum);
      }
    }

    vals.sort();
    final p25 = vals[(vals.length * 0.25).floor()];
    final p65 = vals[(vals.length * 0.65).floor()];
    final p95 = vals[(vals.length * 0.95).floor()];
    // Must have real dark bezel vs bright LCD contrast
    if (p95 - p25 < 38.0) return null;

    final thr = math.max(p65, p25 + 0.45 * (p95 - p25));
    final rowBright = Int32List(gridH);
    final colBright = Int32List(gridW);
    for (var gy = 2; gy < gridH - 2; gy++) {
      for (var gx = 2; gx < gridW - 2; gx++) {
        if (grid[gy * gridW + gx] >= thr) {
          rowBright[gy]++;
          colBright[gx]++;
        }
      }
    }

    List<int> bestContiguous(Int32List counts, int len, int minActive) {
      var bestS = -1;
      var bestE = -1;
      var bestSum = 0;
      var s = -1;
      var curSum = 0;
      var gap = 0;
      for (var i = 0; i < len; i++) {
        if (counts[i] >= minActive) {
          if (s < 0) {
            s = i;
            curSum = 0;
          }
          curSum += counts[i];
          gap = 0;
        } else if (s >= 0) {
          gap++;
          if (gap > 2) {
            final e = i - gap + 1;
            if (curSum > bestSum) {
              bestSum = curSum;
              bestS = s;
              bestE = e;
            }
            s = -1;
          }
        }
      }
      if (s >= 0) {
        final e = len - gap;
        if (curSum > bestSum) {
          bestS = s;
          bestE = e;
        }
      }
      return [bestS, bestE];
    }

    final ySpan = bestContiguous(rowBright, gridH, (gridW * 0.16).round());
    final xSpan = bestContiguous(colBright, gridW, (gridH * 0.10).round());
    if (ySpan[0] < 0 || xSpan[0] < 0) return null;

    final padX = math.max(1, (gridW * 0.03).round());
    final padY = math.max(1, (gridH * 0.03).round());
    final gx0 = math.max(0, xSpan[0] - padX);
    final gx1 = math.min(gridW, xSpan[1] + padX);
    final gy0 = math.max(0, ySpan[0] - padY);
    final gy1 = math.min(gridH, ySpan[1] + padY);

    final rx = (gx0 * sw / gridW).floor();
    final ry = (gy0 * sh / gridH).floor();
    final rw = ((gx1 - gx0) * sw / gridW).ceil();
    final rh = ((gy1 - gy0) * sh / gridH).ceil();

    final areaFrac = (rw * rh) / math.max(1, sw * sh);
    final aspect = rw / math.max(1, rh);
    if (areaFrac < 0.08 || areaFrac > 0.88 || aspect < 1.0 || aspect > 3.4) {
      return null;
    }
    return [rx, ry, rw, rh];
  }

  /// Scans full vertical ROI (0.02..0.98) so VD, HA, HD are found regardless of framing.
  List<List<int>> _findLcdRowBands(_BinaryLcdImage lcd) {
    final w = lcd.width;
    final h = lcd.height;
    final bin = lcd.bin;
    final x0 = (w * 0.03).round();
    final x1 = (w * 0.97).round();
    final yStart = (h * 0.02).round();
    final yEnd = (h * 0.98).round();

    final rowSums = Int32List(h);
    for (var y = yStart; y < yEnd; y++) {
      var s = 0;
      final off = y * w;
      for (var x = x0; x < x1; x++) {
        s += bin[off + x];
      }
      rowSums[y] = s;
    }

    final thresh = math.max(10, ((x1 - x0) * 0.022).round());
    final maxRowGap = math.max(2, (h * 0.015).round());
    final bands = <List<int>>[];
    var inBand = false;
    var bStart = 0;
    var gap = 0;

    void emitBand(int startY, int endY) {
      var sY = startY;
      var eY = endY;
      while (sY < eY && rowSums[sY] < thresh) {
        sY++;
      }
      while (eY > sY && rowSums[eY - 1] < thresh) {
        eY--;
      }
      final bh = eY - sY;
      if (bh >= h * 0.055 && bh <= h * 0.42) {
        bands.add([sY, eY]);
      }
    }

    for (var y = yStart; y < yEnd; y++) {
      if (rowSums[y] >= thresh) {
        if (!inBand) {
          inBand = true;
          bStart = y;
        }
        gap = 0;
      } else if (inBand) {
        gap++;
        if (gap > maxRowGap) {
          emitBand(bStart, y - gap + 1);
          inBand = false;
        }
      }
    }
    if (inBand) {
      emitBand(bStart, yEnd - gap);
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
    final spanLen = x1 - x0;
    if (spanLen <= 0 || ch <= 0) return const [];

    final colSums = Int32List(spanLen);
    for (var x = x0; x < x1; x++) {
      var s = 0;
      for (var y = ry0; y < ry1; y++) {
        s += bin[y * w + x];
      }
      colSums[x - x0] = s;
    }

    // Preserve 1-dot serif arms ('4','7') & 2x2 decimal points ('.') while rejecting 1px bridges
    final colThresh = math.max(2, (ch * 0.08).round());
    final maxGap = math.max(1, (ch * 0.04).round());
    final minW = math.max(3, (ch * 0.11).round());
    final rawSpans = <List<int>>[];
    var inSpan = false;
    var start = 0;
    var gap = 0;

    for (var i = 0; i < colSums.length; i++) {
      if (colSums[i] >= colThresh) {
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
            rawSpans.add([x0 + start, x0 + end + 1]);
          }
          inSpan = false;
        }
      }
    }
    if (inSpan) {
      final end = colSums.length - gap - 1;
      if (end - start + 1 >= minW) {
        rawSpans.add([x0 + start, x0 + end + 1]);
      }
    }

    // Valley-split wide merged blobs (e.g., touching digits under glare/defocus)
    final outSpans = <List<int>>[];
    void splitWideSpan(int sx, int ex, int depth) {
      final sw = ex - sx;
      if (depth >= 4 || sw <= ch * 0.96) {
        if (sw >= minW) outSpans.add([sx, ex]);
        return;
      }
      final margin = math.max(3, (ch * 0.25).round());
      final lo = sx - x0 + margin;
      final hi = ex - x0 - margin;
      if (lo >= hi) {
        outSpans.add([sx, ex]);
        return;
      }
      var bestIdx = -1;
      var bestVal = 1 << 30;
      final mid = (lo + hi) * 0.5;
      for (var k = lo; k <= hi; k++) {
        final v = colSums[k];
        if (v < bestVal ||
            (v == bestVal && (k - mid).abs() < (bestIdx - mid).abs())) {
          bestVal = v;
          bestIdx = k;
        }
      }
      final splitCut = math.max(colThresh + 1, (ch * 0.20).round());
      if (bestIdx > lo && bestIdx < hi && bestVal <= splitCut) {
        final splitX = x0 + bestIdx;
        splitWideSpan(sx, splitX, depth + 1);
        splitWideSpan(splitX + 1, ex, depth + 1);
      } else {
        outSpans.add([sx, ex]);
      }
    }

    for (final s in rawSpans) {
      splitWideSpan(s[0], s[1], 0);
    }
    return outSpans;
  }

  _GlyphMatch _matchDotMatrixGlyph(
    _BinaryLcdImage lcd,
    int cx0,
    int cx1,
    int ry0,
    int ry1,
    String allowed, {
    double? expectedFullW,
  }) {
    final w = lcd.width;
    final bin = lcd.bin;
    final cw = cx1 - cx0;
    final ch = ry1 - ry0;
    if (cw <= 0 || ch <= 0) return const _GlyphMatch('', -1);

    var iy0 = ry1;
    var iy1 = ry0;
    var ink = 0;
    var bottomInk = 0;
    var midInk = 0;
    var upperInk = 0;
    final bottomCut = ry0 + ch * 0.52;
    final upperCut = ry0 + ch * 0.45;
    final midTop = ry0 + ch * 0.24;
    final midBot = ry0 + ch * 0.78;
    for (var y = ry0; y < ry1; y++) {
      final rowOff = y * w;
      for (var x = cx0; x < cx1; x++) {
        if (bin[rowOff + x] != 0) {
          ink++;
          if (y >= bottomCut) bottomInk++;
          if (y <= upperCut) upperInk++;
          if (y >= midTop && y <= midBot) midInk++;
          if (y < iy0) iy0 = y;
          if (y > iy1) iy1 = y;
        }
      }
    }

    final ih = iy1 - iy0 + 1;
    if (ink < math.max(9, (ch * 0.24).round())) {
      return const _GlyphMatch('', -1);
    }

    final relTop = (iy0 - ry0) / math.max(1, ch);
    final relBottom = (iy1 - ry0) / math.max(1, ch);
    final refFullW = expectedFullW ?? (ch * 0.72);

    // 4-dot (2x2) decimal point '.' sits on the bottom baseline
    if (allowed.contains('.') &&
        cw <= math.max(refFullW * 0.60, ch * 0.48) &&
        ink <= ch * ch * 0.18 &&
        ((ih <= ch * 0.46 && relTop >= 0.44) ||
            (bottomInk >= ink * 0.84 && upperInk == 0))) {
      return const _GlyphMatch('.', 0.99);
    }

    // Minus sign '-' sits vertically centered across the 5x7 cell
    if (allowed.contains('-') &&
        cw >= ch * 0.24 &&
        ink <= ch * ch * 0.24 &&
        ((ih <= ch * 0.32 && relTop >= 0.22 && relBottom <= 0.78) ||
            midInk >= ink * 0.88)) {
      return const _GlyphMatch('-', 0.99);
    }

    // Colon ':' has ink in both upper-mid and lower-mid with narrow width
    if (allowed.contains(':') &&
        cw <= refFullW * 0.58 &&
        upperInk >= ink * 0.25 &&
        bottomInk >= ink * 0.25 &&
        ink <= ch * ch * 0.26) {
      return const _GlyphMatch(':', 0.95);
    }

    Float64List sampleGrid(
      int sampleX0,
      int sampleX1,
      int yStart,
      int yEnd, {
      required bool maskToSpan,
    }) {
      final g = Float64List(35);
      final sw = math.max(1, sampleX1 - sampleX0);
      final sh = math.max(1, yEnd - yStart);
      final cellW = sw / 5.0;
      final cellH = sh / 7.0;
      for (var r = 0; r < 7; r++) {
        final py0 = (yStart + r * cellH).floor();
        final py1 = math.max(py0 + 1, (yStart + (r + 1) * cellH).floor());
        for (var c = 0; c < 5; c++) {
          var on = 0;
          var tot = 0;
          final px0 = (sampleX0 + c * cellW).floor();
          final px1 = math.max(px0 + 1, (sampleX0 + (c + 1) * cellW).floor());
          for (var py = py0; py < py1; py++) {
            final safeY = py.clamp(ry0, ry1 - 1);
            final rowOff = safeY * w;
            for (var px = px0; px < px1; px++) {
              tot++;
              if (maskToSpan && (px < cx0 || px >= cx1)) continue;
              if (px >= 0 && px < w && bin[rowOff + px] != 0) on++;
            }
          }
          g[r * 5 + c] = tot > 0 ? on / tot : 0.0;
        }
      }
      return g;
    }

    double computeZncc(Float64List g, Float64List unitTmpl) {
      var sum = 0.0;
      for (var i = 0; i < 35; i++) {
        sum += g[i];
      }
      final mean = sum / 35.0;
      var normSq = 0.0;
      var dot = 0.0;
      for (var i = 0; i < 35; i++) {
        final d = g[i] - mean;
        normSq += d * d;
        dot += d * unitTmpl[i];
      }
      if (normSq < 1e-6) return -1.0;
      return (dot / math.sqrt(normSq)).clamp(-1.0, 1.0);
    }

    final gTight = sampleGrid(cx0, cx1, iy0, iy1 + 1, maskToSpan: false);
    final gFull = sampleGrid(cx0, cx1, ry0, ry1, maskToSpan: false);

    // Narrow spans (e.g. '1' occupying only cols 1..3) are padded with blank outer cols
    // so '1' does not get stretched across all 5 columns into '4'/'8'.
    Float64List? gPadded;
    if (cw < refFullW * 0.78) {
      final padW = math.max(cw + 2, refFullW.round());
      final centerX = (cx0 + cx1) * 0.5;
      final padX0 = (centerX - padW * 0.5).round();
      gPadded = sampleGrid(
        padX0,
        padX0 + padW,
        iy0,
        iy1 + 1,
        maskToSpan: true,
      );
    }

    // Explicit 6-cell discriminator separating Nikon C-100 '0' (diagonal slash + wide row 3)
    // vs '8' (pinched inner waist at (3,1) & (3,3)):
    final only0 = (gTight[2 * 5 + 3] +
            gTight[3 * 5 + 0] +
            gTight[3 * 5 + 4] +
            gTight[4 * 5 + 1]) /
        4.0;
    final only8 = (gTight[3 * 5 + 1] + gTight[3 * 5 + 3]) / 2.0;
    final delta08 = only0 - only8;

    var bestCh = '';
    var bestScore = -1.0;
    for (var i = 0; i < allowed.length; i++) {
      final key = allowed[i];
      final tmpl = _glyphUnitTemplates[key];
      if (tmpl == null) continue;

      final double score;
      if (key == 'm' || key == ':') {
        score = computeZncc(gFull, tmpl);
      } else if (key == '1' && gPadded != null) {
        score = computeZncc(gPadded, tmpl);
      } else {
        var s = computeZncc(gTight, tmpl);
        if (gPadded != null) {
          final sp = computeZncc(gPadded, tmpl);
          if (sp > s) s = sp;
        }
        if (key == '0') {
          s = (s + 0.16 * delta08).clamp(-1.0, 1.0);
        } else if (key == '8') {
          s = (s - 0.16 * delta08).clamp(-1.0, 1.0);
        }
        score = s;
      }

      if (score > bestScore) {
        bestScore = score;
        bestCh = key;
      }
    }

    return _GlyphMatch(bestCh, bestScore);
  }

  _DotMatrixResult? _tryReadNikonDotMatrixBinary(_BinaryLcdImage lcd) {
    final allRows = _findLcdRowBands(lcd);
    if (allRows.length < 3) return null;

    final w = lcd.width;
    final sx0 = (w * 0.03).round();
    final sx1 = (w * 0.97).round();

    // Pre-extract spans for each candidate band and discard MSR / stray bezel bands
    final rowSpansList = <List<List<int>>>[];
    final keptRows = <List<int>>[];
    final bandHeights = allRows.map((r) => r[1] - r[0]).toList()..sort();
    final medianH = bandHeights[bandHeights.length ~/ 2];

    for (var idx = 0; idx < allRows.length; idx++) {
      final r = allRows[idx];
      final ry0 = r[0];
      final ry1 = r[1];
      final bh = ry1 - ry0;
      if (allRows.length > 3 && bh < medianH * 0.55) continue;

      final spans = _findCharSpansInBand(lcd, ry0, ry1, sx0, sx1);
      if (spans.length < 3) continue;

      if (allRows.length > 3) {
        final leftStr = spans
            .take(3)
            .where((s) => s[1] <= w * 0.35)
            .map((s) => _matchDotMatrixGlyph(lcd, s[0], s[1], ry0, ry1, 'VDHAMSR'))
            .where((m) => m.score >= 0.45)
            .map((m) => m.ch)
            .join('');
        if (leftStr.contains('M') || leftStr.contains('S') || leftStr == 'MSR') {
          continue;
        }
      }
      keptRows.add(r);
      rowSpansList.add(spans);
    }

    if (keptRows.length < 3) return null;

    var vd = '';
    var ha = '';
    var hd = '';
    var matchedLabels = 0;
    var scoreSum = 0.0;
    var scoredRows = 0;

    // Top 3 data rows: Row 0 = VD (m), Row 1 = HA (G), Row 2 = HD (m). Row 4 (MSR) excluded.
    for (var i = 0; i < 3; i++) {
      final ry0 = keptRows[i][0];
      final ry1 = keptRows[i][1];
      final ch = ry1 - ry0;
      final spans = rowSpansList[i];

      // Estimate full character cell width on this row for narrow '1' & '.' detection
      final fullWidths = spans
          .map((s) => (s[1] - s[0]).toDouble())
          .where((cw) => cw >= ch * 0.52 && cw <= ch * 0.96)
          .toList()
        ..sort();
      final expectedFullW = fullWidths.isNotEmpty
          ? fullWidths[(fullWidths.length * 0.7).floor()]
          : ch * 0.72;

      // Detect left label ('VD:', 'HA:', 'HD:') dynamically via ':' or 'VDHA' match
      var valStartIdx = 0;
      final labelBuf = StringBuffer();
      for (var k = 0; k < math.min(4, spans.length - 2); k++) {
        final s = spans[k];
        if (s[0] > w * 0.36) break;
        final m = _matchDotMatrixGlyph(
          lcd,
          s[0],
          s[1],
          ry0,
          ry1,
          'VDHA:0123456789-',
          expectedFullW: expectedFullW,
        );
        if (m.ch == ':') {
          valStartIdx = k + 1;
          break;
        }
        if (m.ch == 'V' || m.ch == 'D' || m.ch == 'H' || m.ch == 'A') {
          labelBuf.write(m.ch);
          valStartIdx = k + 1;
        } else {
          break;
        }
      }
      if (valStartIdx == 0 && spans.first[1] <= w * 0.22) {
        // Fallback if label was damaged: check if first spans lie strictly in left label column
        for (var k = 0; k < math.min(3, spans.length - 2); k++) {
          if (spans[k][1] <= w * 0.22) {
            valStartIdx = k + 1;
          }
        }
      }

      final labelChars = labelBuf.toString();
      final isVdLabel = RegExp(r'^V?D', caseSensitive: false).hasMatch(labelChars);
      final isHaLabel = RegExp(r'^H?A', caseSensitive: false).hasMatch(labelChars);
      final isHdLabel = RegExp(r'^H?D', caseSensitive: false).hasMatch(labelChars);

      // Detect right-side unit ('m' for VD/HD, 'G' for HA) without false-cutting final digit
      var valEndIdx = spans.length;
      var unitCh = '';
      if (valEndIdx - valStartIdx >= 3) {
        final lastSpan = spans.last;
        final prevSpan = spans[spans.length - 2];
        final gapToPrev = lastSpan[0] - prevSpan[1];
        if (gapToPrev >= ch * 0.22 || lastSpan[0] >= w * 0.80) {
          final allowedUnit = (i == 1) ? 'G0123456789' : 'm0123456789';
          final uMatch = _matchDotMatrixGlyph(
            lcd,
            lastSpan[0],
            lastSpan[1],
            ry0,
            ry1,
            allowedUnit,
            expectedFullW: expectedFullW,
          );
          if ((uMatch.ch == 'm' || uMatch.ch == 'G') && uMatch.score >= 0.48) {
            unitCh = uMatch.ch;
            valEndIdx--;
          }
        }
      }

      final numMatches = <_GlyphMatch>[];
      for (var k = valStartIdx; k < valEndIdx; k++) {
        final s = spans[k];
        final m = _matchDotMatrixGlyph(
          lcd,
          s[0],
          s[1],
          ry0,
          ry1,
          '0123456789.-',
          expectedFullW: expectedFullW,
        );
        if (m.ch.isNotEmpty && m.score >= 0.55) {
          numMatches.add(m);
        }
      }

      final rawNum = numMatches.map((m) => m.ch).join('');
      if (rawNum.isEmpty) continue;

      final avgRowScore =
          numMatches.fold<double>(0.0, (acc, m) => acc + m.score) /
              numMatches.length;

      if (i == 0) {
        final normalized = _normalizeDistanceValue(rawNum, allowNegative: true);
        if (normalized != null) {
          vd = normalized;
          if (isVdLabel || unitCh == 'm') matchedLabels++;
          scoreSum += avgRowScore;
          scoredRows++;
        }
      } else if (i == 1) {
        final angle = _normalizeAngleValue(
          '$rawNum${unitCh == 'G' ? ' G' : ''}',
        );
        if (angle != null && angle.isNotEmpty) {
          ha = angle;
          if (isHaLabel || unitCh == 'G') matchedLabels++;
          scoreSum += avgRowScore;
          scoredRows++;
        }
      } else if (i == 2) {
        final normalized =
            _normalizeDistanceValue(rawNum, allowNegative: false);
        if (normalized != null) {
          hd = normalized;
          if (isHdLabel || unitCh == 'm') matchedLabels++;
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

  _DotMatrixOutcome _tryNikonDotMatrixWithCache(img.Image src) {
    final sw = math.max(1, src.width);
    final sh = math.max(1, src.height);

    _DotMatrixResult? best;
    _BinaryLcdImage? primaryBinary;

    // Helper evaluates a single ROI computing CLAHE only ONCE and testing likely polarity first.
    _DotMatrixResult? evalCandidate(
      int rx,
      int ry,
      int rw,
      int rh, {
      bool cachePrimary = false,
    }) {
      if (rw < 120 || rh < 50) return null;
      final clahe = _extractClaheDataFromRegion(
        src,
        rx,
        ry,
        rw,
        rh,
        targetW: 960,
      );
      final firstInvert = clahe.avgRawLum < 92.0;

      for (final invert in [firstInvert, !firstInvert]) {
        final lcd = _binarizeClaheGray(
          clahe.claheGray,
          clahe.width,
          clahe.height,
          ratio: 0.87,
          invertPolarity: invert,
        );
        if (cachePrimary && primaryBinary == null) {
          primaryBinary = lcd;
        }
        final res = _tryReadNikonDotMatrixBinary(lcd);
        if (res == null) continue;

        final complete = _isCompleteReading(res.reading);
        if (complete && res.confidence >= 0.72) {
          if (cachePrimary) primaryBinary = lcd;
          return res;
        }
        final curBest = best;
        if (curBest == null ||
            res.matchedLabels > curBest.matchedLabels ||
            (res.matchedLabels == curBest.matchedLabels &&
                res.confidence > curBest.confidence)) {
          best = res;
        }
      }
      return null;
    }

    // 1. Primary whole-crop ROI (camera burst is already cropped to the orange LCD frame)
    final directHit = evalCandidate(0, 0, sw, sh, cachePrimary: true);
    if (directHit != null) {
      return _DotMatrixOutcome(
        reading: directHit.reading,
        primaryBinary: primaryBinary,
      );
    }

    // 2. Auto-detected bright LCD box inside dark Nikon bezel (ideal for uncropped gallery photos)
    final detectedBox = _detectBrightLcdBox(src);
    if (detectedBox != null) {
      final boxHit = evalCandidate(
        detectedBox[0],
        detectedBox[1],
        detectedBox[2],
        detectedBox[3],
      );
      if (boxHit != null) {
        return _DotMatrixOutcome(
          reading: boxHit.reading,
          primaryBinary: primaryBinary,
        );
      }
    }

    // 3. Geometric fallback ROIs if uncropped photo still didn't lock
    final fallbackCandidates = sh >= sw
        ? <List<int>>[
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
          ]
        : <List<int>>[
            [
              (sw * 0.12).round(),
              (sh * 0.18).round(),
              (sw * 0.76).round(),
              (sh * 0.64).round(),
            ],
          ];

    for (final c in fallbackCandidates) {
      final hit = evalCandidate(c[0], c[1], c[2], c[3]);
      if (hit != null) {
        return _DotMatrixOutcome(
          reading: hit.reading,
          primaryBinary: primaryBinary,
        );
      }
    }

    final finalBest = best;
    if (finalBest != null &&
        finalBest.matchedLabels >= 2 &&
        finalBest.confidence >= 0.68 &&
        !finalBest.reading.isEmpty) {
      return _DotMatrixOutcome(
        reading: finalBest.reading,
        primaryBinary: primaryBinary,
      );
    }
    return _DotMatrixOutcome(primaryBinary: primaryBinary);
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

  Uint8List? _encodeAdaptivePreprocessed(
    img.Image oriented, {
    _BinaryLcdImage? cachedBinary,
  }) {
    try {
      final lcd = cachedBinary ??
          _buildAdaptiveBinaryFromRegion(
            oriented,
            0,
            0,
            oriented.width,
            oriented.height,
            ratio: 0.87,
            targetW: 960,
          );
      final outImg = _renderAdaptiveDilatedImage(lcd, pad: 28);
      return Uint8List.fromList(img.encodePng(outImg));
    } catch (_) {
      return null;
    }
  }

  Uint8List? _preprocessForScreen(
    img.Image oriented,
    DistoModel model, {
    required bool binary,
  }) {
    try {
      var processed = oriented;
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

      // Apply CLAHE before both grayscale contrast enhancement and Otsu binarization
      final w = processed.width;
      final h = processed.height;
      final total = w * h;
      final rawGray = Uint8List(total);
      var gIdx = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          rawGray[gIdx++] = processed.getPixel(x, y).r.toInt().clamp(0, 255);
        }
      }
      final claheGray = _applyClahe(rawGray, w, h);

      if (!binary) {
        gIdx = 0;
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final v = claheGray[gIdx++];
            processed.setPixelRgba(x, y, v, v, v, 255);
          }
        }
        final contrast = model == DistoModel.classic ? 1.25 : 1.15;
        processed = img.adjustColor(processed, contrast: contrast);
      } else {
        final hist = List<int>.filled(256, 0);
        var sum = 0;
        for (var i = 0; i < total; i++) {
          final lum = claheGray[i];
          hist[lum]++;
          sum += lum;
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
        for (final lum in claheGray) {
          if (lum < threshold) darkCount++;
        }
        // If majority of pixels are dark (light backlit segments on dark background),
        // invert polarity so digits are always solid black on uniform white.
        final invert = darkCount > total * 0.55;

        var idx = 0;
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final isDark = claheGray[idx++] < threshold;
            final black = invert ? !isDark : isDark;
            final v = black ? 0 : 255;
            processed.setPixelRgba(x, y, v, v, v, 255);
          }
        }
      }

      return Uint8List.fromList(img.encodeJpg(processed, quality: 92));
    } catch (_) {
      return null;
    }
  }

  /// Crops horizontal bands for Rows 1-3 (VD, HA, HD) with generous bottom margin
  /// so the decimal point '.' is never clipped, strictly excluding Row 4 (MSR).
  _ScreenBandBytes? _cropScreenBands(img.Image oriented) {
    try {
      final w = oriented.width;
      final h = oriented.height;
      if (w <= 100 || h <= 60) return null;

      Uint8List encodeBand(double topPct, double bottomPct) {
        final cropY = (h * topPct).floor().clamp(0, math.max(0, h - 1)).toInt();
        final cropH =
            ((h * (bottomPct - topPct)).ceil()).clamp(1, h - cropY).toInt();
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
        return Uint8List.fromList(img.encodePng(rendered));
      }

      return _ScreenBandBytes(
        vdBytes: encodeBand(0.04, 0.36),
        haBytes: encodeBand(0.28, 0.62),
        hdBytes: encodeBand(0.50, 0.86),
      );
    } catch (_) {
      return null;
    }
  }

  String _extractSingleDistance(
    OcrRecognizedResult res, {
    required bool allowNegative,
  }) {
    for (final line in res.lines) {
      final parsed = _normalizeDistanceValue(
        line.text,
        allowNegative: allowNegative,
      );
      if (parsed != null && parsed.isNotEmpty) {
        return parsed;
      }
    }
    if (res.fullText.trim().isNotEmpty) {
      for (final raw in res.fullText.split(RegExp(r'\r?\n'))) {
        final parsed = _normalizeDistanceValue(
          raw,
          allowNegative: allowNegative,
        );
        if (parsed != null && parsed.isNotEmpty) {
          return parsed;
        }
      }
    }
    return '';
  }

  String _extractSingleAngle(OcrRecognizedResult res) {
    for (final line in res.lines) {
      final parsed = _normalizeAngleValue(line.text);
      if (parsed != null && parsed.isNotEmpty) {
        return parsed;
      }
    }
    if (res.fullText.trim().isNotEmpty) {
      for (final raw in res.fullText.split(RegExp(r'\r?\n'))) {
        final parsed = _normalizeAngleValue(raw);
        if (parsed != null && parsed.isNotEmpty) {
          return parsed;
        }
      }
    }
    return '';
  }

  _ParsedPass _parseRecognized(OcrRecognizedResult recognized) {
    final rawLines = [...recognized.lines]
      ..sort((a, b) => a.centerY.compareTo(b.centerY));

    var orderedTexts = rawLines.map((l) => l.text).toList();
    if (orderedTexts.isEmpty && recognized.fullText.trim().isNotEmpty) {
      orderedTexts = recognized.fullText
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

  String _filterAllowedOcrChars(String raw) {
    return raw.replaceAll(
      RegExp(r'''[^0-9.,+\-cCgGmMoO°º˚*'"’‘`”″“vVdDhHaAuUyY:;\s]'''),
      '',
    );
  }

  String? _normalizeAngleValue(String raw) {
    var cleaned = _filterAllowedOcrChars(raw)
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

    // Gon angle (0.0000 G to 399.9999 G), tolerant of OCR-corrupted trailing G/6/C.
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
    final cleaned = _filterAllowedOcrChars(raw)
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
    final maxAllowed = allowNegative ? 999.999 : 9999.999;
    final decMatch = RegExp(
      r'(?:^|[^\d])([+-]?\d{1,4}\.\d{1,3})(?!\d)',
    ).firstMatch(cleaned);
    if (decMatch != null) {
      final token = decMatch.group(1)!;
      final val = double.tryParse(token);
      if (val != null &&
          val.abs() <= maxAllowed &&
          (allowNegative || val >= 0)) {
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
      if (val != null &&
          val.abs() <= maxAllowed &&
          (allowNegative || val >= 0)) {
        return allowNegative
            ? token
            : token.replaceFirst(RegExp(r'^[+-]'), '');
      }
    }

    return null;
  }

  Future<void> dispose() => disposeOcrEngine();
}

class _ScreenBandBytes {
  const _ScreenBandBytes({
    this.vdBytes,
    this.haBytes,
    this.hdBytes,
  });
  final Uint8List? vdBytes;
  final Uint8List? haBytes;
  final Uint8List? hdBytes;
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
