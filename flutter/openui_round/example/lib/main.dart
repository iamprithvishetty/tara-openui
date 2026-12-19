/// Streams sample OpenUI Lang cards into [GenUiOverlay] a few characters at a
/// time, the way a model's reply arrives, on a 380 x 380 round canvas.
///
///     flutter run -d macos     # or: flutter run -d chrome
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openui_round/openui_round.dart';

import 'demo_frame.dart';
import 'sample_cards.dart';
import 'tara_actions.dart';

void main() => runApp(const DemoApp());

class DemoApp extends StatelessWidget {
  const DemoApp({super.key, this.fetchFrame = drawPanFrame});

  /// Camera stills for `CameraPeek`.
  final Future<Uint8List?> Function() fetchFrame;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'openui_round demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: DemoPage(fetchFrame: fetchFrame),
    );
  }
}

/// Plays [sampleCards] into a [GenUiController] in a loop, as `genui` events:
/// an empty opener, then the growing text every [tick], then `done`.
class DemoStreamer {
  DemoStreamer(
    this.controller, {
    this.chunk = 6,
    this.tick = const Duration(milliseconds: 70),
    this.thinking = const Duration(milliseconds: 1200),
    this.pause = const Duration(seconds: 9),
  });

  final GenUiController controller;
  final int chunk;
  final Duration tick;
  final Duration thinking;
  final Duration pause;

  /// The card now playing.
  final ValueNotifier<SampleCard> current = ValueNotifier(sampleCards.first);

  int _seq = 0;
  int _index = 0;
  Timer? _timer;

  void start() => _play(sampleCards[_index]);

  /// Streams [followUpCard] now, then carries on with the loop.
  void playFollowUp() => _play(followUpCard);

  void _play(SampleCard card) {
    _timer?.cancel();
    final seq = ++_seq;
    current.value = card;
    controller.onEvent({'seq': seq, 'text': '', 'done': false});
    _timer = Timer(thinking, () {
      var pos = 0;
      _timer = Timer.periodic(tick, (t) {
        pos = math.min(pos + chunk, card.text.length);
        final done = pos == card.text.length;
        controller.onEvent(
            {'seq': seq, 'text': card.text.substring(0, pos), 'done': done});
        if (done) {
          t.cancel();
          _timer = Timer(pause, _advance);
        }
      });
    });
  }

  void _advance() {
    _index = (_index + 1) % sampleCards.length;
    _play(sampleCards[_index]);
  }

  void dispose() {
    _timer?.cancel();
    current.dispose();
  }
}

class DemoPage extends StatefulWidget {
  const DemoPage({super.key, required this.fetchFrame});

  final Future<Uint8List?> Function() fetchFrame;

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _controller = GenUiController();
  late final DemoStreamer _streamer = DemoStreamer(_controller);
  final _pan = ValueNotifier<double?>(150);
  final _rnd = math.Random(3);
  Timer? _panTimer;
  Uint8List? _frame;

  @override
  void initState() {
    super.initState();
    // A simulated pan sensor drifting toward the playing card's reading.
    _panTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final v = _pan.value ?? 150;
      final target = _streamer.current.value.panC;
      _pan.value = v + (target - v) * 0.08 + (_rnd.nextDouble() - 0.5) * 0.6;
    });
    _streamer.start();
  }

  Future<Uint8List?> _fetchFrame() async =>
      _frame ??= await widget.fetchFrame();

  Future<bool> _run(OpenUiCommand command) async {
    final String message;
    switch (command) {
      case SetTimerCommand(:final duration):
        message = 'Timer started: ${duration.inMinutes} min';
      case NextStepCommand():
        message = 'Moved to the next step';
      case AskCommand(:final text):
        message = 'Asked: $text';
        Timer(const Duration(milliseconds: 400), _streamer.playFollowUp);
      default:
        return false;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ));
    }
    return true;
  }

  @override
  void dispose() {
    _panTimer?.cancel();
    _streamer.dispose();
    _controller.dispose();
    _pan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: SizedBox.square(
                dimension: RoundTheme.canvas,
                child: Stack(
                  children: [
                    Positioned.fill(child: _HomeScreen(pan: _pan)),
                    Positioned.fill(
                      child: GenUiOverlay(
                        controller: _controller,
                        mapAction: mapTaraAction,
                        run: _run,
                        panTemperatureC: _pan,
                        fetchFrame: _fetchFrame,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            ValueListenableBuilder<SampleCard>(
              valueListenable: _streamer.current,
              builder: (context, card, _) => Text(
                card.prompt,
                style: const TextStyle(color: RoundTheme.ink, fontSize: 16),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tap a button, the cross, or outside the card.',
              style: TextStyle(color: RoundTheme.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the panel shows under the card: the live pan reading.
class _HomeScreen extends StatelessWidget {
  const _HomeScreen({required this.pan});

  final ValueListenable<double?> pan;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: RoundTheme.background,
      child: Center(
        child: ValueListenableBuilder<double?>(
          valueListenable: pan,
          builder: (context, c, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(c == null ? '--' : '${c.round()}°C',
                  style: RoundTheme.title.copyWith(fontSize: 48)),
              const SizedBox(height: 6),
              const Text('PAN', style: RoundTheme.caption),
            ],
          ),
        ),
      ),
    );
  }
}
