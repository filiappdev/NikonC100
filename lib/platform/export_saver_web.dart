import 'dart:js_interop';
import 'export_types.dart';

@JS('rilievoDownloadFile')
external void _rilievoDownloadFile(
  JSString filename,
  JSString mimeType,
  JSUint8Array bytes,
);

Future<void> deliverExportFiles({
  required List<ExportOutputFile> files,
  required String subject,
}) async {
  for (final item in files) {
    _rilievoDownloadFile(
      item.filename.toJS,
      item.mimeType.toJS,
      item.bytes.toJS,
    );
  }
}
