import 'dart:js_interop';
import 'dart:typed_data';
import 'ocr_types.dart';

extension type _JsOcrLine._(JSObject _) implements JSObject {
  external JSString get text;
  external JSNumber get centerY;
}

extension type _JsOcrResult._(JSObject _) implements JSObject {
  external JSString get fullText;
  external JSArray<_JsOcrLine> get lines;
}

@JS('rilievoRunOcr')
external JSPromise<_JsOcrResult> _rilievoRunOcr(JSUint8Array bytes);

Future<OcrRecognizedResult> recognizeTextFromImageBytes(
  Uint8List imageBytes, {
  String ext = 'png',
}) async {
  if (imageBytes.isEmpty) return const OcrRecognizedResult();
  try {
    final res = await _rilievoRunOcr(imageBytes.toJS).toDart;
    final jsLines = res.lines.toDart;
    final lines = <OcrLineBox>[
      for (final line in jsLines)
        if (line.text.toDart.trim().isNotEmpty)
          OcrLineBox(
            text: line.text.toDart.trim(),
            centerY: line.centerY.toDartDouble,
          ),
    ];
    return OcrRecognizedResult(
      fullText: res.fullText.toDart,
      lines: lines,
    );
  } catch (_) {
    return const OcrRecognizedResult();
  }
}

Future<void> disposeOcrEngine() async {}
