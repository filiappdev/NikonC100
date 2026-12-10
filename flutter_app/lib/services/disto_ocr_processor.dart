import 'dart:io';
import 'dart:math' as math;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/survey_models.dart';

class DistoOcrProcessor {
  TextRecognizer? _recognizer;

  TextRecognizer get recognizer =>
      _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

  Future<String?> extractMeasure(String imagePath, DistoModel model) async {
    final prep = await _preprocessForDisto(imagePath, model);
    final imgHeight = prep?.imageHeight ?? 0.0;
    try {
      _OcrCandidate? fromEnhanced;
      if (prep != null) {
        final enhancedResult =
            await recognizer.processImage(InputImage.fromFilePath(prep.path));
        fromEnhanced = _parseBestDistoNumber(enhancedResult, imgHeight);
        if (fromEnhanced != null && fromEnhanced.decimals >= 2) {
          return fromEnhanced.value;
        }
      }

      final originalResult =
          await recognizer.processImage(InputImage.fromFilePath(imagePath));
      final fromOriginal = _parseBestDistoNumber(originalResult, imgHeight);

      if (fromEnhanced == null) return fromOriginal?.value;
      if (fromOriginal == null) return fromEnhanced.value;
      return fromOriginal.score > fromEnhanced.score
          ? fromOriginal.value
          : fromEnhanced.value;
    } finally {
      if (prep != null) {
        try {
          await File(prep.path).delete();
        } catch (_) {}
      }
    }
  }

  Future<_PreprocessResult?> _preprocessForDisto(
    String srcPath,
    DistoModel model,
  ) async {
    final file = File(srcPath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    var processed = decoded;
    if (model == DistoModel.classic) {
      processed = img.grayscale(processed);
      processed = img.adjustColor(processed, contrast: 1.65);
    } else {
      processed = img.adjustColor(processed, contrast: 1.35);
    }

    final tmpDir = await getTemporaryDirectory();
    final outPath = p.join(
      tmpDir.path,
      'ocr_pre_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await File(outPath).writeAsBytes(img.encodeJpg(processed, quality: 92));
    return _PreprocessResult(outPath, decoded.height.toDouble());
  }

  String _cleanNumericLine(String raw) {
    return raw
        .replaceAll(',', '.')
        .replaceAll('O', '0')
        .replaceAll('o', '0')
        .replaceAllMapped(
          RegExp(r'(\d)\s*\.\s*(\d)'),
          (m) => '${m.group(1)}.${m.group(2)}',
        )
        .replaceAll(RegExp(r'[mM]'), ' ')
        .trim();
  }

  _OcrCandidate? _parseBestDistoNumber(
    RecognizedText recognized,
    double imageHeight,
  ) {
    final decimalRegex = RegExp(r'\d+\.\d{1,4}');
    final intRegex = RegExp(r'\d+');

    final rawDecimals = <_RawOcrMatch>[];
    final rawInts = <_RawOcrMatch>[];
    var maxLineBottom = 1.0;

    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        final box = line.boundingBox;
        maxLineBottom = math.max(maxLineBottom, box.bottom);
        final cleaned =
            _cleanNumericLine(line.text).replaceAll(RegExp(r'\s+'), '');
        if (cleaned.isEmpty) continue;

        final boxHeight = math.max(4.0, box.height);
        final centerY = box.center.dy;

        final decMatches = decimalRegex.allMatches(cleaned).toList();
        if (decMatches.isNotEmpty) {
          for (final match in decMatches) {
            final v = match.group(0)!;
            final dotIdx = v.indexOf('.');
            final decimals = dotIdx >= 0 ? v.length - dotIdx - 1 : 0;
            rawDecimals.add(_RawOcrMatch(v, decimals, boxHeight, centerY));
          }
        } else {
          for (final match in intRegex.allMatches(cleaned)) {
            rawInts.add(_RawOcrMatch(match.group(0)!, 0, boxHeight, centerY));
          }
        }
      }
    }

    final safeImgH = math.max(1.0, math.max(imageHeight, maxLineBottom));
    final pool = rawDecimals.isNotEmpty ? rawDecimals : rawInts;

    if (pool.isNotEmpty) {
      final maxHeight = pool.fold<double>(
        1.0,
        (acc, item) => math.max(acc, item.boxHeight),
      );
      final candidates = pool.map((item) {
        final sizeRatio = item.boxHeight / maxHeight;
        final bottomRatio = (item.centerY / safeImgH).clamp(0.0, 1.0);
        final decimalBonus =
            item.decimals >= 2 ? 0.18 : (item.decimals == 1 ? 0.08 : 0.0);
        final score = 0.55 * sizeRatio + 0.45 * bottomRatio + decimalBonus;
        return _OcrCandidate(item.value, score, item.decimals);
      }).toList()
        ..sort((a, b) => b.score.compareTo(a.score));

      return candidates.first;
    }

    final normalizedFull =
        _cleanNumericLine(recognized.text).replaceAll(RegExp(r'\s+'), '');
    final decFallback = decimalRegex.allMatches(normalizedFull).toList();
    if (decFallback.isNotEmpty) {
      final last = decFallback.last.group(0)!;
      final dotIdx = last.indexOf('.');
      final decimals = dotIdx >= 0 ? last.length - dotIdx - 1 : 0;
      return _OcrCandidate(last, 0.2, decimals);
    }

    final intFallback = intRegex.allMatches(normalizedFull).toList();
    if (intFallback.isNotEmpty) {
      return _OcrCandidate(intFallback.last.group(0)!, 0.05, 0);
    }
    return null;
  }

  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}

class _PreprocessResult {
  const _PreprocessResult(this.path, this.imageHeight);
  final String path;
  final double imageHeight;
}

class _RawOcrMatch {
  const _RawOcrMatch(this.value, this.decimals, this.boxHeight, this.centerY);
  final String value;
  final int decimals;
  final double boxHeight;
  final double centerY;
}

class _OcrCandidate {
  const _OcrCandidate(this.value, this.score, this.decimals);
  final String value;
  final double score;
  final int decimals;
}
