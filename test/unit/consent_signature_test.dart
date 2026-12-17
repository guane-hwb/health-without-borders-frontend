// test/unit/consent_signature_test.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/features/legal/consent_signature.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('signatureStrokesToPngBase64', () {
    test('sin trazos devuelve null', () async {
      expect(await signatureStrokesToPngBase64(const []), isNull);
    });

    test('con trazos devuelve un PNG de 400 × 200 en base64', () async {
      final png = base64Decode(
        (await signatureStrokesToPngBase64(const [
          [Offset(10, 10), Offset(120, 80), Offset(200, 40)],
        ]))!,
      );

      const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      expect(png.sublist(0, 8), pngSignature);
      // IHDR: width and height, big-endian, at bytes 16–23.
      final header = ByteData.sublistView(png, 16, 24);
      expect(header.getUint32(0), 400);
      expect(header.getUint32(4), 200);
    });

    test('un trazo de un solo punto no rompe el dibujo', () async {
      expect(
        await signatureStrokesToPngBase64(const [
          [Offset(5, 5)],
        ]),
        isNotNull,
      );
    });
  });
}
