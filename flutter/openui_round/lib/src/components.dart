/// Renders an [OuProgram] (OpenUI Lang, parsed by `openui_lang.dart`) as a
/// card for a round display.
///
/// The component set and its positional arguments are a contract shared with
/// the model's system prompt (`openui/library.ts` in this repository):
///
/// | Name       | Args                                   |
/// |------------|----------------------------------------|
/// | Stack      | children: list                         |
/// | Title      | text: string                           |
/// | Callout    | text: string, tone: info / warn / good |
/// | PanTemp    | targetC?: number                       |
/// | CameraPeek | (none)                                 |
/// | Stat       | label: string, value: string or number |
/// | Steps      | items: list of string (max 4 shown)    |
/// | Button     | label: string, action?: @action        |
///
/// The renderer never throws: unknown names, missing or mistyped arguments,
/// references to nothing, cycles and runaway nesting all render nothing.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'actions.dart';
import 'arc_dial.dart';
import 'drift_tolerant_tap.dart';
import 'openui_lang.dart';
import 'round_theme.dart';

typedef GenUiActionHandler = void Function(OuAction action);
typedef FrameFetcher = Future<Uint8List?> Function();

/// A generated card. Lays the program's root out inside the largest square
/// that fits the round panel's inscribed circle, so nothing meets the bezel.
class GenUiCard extends StatelessWidget {
  const GenUiCard({
    super.key,
    required this.program,
    this.panTemperatureC,
    required this.onAction,
    required this.mapAction,
    this.fetchFrame,
    this.streaming = false,
  });

  final OuProgram program;

  /// Live pan temperature for `PanTemp`; null shows "--".
  final double? panTemperatureC;

  /// Called with the action of a tapped `Button`, exactly as the model wrote
  /// it (a Button with no action hands over `@ToAssistant(label)`). Only a
  /// button whose action [mapAction] maps is enabled; the caller maps it.
  final GenUiActionHandler onAction;

  /// The app's action mapping. A button is enabled only when its action
  /// maps to a command; the command's icon, if any, shows on the button.
  final OpenUiActionMapper mapAction;

  /// Latest camera frame for `CameraPeek` (polled once a second).
  final FrameFetcher? fetchFrame;

  /// True while the program is still streaming in; buttons stay disabled so
  /// a half-written card cannot fire an action.
  final bool streaming;

  /// Deepest component nesting rendered. Deeper (or self-referencing)
  /// programs are cut off here instead of recursing forever.
  static const int maxDepth = 8;

  /// Most components rendered for one card, so a program that fans out
  /// through shared references cannot build an exponential tree.
  static const int maxComponents = 48;

  /// Smallest scale a tall card shrinks to before it scrolls instead.
  static const double minFitScale = 0.8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      var shortest = math.min(constraints.maxWidth, constraints.maxHeight);
      if (!shortest.isFinite || shortest <= 0) shortest = RoundTheme.canvas;
      // The box is the round panel: lay out in its inscribed square.
      final side = RoundTheme.safeSquareSide(shortest);

      Widget? body;
      try {
        final b = _CardBuilder(this);
        final root = program.root;
        if (root != null) body = b.buildRoot(root);
      } catch (_) {
        // Defensive: the contract is never to throw on any program.
        body = null;
      }

      return Center(
        child: SizedBox(
          width: side,
          height: side,
          child: body == null
              ? const SizedBox.shrink()
              : SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: side),
                    child: Center(
                      child: _FitScale(
                        maxHeight: side,
                        minScale: minFitScale,
                        child: body,
                      ),
                    ),
                  ),
                ),
        ),
      );
    });
  }
}

/// Walks the program and builds widgets, with a depth cap and a component
/// budget. Returns null for anything that renders nothing.
class _CardBuilder {
  _CardBuilder(this.card);

  final GenUiCard card;
  int _built = 0;
  int _peeks = 0;
  final Map<String, int> _peekNames = {};

  OuProgram get _p => card.program;

  Widget? buildRoot(OuValue root) {
    // The statement the root came from counts as already being expanded, so
    // `root = Stack([root])` stops at the inner reference.
    final path = <String>{};
    for (final e in _p.statements.entries) {
      if (identical(e.value, root)) {
        path.add(e.key);
        break;
      }
    }
    final only = _component(root, 0, path);
    if (only == null) return null;
    final v = _p.resolve(root);
    if (v is OuCall && v.name == 'Stack') return only;
    // A lone component at the root still gets the Stack's column.
    return _column([only]);
  }

