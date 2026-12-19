import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// A stand-in camera still for `CameraPeek`: a pan seen from above, drawn
/// once and encoded as PNG. A real app returns its camera's latest JPEG.
Future<Uint8List?> drawPanFrame() async {
  const size = 240.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const c = Offset(size / 2, size / 2);
  canvas.drawRect(const Rect.fromLTWH(0, 0, size, size),
      Paint()..color = const Color(0xFF2A2724));
  // Burner grate.
  final grate = Paint()
    ..color = const Color(0xFF15130F)
    ..strokeWidth = 10;
  for (var i = 0; i < 4; i++) {
    final a = i * math.pi / 4;
    final d = Offset(math.cos(a), math.sin(a)) * size;
    canvas.drawLine(c - d, c + d, grate);
  }
  // Pan, oil and a few cumin seeds.
  canvas.drawCircle(c, 92, Paint()..color = const Color(0xFF3B3B3E));
  canvas.drawCircle(
      c,
      78,
      Paint()
        ..shader = ui.Gradient.radial(c, 78, const [
          Color(0xFFD9A441),
          Color(0xFF9C6A22),
        ]));
  final seed = Paint()..color = const Color(0xFF4A3218);
  final rnd = math.Random(7);
  for (var i = 0; i < 18; i++) {
    final r = 60 * math.sqrt(rnd.nextDouble());
    final a = rnd.nextDouble() * 2 * math.pi;
    final p = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(rnd.nextDouble() * math.pi);
    canvas.drawOval(const Rect.fromLTWH(-4, -1.5, 8, 3), seed);
    canvas.restore();
  }
  final image =
      await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data?.buffer.asUint8List();
}
