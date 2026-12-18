// lib/src/features/legal/consent_signature.dart

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

/// Size of the stored signature image, in pixels.
const double kSignatureImageWidth = 400;
const double kSignatureImageHeight = 200;

/// Blank space kept around the signature inside the image, in pixels.
const double kSignatureImageMargin = 8;

/// Renders the strokes of a consent signature pad as a 400 × 200 PNG on a
/// white background, base64-encoded. Returns null when there are no strokes.
///
/// The strokes come in the pad's own coordinates, and the pad is as wide as
/// the screen allows: about 300 px on a phone, more on a tablet or the web,
/// and a finger that leaves the pad keeps drawing outside it. So the
/// signature is centred in the image and, only when it does not fit, scaled
/// down evenly until it does: no part of it is cut off, and it is never
/// enlarged.
///
/// The registration step and the edit guardian sheet both use it, so a
/// guardian's signature is stored the same way wherever the consent is given.
Future<String?> signatureStrokesToPngBase64(List<List<Offset>> strokes) async {
  if (strokes.isEmpty) return null;
  const w = kSignatureImageWidth, h = kSignatureImageHeight;
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  final paint = Paint()
    ..color = const Color(0xFF1A1A2E)
    ..strokeWidth = 2.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  final drawable = strokes.where((s) => s.length >= 2).toList();
  final bounds = _boundsOf(drawable);
  if (bounds != null) {
    const room = Size(
      w - 2 * kSignatureImageMargin,
      h - 2 * kSignatureImageMargin,
    );
    final scale = math.min(
      1.0,
      math.min(
        bounds.width == 0 ? 1.0 : room.width / bounds.width,
        bounds.height == 0 ? 1.0 : room.height / bounds.height,
      ),
    );
    // Centre of the signature onto the centre of the image. The points are
    // moved, not the canvas, so the line keeps its width when scaled down.
    Offset place(Offset p) =>
        (p - bounds.center) * scale + const Offset(w / 2, h / 2);
    for (final stroke in drawable) {
      final start = place(stroke[0]);
      final path = Path()..moveTo(start.dx, start.dy);
      for (int i = 1; i < stroke.length; i++) {
        final next = place(stroke[i]);
        path.lineTo(next.dx, next.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final byteData = await image.toByteData(format: ImageByteFormat.png);
  if (byteData == null) return null;
  return base64Encode(byteData.buffer.asUint8List());
}

/// The smallest rectangle holding every point of [strokes], or null when
/// there are none.
Rect? _boundsOf(List<List<Offset>> strokes) {
  double? left, top, right, bottom;
  for (final stroke in strokes) {
    for (final p in stroke) {
      left = left == null ? p.dx : math.min(left, p.dx);
      top = top == null ? p.dy : math.min(top, p.dy);
      right = right == null ? p.dx : math.max(right, p.dx);
      bottom = bottom == null ? p.dy : math.max(bottom, p.dy);
    }
  }
  if (left == null) return null;
  return Rect.fromLTRB(left, top!, right!, bottom!);
}
