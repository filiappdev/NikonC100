export 'ocr_engine_stub.dart'
    if (dart.library.io) 'ocr_engine_io.dart'
    if (dart.library.js_interop) 'ocr_engine_web.dart';
