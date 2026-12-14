// lib/src/shared/file_download/file_download.dart
//
// Saves a file the user asked for. Only the web can do it today: phones would
// need a sharing plugin, which the project chose not to add (2026-12-11).

export 'file_download_stub.dart'
    if (dart.library.js_interop) 'file_download_web.dart';
