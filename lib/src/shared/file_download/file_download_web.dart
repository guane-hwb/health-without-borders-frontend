// lib/src/shared/file_download/file_download_web.dart

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Whether this platform can save a file with [downloadFile].
const bool canDownloadFiles = true;

/// Hands [bytes] to the browser as a download named [fileName].
void downloadFile(String fileName, Uint8List bytes, String mimeType) {
  final web.Blob blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final String url = web.URL.createObjectURL(blob);
  final web.HTMLAnchorElement anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