  /// Builds [raw], following references by hand so a reference back to a
  /// statement already being expanded on this branch ([path]) is a cycle and
  /// renders nothing. [depth] and the component budget bound the rest.
  Widget? _component(OuValue? raw, int depth, Set<String> path) {
    if (raw == null || depth > GenUiCard.maxDepth) return null;
    if (_built >= GenUiCard.maxComponents) return null;
    var v = raw;
    var branch = path;
    String? statement;
    for (var hops = 0; v is OuRef; hops++) {
      final name = v.name;
      statement = name;
      if (hops > GenUiCard.maxDepth || branch.contains(name)) return null;
      final next = _p.statements[name];
      if (next == null) return null;
      branch = {...branch, name};
      v = next;
    }
    if (v is! OuCall) return null;
    _built++;
    switch (v.name) {
      case 'Stack':
        return _stack(v, depth, branch);
      case 'Title':
        return _title(v);
      case 'Callout':
        return _callout(v);
      case 'PanTemp':
        return _panTemp(v);
      case 'CameraPeek':
        final fetch = card.fetchFrame;
        if (fetch == null) return null;
        // A stable key keeps the peek's State (timer, last frame) while a
        // streaming card fills in siblings ahead of it and shifts its index.
        // Keyed by the statement it came from, else by its order in the card.
        final key = statement != null
            ? _namedPeekKey(statement)
            : 'genui-peek#${_peeks++}';
        return _CameraPeek(key: ValueKey(key), fetchFrame: fetch);
      case 'Stat':
        return _stat(v);
      case 'Steps':
        return _steps(v);
      case 'Button':
        return _button(v);
      default:
        return null;
    }
  }

  /// `genui-peek:c` for the first use of statement `c` in this card, then
  /// `genui-peek:c#1`, `#2`, ... so `Stack([c, c])` never repeats a key in
  /// one Column. The first use keeps the plain name, so its State survives.
  String _namedPeekKey(String statement) {
    final n = _peekNames[statement] ?? 0;
    _peekNames[statement] = n + 1;
    return n == 0 ? 'genui-peek:$statement' : 'genui-peek:$statement#$n';
  }

  // --- argument helpers ---------------------------------------------------

  OuValue? _arg(OuCall c, int i) =>
      i < c.args.length ? _p.resolve(c.args[i]) : null;

  String? _str(OuValue? v) {
    if (v is OuLit && v.value is String) return v.value as String;
    return null;
  }

  num? _num(OuValue? v) {
    if (v is OuLit && v.value is num) {
      final n = v.value as num;
      return n.isFinite ? n : null;
    }
    return null;
  }

  String _fmtNum(num n) {
    if (n == n.roundToDouble()) return n.round().toString();
    return n.toStringAsFixed(1);
  }

  // --- components ---------------------------------------------------------

  Widget? _stack(OuCall c, int depth, Set<String> path) {
    final list = _arg(c, 0);
    if (list is! OuList) return null;
    final children = <Widget>[];
    for (final item in list.items) {
      final w = _component(item, depth + 1, path);
      if (w != null) children.add(w);
    }
    if (children.isEmpty) return null;
    return _column(children);
  }

