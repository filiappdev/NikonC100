import 'dart:io';
import 'dart:typed_data';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'ocr_types.dart';

TextRecognizer? _recognizer;
int _ocrSeq = 0;

TextRecognizer _getRecognizer() =>
    _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

Future<OcrRecognizedResult> recognizeTextFromImageBytes(
  Uint8List imageBytes, {
  String ext = 'png',
}) async {
  if (imageBytes.isEmpty) return const OcrRecognizedResult();
  final tmpDir = await getTemporaryDirectory();
  _ocrSeq++;
  final tmpPath = p.join(
    tmpDir.path,
    'disto_ocr_${DateTime.now().microsecondsSinceEpoch}_$_ocrSeq.$ext',
  );
  final tmpFile = File(tmpPath);
  try {
    await tmpFile.writeAsBytes(imageBytes, flush: true);
    final res = await _getRecognizer().processImage(
      InputImage.fromFilePath(tmpPath),
    );
    final lines = <OcrLineBox>[];
    for (final block in res.blocks) {
      for (final line in block.lines) {
        final t = line.text.trim();
        if (t.isNotEmpty) {
          lines.add(
            OcrLineBox(
              text: t,
              centerY: line.boundingBox.center.dy,
            ),
          );
        }
      }
    }
    return OcrRecognizedResult(fullText: res.text, lines: lines);
  } catch (_) {
    return const OcrRecognizedResult();
  } finally {
    try {
      if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
    } catch (_) {}
  }
}

Future<void> disposeOcrEngine() async {
  await _recognizer?.close();
  _recognizer = null;
}
