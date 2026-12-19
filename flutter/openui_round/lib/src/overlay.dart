/// The card's layer on a round display: a dark scrim with a faint copper ring
/// and the [GenUiCard] centred in the panel's inscribed square. The close
/// cross, or a tap on the scrim outside the card, dismisses it; a card button
/// runs the app's command for its action.
///
/// Mount it on top of the app's own screen (for example as the last child of
/// a root [Stack]). It sizes itself to its box and treats that box as the
/// round panel.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'actions.dart';
import 'close_cross.dart';
import 'components.dart';
import 'controller.dart';
import 'openui_lang.dart';
import 'round_theme.dart';

class GenUiOverlay extends StatefulWidget {
  const GenUiOverlay({
    super.key,
    required this.controller,
    required this.mapAction,
    required this.run,
    this.panTemperatureC,
    this.fetchFrame,
  });

  final GenUiController controller;

  /// Turns a button's action into the app's command (null: not supported,
  /// the button stays disabled).
  final OpenUiActionMapper mapAction;

  /// Runs a mapped command; true when it worked. A successful command takes
  /// the card away unless [OpenUiCommand.keepsCard] is set.
  final OpenUiCommandRunner run;

  /// Live pan temperature in Celsius for the card's `PanTemp`, updated as
  /// the app's sensor reads change. Null, or a null value, shows "--".
  final ValueListenable<double?>? panTemperatureC;

  /// Camera frames (encoded images) for the card's `CameraPeek`, polled
  /// once a second while one shows. Null hides `CameraPeek`.
  final Future<Uint8List?> Function()? fetchFrame;

  @override
  State<GenUiOverlay> createState() => _GenUiOverlayState();
}

class _GenUiOverlayState extends State<GenUiOverlay> {
  // One command at a time: taps on a card swapped in mid-action are ignored
  // until the old command returns.
  bool _busy = false;

  Future<void> _onAction(OuAction action) async {
    if (_busy) return;
    final command = safeMap(widget.mapAction, action);
    if (command == null) return;
    final controller = widget.controller;
    final seq = controller.seq;
    _busy = true;
    bool ok;
    try {
      ok = await widget.run(command);
    } catch (_) {
      ok = false;
    } finally {
      _busy = false;
    }
    if (!mounted || !ok) return;
    // A command that keeps the card (a follow-up question) leaves it up: the
    // answer streams a new card in.
    if (!command.keepsCard && controller.seq == seq) controller.dismiss();
  }

  Widget _card(OuProgram program, double? panC) => GenUiCard(
        program: program,
        panTemperatureC: panC,
        onAction: (a) => unawaited(_onAction(a)),
        mapAction: widget.mapAction,
        fetchFrame: widget.fetchFrame,
        streaming: widget.controller.streaming,
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final program = widget.controller.program;
        if (program == null) return const SizedBox.shrink();
        return LayoutBuilder(builder: (context, constraints) {
          var shortest = constraints.biggest.shortestSide;
          if (!shortest.isFinite || shortest <= 0) {
            shortest = RoundTheme.canvas;
          }
          // The same square GenUiCard lays itself out in.
          final side = RoundTheme.safeSquareSide(shortest);
          final temp = widget.panTemperatureC;
          return Stack(
            key: const ValueKey('genui-overlay'),
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('genui-scrim'),
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.controller.dismiss,
                  child: ColoredBox(
                    color: RoundTheme.background
                        .withValues(alpha: RoundTheme.scrimAlpha),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _CopperRingPainter()),
                ),
              ),
              // The card's square takes every touch the card itself does not,
              // so a stray tap between components never dismisses it. On a
              // round panel that square fills nearly the whole circle, so the
              // close cross below is the way out, with the scrim slivers and
              // the controller's maxOnScreen as backups.
              Positioned.fill(
                child: Center(
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: GestureDetector(
                      key: const ValueKey('genui-card-tap'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
              // A visible way out, in the top cap of the circle just above the
              // card's square, so it never covers the card's title.
              Positioned(
                top: ((constraints.biggest.height - side) / 2 - 46)
                    .clamp(4.0, double.infinity),
                left: 0,
                right: 0,
                child: Center(
                  child: CloseCross(
                    key: const ValueKey('genui-close'),
                    onTap: widget.controller.dismiss,
                  ),
                ),
              ),
              Positioned.fill(
                child: temp == null
                    ? _card(program, null)
                    : ValueListenableBuilder<double?>(
                        valueListenable: temp,
                        builder: (context, c, _) => _card(program, c),
                      ),
              ),
            ],
          );
        });
      },
    );
  }
}

/// A faint copper hairline round the panel's edge with a soft glow.
class _CopperRingPainter extends CustomPainter {
  const _CopperRingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - stroke / 2;
    Paint p(double alpha, double glow) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = RoundTheme.copper.withValues(alpha: alpha);
      if (glow > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, glow);
      return paint;
    }

    canvas.drawCircle(center, radius, p(0.10, 7));
    canvas.drawCircle(center, radius, p(0.22, 0));
  }

  @override
  bool shouldRepaint(_CopperRingPainter old) => false;
}
