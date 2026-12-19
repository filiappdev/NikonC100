import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'export_types.dart';

Future<void> deliverExportFiles({
  required List<ExportOutputFile> files,
  required String subject,
}) async {
  if (files.isEmpty) return;
  final tempDir = await getTemporaryDirectory();
  final exportsDir = Directory(p.join(tempDir.path, 'exports'));
  if (!await exportsDir.exists()) {
    await exportsDir.create(recursive: true);
  }

  final xFiles = <XFile>[];
  for (final item in files) {
    final outFile = File(p.join(exportsDir.path, item.filename));
    await outFile.writeAsBytes(item.bytes, flush: true);
    xFiles.add(XFile(outFile.path, mimeType: item.mimeType));
  }
  await Share.shareXFiles(xFiles, subject: subject);
}
