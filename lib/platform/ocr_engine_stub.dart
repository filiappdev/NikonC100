import 'dart:typed_data';
import 'ocr_types.dart';

Future<OcrRecognizedResult> recognizeTextFromImageBytes(
  Uint8List imageBytes, {
  String ext = 'png',
}) async =>
    const OcrRecognizedResult();

Future<void> disposeOcrEngine() async {}
