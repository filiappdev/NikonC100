import 'dart:js_interop';
import 'dart:typed_data';
import 'package:flutter/widgets.dart';

extension type _JsIdbEntry._(JSObject _) implements JSObject {
  external JSString get key;
  external JSUint8Array get bytes;
}

@JS('rilievoIdbLoadAll')
external JSPromise<JSArray<_JsIdbEntry>> _rilievoIdbLoadAll();

@JS('rilievoIdbPut')
external JSPromise<JSAny?> _rilievoIdbPut(JSString key, JSUint8Array bytes);

@JS('rilievoIdbDelete')
external JSPromise<JSAny?> _rilievoIdbDelete(JSString key);

int _seq = 0;
final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};

Future<void> initMediaStore() async {
  try {
    final entries = (await _rilievoIdbLoadAll().toDart).toDart;
    for (final entry in entries) {
      final key = entry.key.toDart;
      if (key.isNotEmpty) {
        _memoryCache[key] = entry.bytes.toDart;
      }
    }
  } catch (_) {
    // Fallback gracefully to in-memory photo cache if IndexedDB is restricted.
  }
}

bool mediaExistsSync(String? path) =>
    path != null && path.isNotEmpty && _memoryCache.containsKey(path);

Future<bool> mediaExists(String? path) async => mediaExistsSync(path);

Future<Uint8List?> readMediaBytes(String? path) async {
  if (path == null || path.isEmpty) return null;
  return _memoryCache[path];
}

Future<String> writeMediaBytes(
  Uint8List bytes, {
  required String prefix,
  String ext = 'jpg',
  bool temporary = false,
}) async {
  _seq++;
  final key =
      'mem://${temporary ? 'tmp' : 'photos'}/${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_seq.$ext';
  _memoryCache[key] = bytes;
  if (!temporary) {
    try {
      await _rilievoIdbPut(key.toJS, bytes.toJS).toDart;
    } catch (_) {}
  }
  return key;
}

Future<void> deleteMediaIfExists(String? path) async {
  if (path == null || path.isEmpty) return;
  _memoryCache.remove(path);
  try {
    await _rilievoIdbDelete(path.toJS).toDart;
  } catch (_) {}
}

Widget buildMediaImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  final bytes = _memoryCache[path];
  if (bytes == null) {
    return SizedBox(width: width, height: height);
  }
  return Image.memory(
    bytes,
    width: width,
    height: height,
    fit: fit,
    gaplessPlayback: true,
  );
}
