// lib/src/features/legal/consent_signature.dart

import 'dart:convert';
import 'dart:ui';

/// Renders the strokes of a consent signature pad as a 400 × 200 PNG on a
/// white background, base64-encoded. Returns null when there are no strokes.
///
/// The registration step and the edit guardian sheet both use it, so a
/// guardian's signature is stored the same way wherever the consent is given.
Future<String?> signatureStrokesToPngBase64(List<List<Offset>> strokes) async {
  if (strokes.isEmpty) return null;
  const w = 400.0, h = 200.0;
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
  for (final stroke in strokes) {
    if (stroke.length < 2) continue;
    final path = Path()..moveTo(stroke[0].dx, stroke[0].dy);
    for (int i = 1; i < stroke.length; i++) {
      path.lineTo(stroke[i].dx, stroke[i].dy);
    }
    canvas.drawPath(path, paint);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final byteData = await image.toByteData(format: ImageByteFormat.png);
  if (byteData == null) return null;
  return base64Encode(byteData.buffer.asUint8List());
}
