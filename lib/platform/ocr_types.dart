class OcrLineBox {
  const OcrLineBox({
    required this.text,
    required this.centerY,
  });

  final String text;
  final double centerY;
}

class OcrRecognizedResult {
  const OcrRecognizedResult({
    this.fullText = '',
    this.lines = const [],
  });

  final String fullText;
  final List<OcrLineBox> lines;
}