  Widget _column(List<Widget> children) {
    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) spaced.add(const SizedBox(height: 8));
      spaced.add(children[i]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: spaced,
    );
  }

  Widget? _title(OuCall c) {
    final text = _str(_arg(c, 0));
    if (text == null || text.trim().isEmpty) return null;
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: RoundTheme.title,
    );
  }

  Widget? _callout(OuCall c) {
    final text = _str(_arg(c, 0));
    if (text == null || text.trim().isEmpty) return null;
    final tone = _GenUiTone.of(_str(_arg(c, 1)));
    return _Callout(text: text, tone: tone);
  }

  Widget? _panTemp(OuCall c) {
    final rawTarget = _arg(c, 0);
    final target = _num(rawTarget);
    // A target that is present but not a number is a wrong arg type.
    if (rawTarget != null &&
        target == null &&
        !(rawTarget is OuLit && rawTarget.value == null)) {
      return null;
    }
    final t = card.panTemperatureC;
    return _PanTemp(
      currentC: (t != null && t.isFinite) ? t : null,
      targetC: target?.toDouble(),
    );
  }

  Widget? _stat(OuCall c) {
    final label = _str(_arg(c, 0));
    final rawValue = _arg(c, 1);
    final n = _num(rawValue);
    final value = _str(rawValue) ?? (n == null ? null : _fmtNum(n));
    if (label == null || value == null) return null;
    return _Stat(label: label, value: value);
  }

  Widget? _steps(OuCall c) {
    final list = _arg(c, 0);
    if (list is! OuList) return null;
    final items = <String>[];
    for (final item in list.items) {
      final s = _str(_p.resolve(item));
      if (s != null && s.trim().isNotEmpty) items.add(s);
      if (items.length == 4) break;
    }
    if (items.isEmpty) return null;
    return _Steps(items: items);
  }

  Widget? _button(OuCall c) {
    final label = _str(_arg(c, 0));
    if (label == null || label.trim().isEmpty) return null;
    // A Button written with no action at all asks the assistant its own
    // label (the
    // OpenUI Lang convention the system prompt's boilerplate teaches). An
    // action that is there but not an action, or not yet streamed in, is
    // not replaced.
    final action = c.args.length < 2
        ? OuAction('ToAssistant', [OuLit(label)])
        : _arg(c, 1);
    // Only an action the app can run ([GenUiCard.mapAction]) enables the
    // button, so a card never shows a live button that does nothing.
    final command = action is OuAction ? safeMap(card.mapAction, action) : null;
    final enabled = command != null && !card.streaming;
    final onAction = card.onAction;
    return _Button(
      label: label,
      icon: command?.icon,
      onTap: enabled ? () => onAction(action as OuAction) : null,
    );
  }
}

// --- widgets ----------------------------------------------------------------

enum _GenUiTone {
  info(RoundTheme.info, Icons.info_outline_rounded),
  warn(RoundTheme.warn, Icons.warning_amber_rounded),
  good(RoundTheme.good, Icons.check_circle_outline_rounded);

  const _GenUiTone(this.color, this.icon);
  final Color color;
  final IconData icon;

  static _GenUiTone of(String? name) {
    switch (name) {
      case 'warn':
        return warn;
      case 'good':
        return good;
      default:
        return info;
    }
  }
}

/// A tinted pill: 15 % fill, 40 % hairline.
class _Callout extends StatelessWidget {
  const _Callout({required this.text, required this.tone});

  final String text;
  final _GenUiTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: tone.color.withValues(alpha: 0.15),
        border: Border.all(color: tone.color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(tone.icon, size: 16, color: tone.color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: RoundTheme.callout.copyWith(color: tone.color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The live pan temperature on an [ArcDial], with an optional target tick.
/// Turns green once the pan is within 5 degrees of the target.
class _PanTemp extends StatelessWidget {
  const _PanTemp({required this.currentC, required this.targetC});

  final double? currentC;
  final double? targetC;

  /// The dial's full scale, in Celsius.
  static const double _gaugeMax = 300.0;
  static const double _size = 96;
  static const double _readyBand = 5.0;

  @override
  Widget build(BuildContext context) {
    final cur = currentC;
    final target = targetC;
    final ready =
        cur != null && target != null && (cur - target).abs() <= _readyBand;
    final color = ready ? RoundTheme.good : RoundTheme.heat;
    final fraction = ((cur ?? 0) / _gaugeMax).clamp(0.0, 1.0).toDouble();
    final reading = cur == null ? '--' : '${cur.round()}°C';

    final dial = SizedBox.square(
      dimension: _size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: fraction, end: fraction),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, f, _) => ArcDial(
              fraction: f,
              color: color,
              size: _size,
              markerColor: cur == null ? null : RoundTheme.dialNeedle,
            ),
          ),
          if (target != null)
            CustomPaint(
              size: const Size.square(_size),
              painter: _TargetTickPainter(
                  (target / _gaugeMax).clamp(0.0, 1.0).toDouble()),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(reading, style: RoundTheme.dialReading),
              const SizedBox(height: 4),
              const Text('PAN', style: RoundTheme.dialLabel),
            ],
          ),
        ],
      ),
    );

    if (target == null) return dial;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        dial,
        const SizedBox(height: 2),
        Text(
          ready ? 'At ${target.round()}°C' : 'Target ${target.round()}°C',
          style: RoundTheme.dialTarget.copyWith(color: color),
        ),
      ],
    );
  }
}

