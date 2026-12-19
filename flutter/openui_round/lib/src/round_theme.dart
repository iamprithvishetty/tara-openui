import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Colours and text styles of the round card: a near-black ground, warm ivory
/// text and a copper accent. Text uses the platform's default sans-serif.
abstract final class RoundTheme {
  // --- colours --------------------------------------------------------------

  /// Screen ground behind the card (the scrim, at [scrimAlpha]).
  static const Color background = Color(0xFF0A0D11);

  /// Fill behind a camera still while it loads.
  static const Color deepBackground = Color(0xFF08090C);

  /// The accent: buttons, step numbers, the camera ring, the scrim ring.
  static const Color copper = Color(0xFFC8834A);

  /// Light copper for button labels and big values.
  static const Color copperGlyph = Color(0xFFDEA668);

  /// [copper] at 15 % (step number discs).
  static const Color copperFill = Color(0x26C8834A);

  /// [copper] at 55 % (button and step number hairlines).
  static const Color copperBorder = Color(0x8CC8834A);

  /// Titles and the dial reading.
  static const Color ink = Color(0xFFF7F4EF);

  /// Body text of a list, the dial's target tick.
  static const Color heading = Color(0xFFF0EFEC);

  /// Small caps captions (a Stat's label).
  static const Color muted = Color(0xFF9A968F);

  /// Callout tones.
  static const Color info = copper;
  static const Color warn = Color(0xFFC85C50);
  static const Color good = Color(0xFF6BAE7C);

  /// The dial: heating fill, dim track, needle dot.
  static const Color heat = Color(0xFFD2553F);
  static const Color dialTrack = Color(0xFF4A443C);
  static const Color dialNeedle = Color(0xFFF0EFEC);

  /// The close cross.
  static const Color closeRed = Color(0xFFD9663D);

  /// The scrim's opacity over whatever the app shows below the card.
  static const double scrimAlpha = 0.92;

  // --- geometry -------------------------------------------------------------

  /// The design canvas of the round panel this was built for (380 x 380
  /// logical pixels, scaled to the physical panel by the app).
  static const double canvas = 380;

  /// Side of the largest square inside a circle of [diameter]. Content kept
  /// in that square is never clipped by a round bezel.
  static double safeSquareSide(double diameter) => diameter / math.sqrt2;

  // --- text -----------------------------------------------------------------

  static const TextStyle title = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 22,
    letterSpacing: -0.4,
    color: ink,
  );

  static const TextStyle dialReading = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 22,
    height: 1.0,
    letterSpacing: -1,
    color: ink,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle dialLabel = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 10,
    letterSpacing: 0.4,
    color: Color(0x66F0EFEC),
  );

  static const TextStyle dialTarget = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 13,
  );

  static const TextStyle callout = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 14,
    height: 1.25,
  );

  static const TextStyle statValue = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 28,
    height: 1.05,
    letterSpacing: -0.8,
    color: copperGlyph,
  );

  static const TextStyle caption = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 12,
    letterSpacing: 1.0,
    color: muted,
  );

  static const TextStyle step = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 1.2,
    color: heading,
  );

  static const TextStyle stepNumber = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 10,
    height: 1.0,
    color: copper,
  );

  static const TextStyle button = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    color: copperGlyph,
  );
}
