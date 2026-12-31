import 'dart:typed_data';

Future<void> saveBytesImpl({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  throw UnsupportedError('File saving is unavailable on this platform.');
}
