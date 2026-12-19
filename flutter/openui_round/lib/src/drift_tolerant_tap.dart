import 'dart:async';

import 'package:flutter/widgets.dart';

/// A tap target that tolerates finger drift. Small capacitive panels can
/// report the contact point moving well past the framework's tap slop during
/// one press, so a plain `GestureDetector.onTap` gets rejected. This fires
/// [onTap] whenever the finger lifts inside the widget, however far it
/// drifted, unless the movement is big enough to be a swipe ([maxDrift]).
///
/// Built on [Listener], not a gesture recognizer, so it never competes in the
/// gesture arena. The child dims and shrinks slightly while pressed, so a tap
/// is acknowledged before whatever it triggers comes back.
class DriftTolerantTap extends StatefulWidget {
  const DriftTolerantTap({
    super.key,
    required this.child,
    this.onTap,
    this.maxDrift = 56,
    this.pressedOpacity = 0.62,
    this.pressedScale = 0.94,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// Movement beyond this many pixels, from press to release, is a swipe.
  final double maxDrift;

  /// Opacity and scale while the finger is down.
  final double pressedOpacity;
  final double pressedScale;

  @override
  State<DriftTolerantTap> createState() => _DriftTolerantTapState();
}

class _DriftTolerantTapState extends State<DriftTolerantTap> {
  int? _pointer;
  Offset? _downGlobal;
  bool _pressed = false;
  Timer? _stuckGuard;

  /// A touch panel can drop the pointer-up of a press that already landed;
  /// this clears the pressed look after a while so it never sticks. A late,
  /// genuine pointer-up still counts as a tap.
  static const Duration _stuckPressTimeout = Duration(seconds: 3);

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  void _release() {
    _stuckGuard?.cancel();
    _stuckGuard = null;
    _pointer = null;
    _downGlobal = null;
    _setPressed(false);
  }

  void _onDown(PointerDownEvent e) {
    _pointer = e.pointer;
    _downGlobal = e.position;
    if (widget.onTap != null) _setPressed(true);
    _stuckGuard?.cancel();
    _stuckGuard = Timer(_stuckPressTimeout, () => _setPressed(false));
  }

  void _onMove(PointerMoveEvent e) {
    final down = _downGlobal;
    if (!_pressed || down == null || e.pointer != _pointer) return;
    if ((e.position - down).distance > widget.maxDrift) _setPressed(false);
  }

  void _onUp(PointerUpEvent e) {
    final down = _downGlobal;
    final mine = e.pointer == _pointer;
    _release();
    if (!mounted || !mine || down == null || widget.onTap == null) return;
    if ((e.position - down).distance > widget.maxDrift) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    if (box.size.contains(box.globalToLocal(e.position))) widget.onTap!.call();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer == _pointer) _release();
  }

  @override
  void dispose() {
    _stuckGuard?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onCancel,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 70),
        child: AnimatedOpacity(
          opacity: _pressed ? widget.pressedOpacity : 1.0,
          duration: const Duration(milliseconds: 70),
          child: widget.child,
        ),
      ),
    );
  }
}
