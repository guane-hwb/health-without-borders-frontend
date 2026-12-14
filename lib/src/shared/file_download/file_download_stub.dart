// lib/src/shared/file_download/file_download_stub.dart

import 'dart:typed_data';

/// Whether this platform can save a file with [downloadFile].
const bool canDownloadFiles = false;

/// Not available outside the web.
void downloadFile(String fileName, Uint8List bytes, String mimeType) {
  throw UnsupportedError('File downloads are only available on the web.');
}
