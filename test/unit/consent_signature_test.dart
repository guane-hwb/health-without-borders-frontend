// test/unit/consent_signature_test.dart

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/features/legal/consent_signature.dart';

/// The rectangle of dark ("ink") pixels in a signature PNG, or null when the
/// image is blank.
Future<ui.Rect?> inkBounds(String base64Png) async {
  final codec = await ui.instantiateImageCodec(base64Decode(base64Png));
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  int? left, top, right, bottom;
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      if (rgba.getUint8((y * image.width + x) * 4) >= 128) continue;
      left = left == null || x < left ? x : left;
      right = right == null || x > right ? x : right;
      top ??= y;
      bottom = y;
    }
  }
  if (left == null) return null;
  return ui.Rect.fromLTRB(
    left.toDouble(),
    top!.toDouble(),
    right!.toDouble(),
    bottom!.toDouble(),
  );
}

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

  group('signatureStrokesToPngBase64 — la firma nunca se recorta', () {
    test('una firma más ancha que la imagen (pad de 564 px en la web) cabe '
        'entera', () async {
      final ink = (await inkBounds(
        (await signatureStrokesToPngBase64(const [
          [Offset(20, 60), Offset(300, 100), Offset(560, 40)],
        ]))!,
      ))!;

      // 540 px wide, scaled down into the 384 px between the margins.
      expect(ink.left, lessThanOrEqualTo(12));
      expect(ink.right, greaterThanOrEqualTo(388));
      expect(ink.right, lessThan(400));
    });

    test('una firma más alta que la imagen se reduce sin deformarse', () async {
      final ink = (await inkBounds(
        (await signatureStrokesToPngBase64(const [
          [Offset(100, 0), Offset(100, 400), Offset(200, 400)],
        ]))!,
      ))!;

      expect(ink.top, lessThanOrEqualTo(12));
      expect(ink.bottom, greaterThanOrEqualTo(188));
      // An L 100 × 400, scaled by 184 / 400: its foot is about 46 px wide.
      // Cut off instead of scaled, only the upright would show (≈ 2 px).
      expect(ink.width, inInclusiveRange(42, 52));
    });

    test('una firma que cabe conserva su tamaño y queda centrada', () async {
      final ink = (await inkBounds(
        (await signatureStrokesToPngBase64(const [
          [Offset(100, 50), Offset(200, 90)],
        ]))!,
      ))!;

      // 100 × 40, not enlarged, centred on (200, 100).
      expect(ink.width, inInclusiveRange(98, 106));
      expect(ink.height, inInclusiveRange(38, 46));
      expect(ink.center.dx, closeTo(200, 3));
      expect(ink.center.dy, closeTo(100, 3));
    });

    test(
      'un trazo que sale del recuadro (coordenadas negativas) se ve',
      () async {
        final ink = (await inkBounds(
          (await signatureStrokesToPngBase64(const [
            [Offset(-50, -20), Offset(100, 60)],
          ]))!,
        ))!;

        expect(ink.width, inInclusiveRange(148, 156));
        expect(ink.left, greaterThanOrEqualTo(8 - 2));
        expect(ink.top, greaterThanOrEqualTo(8 - 2));
      },
    );

    test('solo trazos de un punto: imagen en blanco', () async {
      expect(
        await inkBounds(
          (await signatureStrokesToPngBase64(const [
            [Offset(5, 5)],
          ]))!,
        ),
        isNull,
      );
    });
  });
}
