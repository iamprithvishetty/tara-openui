import 'package:flutter/widgets.dart';

import 'round_theme.dart';

/// A round close button: a red ring and a red X on the dark ground, filled at
/// 85 % so it reads as a button while a little of the screen shows through.
class CloseCross extends StatelessWidget {
  const CloseCross({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: RoundTheme.background.withValues(alpha: 0.85),
          border: Border.all(color: RoundTheme.closeRed, width: 2),
        ),
        child: const CustomPaint(painter: _XPainter(RoundTheme.closeRed)),
      ),
    );
  }
}

class _XPainter extends CustomPainter {
  const _XPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    const r = 6.5; // arm length from the centre
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawLine(c + const Offset(-r, -r), c + const Offset(r, r), paint);
    canvas.drawLine(c + const Offset(r, -r), c + const Offset(-r, r), paint);
  }

  @override
  bool shouldRepaint(_XPainter oldDelegate) => oldDelegate.color != color;
}
