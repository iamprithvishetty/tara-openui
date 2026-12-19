import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'round_theme.dart';

/// A 270 degree arc dial: a dim track from lower left, over the top, to lower
/// right, filled from the start up to [fraction] in [color]. An optional
/// [markerColor] dot sits on the fill's tip.
class ArcDial extends StatelessWidget {
  const ArcDial({
    super.key,
    required this.fraction,
    required this.color,
    this.size = 110,
    this.markerColor,
    this.child,
  });

  /// How far the arc fills, 0..1.
  final double fraction;

  /// Fill colour.
  final Color color;

  /// Width and height.
  final double size;

  /// Colour of the dot on the fill's tip; null for none.
  final Color? markerColor;

  /// Centre content.
  final Widget? child;

  /// Where the sweep starts (135 degrees, lower left) and how far it goes.
  static const double startAngle = 3 * math.pi / 4;
  static const double sweepAngle = 3 * math.pi / 2;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _ArcDialPainter(
                fraction.clamp(0.0, 1.0).toDouble(), color, markerColor),
          ),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class _ArcDialPainter extends CustomPainter {
  _ArcDialPainter(this.fraction, this.color, this.markerColor);

  final double fraction;
  final Color color;
  final Color? markerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.08;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - stroke / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    Paint arc(Color c, StrokeCap cap) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = cap
      ..color = c;

    canvas.drawArc(rect, ArcDial.startAngle, ArcDial.sweepAngle, false,
        arc(RoundTheme.dialTrack, StrokeCap.round));

    // The fixed start is rounded, the moving tip is flat.
    final fill = ArcDial.sweepAngle * fraction;
    if (fill > 1e-3) {
      canvas.drawArc(
          rect, ArcDial.startAngle, fill, false, arc(color, StrokeCap.butt));
      final startPt = Offset(
        center.dx + radius * math.cos(ArcDial.startAngle),
        center.dy + radius * math.sin(ArcDial.startAngle),
      );
      canvas.drawCircle(startPt, stroke / 2, Paint()..color = color);
    }

    final marker = markerColor;
    if (marker != null && fraction > 1e-3) {
      final a = ArcDial.startAngle + ArcDial.sweepAngle * fraction;
      final pos = Offset(
          center.dx + radius * math.cos(a), center.dy + radius * math.sin(a));
      canvas.drawCircle(pos, stroke * 0.62, Paint()..color = marker);
    }
  }

  @override
  bool shouldRepaint(_ArcDialPainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.markerColor != markerColor;
}
