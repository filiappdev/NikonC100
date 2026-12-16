import 'dart:io';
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

class DistoOcrProcessor {
  TextRecognizer? _recognizer;

  TextRecognizer get recognizer =>
      _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

  Future<TotalStationOcrResult> extractTotalStationReading(
    String imagePath,
    DistoModel model,
  ) async {
    final bands = await _cropScreenBands(imagePath);
    final passes = <_ParsedPass>[];

    // Try OCR on cropped individual bands (VD, HA, HD)
    if (bands != null) {
      for (final bandPath in [bands.vdPath, bands.haPath, bands.hdPath]) {
        if (bandPath != null) {
          final res = await recognizer.processImage(InputImage.fromFilePath(bandPath));
          // parse individual band
          final bandParsed = _parseBandRecognized(res);
          // accumulate into temporary pass
        }
      }
    }

    final prepContrast =
        await _preprocessForScreen(imagePath, model, binary: false);
    final prepBinary =
        await _preprocessForScreen(imagePath, model, binary: true);

    try {
      if (bands != null) {
        final vdRes = bands.vdPath != null ? await recognizer.processImage(InputImage.fromFilePath(bands.vdPath!)) : null;
        final haRes = bands.haPath != null ? await recognizer.processImage(InputImage.fromFilePath(bands.haPath!)) : null;
        final hdRes = bands.hdPath != null ? await recognizer.processImage(InputImage.fromFilePath(bands.hdPath!)) : null;
        
        final vdStr = vdRes != null ? _extractSingleDistance(vdRes, isVd: true) : '';
        final haStr = haRes != null ? _extractSingleAngle(haRes) : '';
        final hdStr = hdRes != null ? _extractSingleDistance(hdRes, isVd: false) : '';
        
        if (vdStr.isNotEmpty && haStr.isNotEmpty && hdStr.isNotEmpty) {
          return TotalStationOcrResult(ha: haStr, hd: hdStr, vd: vdStr);
        }
      }

      if (prepContrast != null) {
        final res = await recognizer
            .processImage(InputImage.fromFilePath(prepContrast.path));
        final parsed = _parseRecognized(res);
        passes.add(parsed);
        if (parsed.reading.ha.isNotEmpty &&
            parsed.reading.hd.contains('.') &&
            parsed.reading.vd.contains('.') &&
            parsed.score >= 11) {
          return parsed.reading;
        }
      }

      final origRes =
          await recognizer.processImage(InputImage.fromFilePath(imagePath));
      final origParsed = _parseRecognized(origRes);
      passes.add(origParsed);
      if (origParsed.reading.ha.isNotEmpty &&
          origParsed.reading.hd.contains('.') &&
          origParsed.reading.vd.contains('.') &&
          origParsed.score >= 11) {
        return origParsed.reading;
      }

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
        ha: firstNonEmpty((r) => r.ha),
        hd: firstNonEmpty((r) => r.hd),
        vd: firstNonEmpty((r) => r.vd),
      );
    } finally {
      for (final pItem in [prepContrast, prepBinary]) {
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

  Future<_ScreenBands?> _cropScreenBands(String srcPath) async {
    try {
      final file = File(srcPath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      final oriented = img.bakeOrientation(decoded);
      final w = oriented.width;
      final h = oriented.height;

      // Estimated bounding box of Nikon C-100 LCD screen within photo
      // Typically occupying center region
      final screenX = (w * 0.12).toInt();
      final screenY = (h * 0.32).toInt();
      final screenW = (w * 0.76).toInt();
      final screenH = (h * 0.36).toInt();

      if (screenW <= 100 || screenH <= 60) return null;

      final tmpDir = await getTemporaryDirectory();
      
      // 3 horizontal bands for VD (row 1), HA (row 2), HD (row 3)
      final bandH = screenH ~/ 4;
      
      String? vdPath;
      String? haPath;
      String? hdPath;

      // VD band (top third of screen)
      final vdImg = img.copyCrop(oriented, x: screenX, y: screenY + (bandH * 0), width: screenW, height: bandH);
      final vdFile = File(p.join(tmpDir.path, 'band_vd_${DateTime.now().microsecondsSinceEpoch}.jpg'));
      await vdFile.writeAsBytes(img.encodeJpg(img.adjustColor(img.grayscale(vdImg), contrast: 1.4), quality: 92));
      vdPath = vdFile.path;

      // HA band (middle third of screen)
      final haImg = img.copyCrop(oriented, x: screenX, y: screenY + (bandH * 1), width: screenW, height: bandH);
      final haFile = File(p.join(tmpDir.path, 'band_ha_${DateTime.now().microsecondsSinceEpoch}.jpg'));
      await haFile.writeAsBytes(img.encodeJpg(img.adjustColor(img.grayscale(haImg), contrast: 1.4), quality: 92));
      haPath = haFile.path;

      // HD band (lower third of screen, above MSR bottom row)
      final hdImg = img.copyCrop(oriented, x: screenX, y: screenY + (bandH * 2), width: screenW, height: bandH);
      final hdFile = File(p.join(tmpDir.path, 'band_hd_${DateTime.now().microsecondsSinceEpoch}.jpg'));
      await hdFile.writeAsBytes(img.encodeJpg(img.adjustColor(img.grayscale(hdImg), contrast: 1.4), quality: 92));
      hdPath = hdFile.path;

      return _ScreenBands(vdPath, haPath, hdPath);
    } catch (_) {
      return null;
    }
  }

  String _extractSingleDistance(RecognizedText res, {required bool isVd}) {
    for (final block in res.blocks) {
      for (final line in block.lines) {
        final parsed = _normalizeDistanceValue(line.text);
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
          .split(RegExp(r'(?=(?:HA|HD|VD)\s*[:;])', caseSensitive: false))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty);
      expandedLines.addAll(parts);
    }

    var ha = '';
    var hd = '';
    var vd = '';
    var score = 0.0;
    final consumed = <int>{};

    for (var i = 0; i < expandedLines.length; i++) {
      final line = expandedLines[i];
      final haMatch = RegExp(
        r'^(?:H\s*[A4]|4\s*A|N\s*A)\s*[:;.\-]?\s*(.+)$',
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
        r'^(?:H\s*[DO0]|4\s*D|M\s*D)\s*[:;.\-]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (hdMatch != null && hd.isEmpty) {
        final parsed = _normalizeDistanceValue(hdMatch.group(1)!);
        if (parsed != null) {
          hd = parsed;
          score += parsed.contains('.') ? 4.0 : 2.0;
          consumed.add(i);
          continue;
        }
      }

      final vdMatch = RegExp(
        r'^(?:V\s*[DO0]|U\s*D)\s*[:;.\-]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (vdMatch != null && vd.isEmpty) {
        final parsed = _normalizeDistanceValue(vdMatch.group(1)!);
        if (parsed != null) {
          vd = parsed;
          score += parsed.contains('.') ? 4.0 : 2.0;
          consumed.add(i);
          continue;
        }
      }
    }

    if (ha.isEmpty || hd.isEmpty || vd.isEmpty) {
      if (ha.isEmpty) {
        for (var i = 0; i < expandedLines.length; i++) {
          if (consumed.contains(i)) continue;
          final ang = _normalizeAngleValue(expandedLines[i]);
          if (ang != null) {
            ha = ang;
            score += 2.5;
            consumed.add(i);
            break;
          }
        }
      }

      final distCandidates = <String>[];
      for (var i = 0; i < expandedLines.length; i++) {
        if (consumed.contains(i)) continue;
        final dist = _normalizeDistanceValue(expandedLines[i]);
        if (dist != null) {
          distCandidates.add(dist);
        }
      }

      if (hd.isEmpty && distCandidates.isNotEmpty) {
        hd = distCandidates.removeAt(0);
        score += hd.contains('.') ? 2.0 : 1.0;
      }
      if (vd.isEmpty && distCandidates.isNotEmpty) {
        vd = distCandidates.removeAt(0);
        score += vd.contains('.') ? 2.0 : 1.0;
      }
    }

    return _ParsedPass(
      TotalStationOcrResult(ha: ha, hd: hd, vd: vd),
      score,
    );
  }

  String? _normalizeAngleValue(String raw) {
    var cleaned = raw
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

    final dmsMatch = RegExp(r'''(\d{1,4})\s*[°]?\s*(\d{2})\s*['’,]\s*(\d{2})\s*"?''')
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

  String? _normalizeDistanceValue(String raw) {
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

    final decMatch = RegExp(r'[+-]?\d+\.\d{1,4}').firstMatch(cleaned);
    if (decMatch != null) return decMatch.group(0);

    final intMatch = RegExp(r'[+-]?\d+').firstMatch(cleaned);
    if (intMatch != null) return intMatch.group(0);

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

class _OcrLineBox {
  const _OcrLineBox(this.text, this.centerY);
  final String text;
  final double centerY;
}

class _ParsedPass {
  const _ParsedPass(this.reading, this.score);
  final TotalStationOcrResult reading;
  final double score;
}
