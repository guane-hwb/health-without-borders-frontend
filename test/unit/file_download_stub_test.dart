// test/unit/file_download_stub_test.dart
//
// Outside the web there is no way to save a file: the screen hides the CSV
// button, and a call by mistake fails loudly instead of doing nothing.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/shared/file_download/file_download_stub.dart';

void main() {
  test('phones cannot download files', () {
    expect(canDownloadFiles, isFalse);
    expect(
      () => downloadFile('a.csv', Uint8List(0), 'text/csv'),
      throwsUnsupportedError,
    );
  });
}
