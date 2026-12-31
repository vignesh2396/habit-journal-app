import 'dart:convert';
import 'dart:typed_data';

import 'file_saver_stub.dart'
    if (dart.library.io) 'file_saver_io.dart'
    if (dart.library.js_interop) 'file_saver_web.dart';

abstract class FileSaver {
  static Future<void> saveBytes({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) =>
      saveBytesImpl(bytes: bytes, filename: filename, mimeType: mimeType);

  static Future<void> saveText({
    required String text,
    required String filename,
    required String mimeType,
  }) =>
      saveBytes(
        bytes: Uint8List.fromList(utf8.encode(text)),
        filename: filename,
        mimeType: mimeType,
      );
}
