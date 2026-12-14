// test/web/file_download_web_test.dart
//
// The web download of the statistics CSV. Runs only in a browser:
//   flutter test --platform chrome test/web/file_download_web_test.dart
@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

import 'package:health_without_borders_frontend/src/shared/file_download/file_download_web.dart';

void main() {
  test('hands the bytes to the browser as a named download', () {
    final List<web.HTMLAnchorElement> clicked = <web.HTMLAnchorElement>[];
    final JSFunction listener = ((web.Event event) {
      final web.EventTarget? target = event.target;
      if (target != null && target.isA<web.HTMLAnchorElement>()) {
        clicked.add(target as web.HTMLAnchorElement);
        event.preventDefault(); // no real file in the test browser
      }
    }).toJS;
    web.document.addEventListener('click', listener);
    addTearDown(() => web.document.removeEventListener('click', listener));

    downloadFile(
      'hwb-estadisticas_inicio_2026-07-09.csv',
      Uint8List.fromList(<int>[0xEF, 0xBB, 0xBF, 0x61]),
      'text/csv;charset=utf-8',
    );

    expect(canDownloadFiles, isTrue);
    expect(clicked.single.download, 'hwb-estadisticas_inicio_2026-07-09.csv');
    expect(clicked.single.href, startsWith('blob:'));
    expect(clicked.single.isConnected, isFalse); // removed after the click
  });
}