/// A short ivory tick across the dial's arc at the target temperature, on the
/// same 270 degree sweep as [ArcDial].
class _TargetTickPainter extends CustomPainter {
  _TargetTickPainter(this.fraction);

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.08;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - stroke / 2;
    final a = ArcDial.startAngle + ArcDial.sweepAngle * fraction;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(
      center + dir * (radius - stroke * 0.95),
      center + dir * (radius + stroke * 0.6),
      Paint()
        ..color = RoundTheme.heading
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_TargetTickPainter old) => old.fraction != fraction;
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: RoundTheme.statValue),
        const SizedBox(height: 3),
        Text(label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: RoundTheme.caption),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: RoundTheme.copperFill,
                    border: Border.all(color: RoundTheme.copperBorder),
                  ),
                  child: Text('${i + 1}', style: RoundTheme.stepNumber),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(items[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RoundTheme.step),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A copper pill button. Disabled (dimmed, inert) when [onTap] is null.
class _Button extends StatelessWidget {
  const _Button({required this.label, this.icon, this.onTap});

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const fg = RoundTheme.copperGlyph;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: RoundTheme.copper.withValues(alpha: 0.18),
        border: Border.all(color: RoundTheme.copperBorder, width: 1.5),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RoundTheme.button),
          ),
        ],
      ),
    );
    return DriftTolerantTap(
      onTap: onTap,
      child: Opacity(opacity: onTap == null ? 0.4 : 1.0, child: pill),
    );
  }
}

/// A round live peek at the camera, refreshed once a second. Renders nothing
/// until a frame arrives.
class _CameraPeek extends StatefulWidget {
  const _CameraPeek({super.key, required this.fetchFrame});

  final FrameFetcher fetchFrame;

  @override
  State<_CameraPeek> createState() => _CameraPeekState();
}

class _CameraPeekState extends State<_CameraPeek> {
  static const double _size = 96;

  Timer? _timer;
  Uint8List? _frame;
  bool _inFlight = false;

  @override
  void initState() {
    super.initState();
    _fetch();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _fetch());
  }

  Future<void> _fetch() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      final bytes = await widget.fetchFrame();
      if (!mounted || bytes == null || bytes.isEmpty) return;
      setState(() => _frame = bytes);
    } catch (_) {
      // A failed fetch keeps the last frame; the next tick tries again.
    } finally {
      _inFlight = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) return const SizedBox.shrink();
    return Container(
      width: _size,
      height: _size,
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: RoundTheme.copper, width: 2),
      ),
      child: ClipOval(
        child: ColoredBox(
          color: RoundTheme.deepBackground,
          child: Image.memory(
            frame,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// Lays its child out at full width and, when the child is taller than
/// [maxHeight], scales it down (never below [minScale]) to fit. Anything
/// still too tall at [minScale] keeps that size and scrolls in the parent.
class _FitScale extends SingleChildRenderObjectWidget {
  const _FitScale({
    required this.maxHeight,
    required this.minScale,
    required Widget super.child,
  });

  final double maxHeight;
  final double minScale;

  @override
  _RenderFitScale createRenderObject(BuildContext context) =>
      _RenderFitScale(maxHeight, minScale);

  @override
  void updateRenderObject(BuildContext context, _RenderFitScale renderObject) {
    renderObject
      ..maxHeight = maxHeight
      ..minScale = minScale;
  }
}

class _RenderFitScale extends RenderProxyBox {
  _RenderFitScale(this._maxHeight, this._minScale);

  double _maxHeight;
  double _minScale;
  double _scale = 1.0;

  set maxHeight(double v) {
    if (v == _maxHeight) return;
    _maxHeight = v;
    markNeedsLayout();
  }

  set minScale(double v) {
    if (v == _minScale) return;
    _minScale = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child;
    final width = constraints.hasBoundedWidth ? constraints.maxWidth : 0.0;
    if (c == null) {
      size = constraints.constrain(Size(width, 0));
      return;
    }
    c.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    final h = c.size.height;
    _scale = (h > _maxHeight && h > 0)
        ? (_maxHeight / h).clamp(_minScale, 1.0).toDouble()
        : 1.0;
    size = constraints.constrain(Size(width, h * _scale));
  }

  Matrix4 get _transform {
    final dx = size.width * (1 - _scale) / 2;
    return Matrix4.translationValues(dx, 0, 0)
      ..multiply(Matrix4.diagonal3Values(_scale, _scale, 1));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    if (_scale == 1.0) {
      layer = null;
      context.paintChild(c, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (ctx, o) => ctx.paintChild(c, o),
      oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (r, p) => c.hitTest(r, position: p),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }
}
