import 'dart:typed_data';

class ExportOutputFile {
  const ExportOutputFile({
    required this.filename,
    required this.mimeType,
    required this.bytes,
  });

  final String filename;
  final String mimeType;
  final Uint8List bytes;
}
