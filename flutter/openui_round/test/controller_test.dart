import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openui_round/openui_round.dart';

import 'support/test_actions.dart';

/// The action written in `a = <src>`, as the card would hand it over.
OuAction _action(String src) {
  final v = parseOpenUiLang('a = $src').statements['a'];
  expect(v, isA<OuAction>(), reason: 'test source must parse to an action');
  return v as OuAction;
}

Map<String, dynamic> _ev(int seq, String text, {bool done = false}) =>
    {'seq': seq, 'text': text, 'done': done};

void main() {
  group('GenUiController', () {
    test('showsCardFromEvent', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      var notified = 0;
      c.addListener(() => notified++);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])'));
      expect(c.program, isNotNull);
      expect(c.program!.root, isNotNull);
      expect(c.streaming, isTrue);
      expect(c.seq, 1);
      expect(notified, greaterThan(0));
    });

    test('staleSeqIgnored', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(2, 'root = Stack([Title("Two")])', done: true));
      c.onEvent(_ev(1, 'root = Stack([Title("One")])'));
      expect(c.seq, 2);
      expect(c.streaming, isFalse);
      final title = (c.program!.root! as OuCall).args.first as OuList;
      expect(((title.items.first as OuCall).args.first as OuLit).value, 'Two');
    });

    test('emptyTextClears', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(2, 'root = Stack([Title("Hi")])'));
      c.onEvent(_ev(3, ''));
      expect(c.program, isNull);
      expect(c.streaming, isFalse);
    });

    test('an opening clear does not close its own turn', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(1, 'root = Stack([Title("Old")])', done: true));
      // Every turn opens with (seq, "", false) to clear the old card.
      c.onEvent(_ev(2, ''));
      expect(c.program, isNull);
      c.onEvent(_ev(2, 'root = Stack([Title("New")])'));
      expect(c.program?.root, isNotNull);
      expect(c.seq, 2);
    });

    test('a card never stays past maxOnScreen, even while chunks keep coming',
        () {
      fakeAsync((fa) {
        final c = GenUiController();
        c.onEvent(_ev(1, 'root = Stack([Title("Hi")])'));
        for (var i = 0; i < 4; i++) {
          fa.elapse(const Duration(seconds: 10));
          c.onEvent(_ev(1, 'root = Stack([Title("Hi"), Title("$i")])'));
        }
        expect(c.program, isNotNull);
        fa.elapse(const Duration(seconds: 6));
        expect(c.program, isNull);
        // Late chunks of the same turn do not bring it back.
        c.onEvent(_ev(1, 'root = Stack([Title("late")])', done: true));
        expect(c.program, isNull);
        c.dispose();
      });
    });

    test('maxOnScreen also holds after an empty opener and for seq 0', () {
      fakeAsync((fa) {
        final c = GenUiController();
        // Opener first, then the turn's chunks.
        c.onEvent(_ev(1, ''));
        c.onEvent(_ev(1, 'root = Stack([Title("Hi")])'));
        for (var i = 0; i < 4; i++) {
          fa.elapse(const Duration(seconds: 10));
          c.onEvent(_ev(1, 'root = Stack([Title("Hi"), Title("$i")])'));
        }
        fa.elapse(const Duration(seconds: 6));
        expect(c.program, isNull);
        c.dispose();
      });
      fakeAsync((fa) {
        final c = GenUiController();
        c.onEvent(_ev(0, 'root = Stack([Title("Zero")])'));
        for (var i = 0; i < 4; i++) {
          fa.elapse(const Duration(seconds: 10));
          c.onEvent(_ev(0, 'root = Stack([Title("Zero"), Title("$i")])'));
        }
        fa.elapse(const Duration(seconds: 6));
        expect(c.program, isNull);
        c.dispose();
      });
    });

    test('lingersThenDismisses', () {
      fakeAsync((fa) {
        final c = GenUiController(
            linger: const Duration(seconds: 60),
            maxOnScreen: const Duration(minutes: 5));
        c.onEvent(_ev(1, 'root = Stack([Title("Hi")])', done: true));
        fa.elapse(const Duration(seconds: 59));
        expect(c.program, isNotNull);
        fa.elapse(const Duration(seconds: 2));
        expect(c.program, isNull);
        c.dispose();
      });
    });

    test('a stream that stalls without done is dismissed after the linger', () {
      fakeAsync((fa) {
        final c = GenUiController(
            linger: const Duration(seconds: 60),
            maxOnScreen: const Duration(minutes: 5));
        c.onEvent(_ev(1, 'root = Stack([Title("Hi")])'));
        fa.elapse(const Duration(seconds: 30));
        c.onEvent(_ev(1, 'root = Stack([Title("Hi"), Title("More")])'));
        fa.elapse(const Duration(seconds: 59));
        expect(c.program, isNotNull, reason: 'each event restarts the linger');
        fa.elapse(const Duration(seconds: 2));
        expect(c.program, isNull);
        c.dispose();
      });
    });

    test('listeningPhaseDismisses', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])', done: true));
      c.onVoicePhase(VoicePhase.listening);
      expect(c.program, isNull);
    });

    test('idle -> listening (a fresh wake) dismisses the card', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onVoicePhase(VoicePhase.idle);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])', done: true));
      c.onVoicePhase(VoicePhase.listening);
      expect(c.program, isNull);
    });

    test(
        'replying -> listening (the assistant asks or opens a follow-up) '
        'keeps the card', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onVoicePhase(VoicePhase.listening);
      c.onVoicePhase(VoicePhase.thinking);
      c.onVoicePhase(VoicePhase.replying);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])', done: true));
      c.onVoicePhase(VoicePhase.listening);
      expect(c.program, isNotNull);
    });

    test('thinking -> listening keeps the card', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onVoicePhase(VoicePhase.listening);
      c.onVoicePhase(VoicePhase.thinking);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])', done: true));
      c.onVoicePhase(VoicePhase.listening);
      expect(c.program, isNotNull);
    });

    test(
        'listening with no card up closes no seq: the next turn opener '
        'may come first', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(2, ''));
      c.onVoicePhase(VoicePhase.listening);
      c.onEvent(_ev(2, 'root = Stack([Title("x")])'));
      expect(c.program?.root, isNotNull);
    });

    test('listening before a first turn numbered 0 keeps that turn', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onVoicePhase(VoicePhase.listening);
      c.onEvent(_ev(0, 'root = Stack([Title("x")])'));
      expect(c.program?.root, isNotNull);
    });

    test('only the change to listening dismisses, not a lasting one', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onVoicePhase(VoicePhase.listening);
      c.onVoicePhase(VoicePhase.thinking);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])'));
      c.onVoicePhase(VoicePhase.replying);
      c.onVoicePhase(VoicePhase.idle);
      expect(c.program, isNotNull);
    });

    test('a dismissed turn does not come back with its later chunks', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(4, 'root = Stack([Title("Hi")])'));
      c.dismiss();
      c.onEvent(_ev(4, 'root = Stack([Title("Hi"), Title("x")])', done: true));
      expect(c.program, isNull);
      c.onEvent(_ev(5, 'root = Stack([Title("Next")])'));
      expect(c.program, isNotNull);
    });

    test('a reset (new connection) accepts a restarted seq', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(9, 'root = Stack([Title("Hi")])'));
      c.onEvent(const {'reset': true});
      expect(c.program, isNull);
      c.onEvent(_ev(1, 'root = Stack([Title("Again")])'));
      expect(c.program, isNotNull);
      expect(c.seq, 1);
    });

    test('malformed events never throw and change nothing', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])'));
      c.onEvent(const {'seq': 'x', 'text': 'root = Stack([])'});
      c.onEvent(const {'seq': 2, 'text': 5});
      c.onEvent(const {});
      expect(c.seq, 1);
      expect(c.program, isNotNull);
    });

    test('a half-written first chunk shows nothing until a root parses', () {
      final c = GenUiController();
      addTearDown(c.dispose);
      c.onEvent(_ev(1, 'root = Stack([Title("H'));
      expect(c.program, isNull);
      c.onEvent(_ev(1, 'root = Stack([Title("Hi")])\nx = Ti'));
      expect(c.program?.root, isNotNull);
    });
  });

  group('action helpers', () {
    test('litString reads a string literal argument only', () {
      final a = _action('@X("a", 5)');
      expect(litString(a.args, 0), 'a');
      expect(litString(a.args, 1), isNull);
      expect(litString(a.args, 2), isNull);
      expect(litString(a.args, -1), isNull);
    });

    test('litMapNum reads a finite number from a map argument', () {
      final a = _action('@X("set", {minutes: 1.5, s: "5"})');
      expect(litMapNum(a.args, 1, 'minutes'), 1.5);
      expect(litMapNum(a.args, 1, 's'), isNull);
      expect(litMapNum(a.args, 1, 'nope'), isNull);
      expect(litMapNum(a.args, 0, 'minutes'), isNull);
      expect(litMapNum(a.args, 2, 'minutes'), isNull);
    });

    test('safeMap turns a throwing mapper into null', () {
      expect(safeMap((_) => throw StateError('x'), _action('@X()')), isNull);
      expect(safeMap(testMapAction, _action('@Tara("next_step")'))?.name,
          'next_step');
    });
  });

  group('GenUiOverlay', () {
    Future<GenUiController> pumpOverlay(
        WidgetTester tester, List<OpenUiCommand> sent,
        {bool succeed = true}) async {
      // Disposed by [finish], inside the test body: its linger timer must be
      // gone before the binding checks for pending timers.
      final c = GenUiController();
      c.onEvent(_ev(
          1,
          'root = Stack([t, b])\nt = Title("Hi")\n'
          'b = Button("Next", @Tara("next_step"))',
          done: true));
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 380,
            height: 380,
            child: GenUiOverlay(
              controller: c,
              mapAction: testMapAction,
              run: (cmd) async {
                sent.add(cmd);
                return succeed;
              },
            ),
          ),
        ),
      ));
      return c;
    }

    Future<void> finish(WidgetTester tester, GenUiController c) async {
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }

    testWidgets('a tap on the scrim outside the card dismisses',
        (tester) async {
      final c = await pumpOverlay(tester, []);
      expect(find.text('Hi'), findsOneWidget);
      // The panel's top-left corner region, well outside the inscribed square.
      final topLeft = tester.getTopLeft(find.byType(GenUiOverlay));
      await tester.tapAt(topLeft + const Offset(20, 190));
      await tester.pump();
      expect(c.program, isNull);
      expect(find.text('Hi'), findsNothing);
      await finish(tester, c);
    });

    testWidgets('a tap inside the card on empty space keeps it',
        (tester) async {
      final c = await pumpOverlay(tester, []);
      final center = tester.getCenter(find.byType(GenUiOverlay));
      await tester.tapAt(center + const Offset(-100, -100));
      await tester.pump();
      expect(c.program, isNotNull);
      await finish(tester, c);
    });

    testWidgets('the close cross dismisses the card', (tester) async {
      final sent = <OpenUiCommand>[];
      final c = await pumpOverlay(tester, sent);
      expect(find.byKey(const ValueKey('genui-close')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('genui-close')));
      await tester.pump();
      expect(c.program, isNull);
      expect(sent, isEmpty);
      await finish(tester, c);
    });

    testWidgets('a button runs its command, then the card goes',
        (tester) async {
      final sent = <OpenUiCommand>[];
      final c = await pumpOverlay(tester, sent);
      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(sent, hasLength(1));
      expect(sent.single.name, 'next_step');
      expect(c.program, isNull);
      await finish(tester, c);
    });

    testWidgets('a command that keeps the card leaves it up for the answer',
        (tester) async {
      final sent = <OpenUiCommand>[];
      final c = GenUiController();
      c.onEvent(_ev(
          1, 'root = Stack([b])\nb = Button("Why?", @ToAssistant("why"))',
          done: true));
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 380,
            height: 380,
            child: GenUiOverlay(
              controller: c,
              mapAction: testMapAction,
              run: (cmd) async {
                sent.add(cmd);
                return true;
              },
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Why?'));
      await tester.pump();
      expect(sent.single.name, 'ask');
      expect(sent.single.params, {'text': 'why'});
      expect(c.program, isNotNull);
      await finish(tester, c);
    });

    testWidgets('a failed command keeps the card', (tester) async {
      final sent = <OpenUiCommand>[];
      final c = await pumpOverlay(tester, sent, succeed: false);
      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(sent, hasLength(1));
      expect(c.program, isNotNull);
      await finish(tester, c);
    });
  });

  group('GenUiOverlay live data', () {
    testWidgets('PanTemp follows the live reading without a new event',
        (tester) async {
      final c = GenUiController();
      final temp = ValueNotifier<double?>(150);
      c.onEvent(_ev(1, 'root = Stack([PanTemp(180)])', done: true));
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 380,
            height: 380,
            child: GenUiOverlay(
              controller: c,
              mapAction: testMapAction,
              run: (_) async => true,
              panTemperatureC: temp,
            ),
          ),
        ),
      ));
      expect(find.textContaining('150'), findsOneWidget);
      temp.value = 178;
      await tester.pump();
      expect(find.textContaining('178'), findsOneWidget);
      expect(find.text('At 180°C'), findsOneWidget);
      temp.value = null;
      await tester.pump();
      expect(find.text('--'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      temp.dispose();
    });

    testWidgets('an unmapped button runs nothing and keeps the card',
        (tester) async {
      final sent = <OpenUiCommand>[];
      final c = GenUiController();
      c.onEvent(_ev(1, 'root = Stack([Button("Web", @OpenUrl("https://x.y"))])',
          done: true));
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 380,
            height: 380,
            child: GenUiOverlay(
              controller: c,
              mapAction: testMapAction,
              run: (cmd) async {
                sent.add(cmd);
                return true;
              },
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Web'), warnIfMissed: false);
      await tester.pump();
      expect(sent, isEmpty);
      expect(c.program, isNotNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  });
}
