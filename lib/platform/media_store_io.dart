import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

int _seq = 0;

Future<void> initMediaStore() async {}

bool mediaExistsSync(String? path) {
  if (path == null || path.isEmpty) return false;
  return File(path).existsSync();
}

Future<bool> mediaExists(String? path) async {
  if (path == null || path.isEmpty) return false;
  return File(path).exists();
}

Future<Uint8List?> readMediaBytes(String? path) async {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<String> writeMediaBytes(
  Uint8List bytes, {
  required String prefix,
  String ext = 'jpg',
  bool temporary = false,
}) async {
  _seq++;
  final Directory baseDir;
  if (temporary) {
    baseDir = await getTemporaryDirectory();
  } else {
    final docs = await getApplicationDocumentsDirectory();
    baseDir = Directory(p.join(docs.path, 'rilievo_photos'));
    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
  }
  final outPath = p.join(
    baseDir.path,
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_seq.$ext',
  );
  await File(outPath).writeAsBytes(bytes, flush: true);
  return outPath;
}

Future<void> deleteMediaIfExists(String? path) async {
  if (path == null || path.isEmpty) return;
  try {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  } catch (_) {
    // ignore deletion errors
  }
}

Widget buildMediaImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  return Image.file(
    File(path),
    width: width,
    height: height,
    fit: fit,
  );
}
