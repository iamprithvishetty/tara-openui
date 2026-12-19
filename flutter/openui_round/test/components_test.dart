import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openui_round/openui_round.dart';

import 'support/test_actions.dart';

/// The round panel's design canvas, 380x380.
const double _canvas = RoundTheme.canvas;

const _cardKey = Key('genui-card-host');

Widget _host(Widget card) => MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: MediaQuery(
            data: const MediaQueryData(size: Size(_canvas, _canvas)),
            child: SizedBox(
              key: _cardKey,
              width: _canvas,
              height: _canvas,
              child: card,
            ),
          ),
        ),
      ),
    );

Future<void> _pump(
  WidgetTester tester,
  String src, {
  double? pan,
  GenUiActionHandler? onAction,
  FrameFetcher? fetchFrame,
  bool streaming = false,
}) async {
  await tester.pumpWidget(_host(GenUiCard(
    program: parseOpenUiLang(src),
    panTemperatureC: pan,
    onAction: onAction ?? (_) {},
    mapAction: testMapAction,
    fetchFrame: fetchFrame,
    streaming: streaming,
  )));
}

void main() {
  testWidgets('rendersTitleCalloutStepsStat', (tester) async {
    await _pump(tester, '''
root = Stack([t, c, s, st])
t = Title("Tadka time")
c = Callout("Oil is shimmering", "good")
s = Steps(["Add cumin", "Add garlic", "Stir 30 s"])
st = Stat("Oil", "180 C")
''');
    expect(tester.takeException(), isNull);
    expect(find.text('Tadka time'), findsOneWidget);
    expect(find.text('Oil is shimmering'), findsOneWidget);
    expect(find.textContaining('Add cumin'), findsOneWidget);
    expect(find.textContaining('Stir 30 s'), findsOneWidget);
    expect(find.text('180 C'), findsOneWidget);
    // Stat labels are set as small caps captions.
    expect(find.text('OIL'), findsOneWidget);
  });

  testWidgets('stepsShowsAtMostFour', (tester) async {
    await _pump(
        tester, 'root = Stack([Steps(["a1", "a2", "a3", "a4", "a5"])])');
    expect(find.textContaining('a4'), findsOneWidget);
    expect(find.textContaining('a5'), findsNothing);
  });

  testWidgets('statAcceptsNumber', (tester) async {
    await _pump(tester, 'root = Stack([Stat("Whistles", 3)])');
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('panTempShowsLiveValue', (tester) async {
    await _pump(tester, 'root = Stack([PanTemp(180)])', pan: 172.4);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('172'), findsOneWidget);
  });

  testWidgets('panTempShowsDashWhenAbsent', (tester) async {
    await _pump(tester, 'root = Stack([PanTemp()])');
    expect(tester.takeException(), isNull);
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('buttonTapCallsOnAction', (tester) async {
    final got = <OuAction>[];
    await _pump(
      tester,
      'root = Stack([Button("Start 5 min", @Tara("set_timer", {minutes: 5}))])',
      onAction: got.add,
    );
    await tester.tap(find.text('Start 5 min'));
    await tester.pump();
    expect(got, hasLength(1));
    expect(got.single.name, 'Tara');
    final first = got.single.args.first;
    expect(first, isA<OuLit>());
    expect((first as OuLit).value, 'set_timer');
  });

  testWidgets('buttonWithUnmappedActionIsDisabled', (tester) async {
    final got = <OuAction>[];
    await _pump(
      tester,
      'root = Stack([Button("Go", @OpenUrl("https://x.y")), '
      'Button("Later", @Tara("dance"))])',
      onAction: got.add,
    );
    expect(find.text('Go'), findsOneWidget);
    await tester.tap(find.text('Go'), warnIfMissed: false);
    await tester.tap(find.text('Later'), warnIfMissed: false);
    await tester.pump();
    expect(got, isEmpty);
  });

  testWidgets('buttonWithMappedAskIsEnabled', (tester) async {
    final got = <OuAction>[];
    await _pump(
      tester,
      'root = Stack([Button("More", @ToAssistant("Tell me more"))])',
      onAction: got.add,
    );
    await tester.tap(find.text('More'));
    await tester.pump();
    expect(got.single.name, 'ToAssistant');
  });

  testWidgets('buttonWithNoActionAsksTaraItsLabel', (tester) async {
    final got = <OuAction>[];
    await _pump(tester, 'root = Stack([Button("Why so hot?")])',
        onAction: got.add);
    await tester.tap(find.text('Why so hot?'));
    await tester.pump();
    expect(got, hasLength(1));
    expect(got.single.name, 'ToAssistant');
    expect((got.single.args.single as OuLit).value, 'Why so hot?');
  });

  testWidgets('buttonShowsTheMappedCommandsIcon', (tester) async {
    await _pump(
      tester,
      'root = Stack([Button("Start 5 min", @Tara("set_timer", {minutes: 5})), '
      'Button("Go", @OpenUrl("https://x.y"))])',
    );
    expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
    expect(find.byType(Icon), findsOneWidget);
  });

  testWidgets('aThrowingMapperDisablesTheButton', (tester) async {
    final got = <OuAction>[];
    await tester.pumpWidget(_host(GenUiCard(
      program: parseOpenUiLang('root = Stack([Button("Boom", @X())])'),
      onAction: got.add,
      mapAction: (_) => throw StateError('bad mapper'),
    )));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Boom'), warnIfMissed: false);
    await tester.pump();
    expect(got, isEmpty);
  });

  testWidgets('buttonDisabledWhileStreaming', (tester) async {
    final got = <OuAction>[];
    await _pump(
      tester,
      'root = Stack([Button("Start 5 min", @Tara("set_timer", {minutes: 5}))])',
      onAction: got.add,
      streaming: true,
    );
    await tester.tap(find.text('Start 5 min'), warnIfMissed: false);
    await tester.pump();
    expect(got, isEmpty);
  });

  testWidgets('buttonWithoutActionRendersDisabled', (tester) async {
    final got = <OuAction>[];
    await _pump(tester, 'root = Stack([Button("Nope", "x")])',
        onAction: got.add);
    expect(tester.takeException(), isNull);
    expect(find.text('Nope'), findsOneWidget);
    await tester.tap(find.text('Nope'), warnIfMissed: false);
    await tester.pump();
    expect(got, isEmpty);
  });

  testWidgets('unknownComponentRendersNothing', (tester) async {
    await _pump(tester, 'root = Stack([Foo(1), Title("ok")])');
    expect(tester.takeException(), isNull);
    expect(find.text('ok'), findsOneWidget);
  });

  testWidgets('wrongArgTypesRenderNothing', (tester) async {
    await _pump(tester, '''
root = Stack([Title(5), Callout(), Stat("x"), Steps("no"), Title("ok"), PanTemp("hot"), Stack(3)])
''');
    expect(tester.takeException(), isNull);
    expect(find.text('ok'), findsOneWidget);
    expect(find.text('5'), findsNothing);
  });

  testWidgets('emptyProgramRendersNothing', (tester) async {
    await _pump(tester, 'garbage that is not a program');
    expect(tester.takeException(), isNull);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('rootNeedNotBeStack', (tester) async {
    await _pump(tester, 'root = Title("solo")');
    expect(find.text('solo'), findsOneWidget);
  });

  testWidgets('selfReferenceDoesNotHang', (tester) async {
    await _pump(tester, '''
root = Stack([root, a, Title("alive")])
a = Stack([b, b, b, b])
b = Stack([a, a, a, a])
''');
    expect(tester.takeException(), isNull);
    expect(find.text('alive'), findsOneWidget);
  });

  testWidgets('cameraPeekShowsNothingUntilFrameThenImage', (tester) async {
    Uint8List? frame;
    var calls = 0;
    await _pump(tester, 'root = Stack([CameraPeek(), Title("t")])',
        fetchFrame: () async {
      calls++;
      return frame;
    });
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    frame = _png1x1;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(calls, greaterThanOrEqualTo(2));
    expect(find.byType(Image), findsOneWidget);
    // Unmount cancels the timer (no pending-timer failure).
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cameraPeekKeepsStateWhileSiblingsStreamIn', (tester) async {
    var calls = 0;
    Future<Uint8List?> fetch() async {
      calls++;
      return _png1x1;
    }

    await _pump(tester, 'root = Stack([t, CameraPeek(), b])',
        fetchFrame: fetch);
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    final before = calls;

    // The `t` and `b` lines arrive: the peek now has new siblings on both
    // sides, so only a key lets the Column keep its State.
    await _pump(tester,
        'root = Stack([t, CameraPeek(), b])\nt = Title("Hi")\nb = Title("Bye")',
        fetchFrame: fetch);
    await tester.pump();
    expect(find.text('Hi'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(calls, before, reason: 'State was kept, so no fresh fetch');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('repeatedPeekReferenceDoesNotCrash', (tester) async {
    await _pump(tester,
        'root = Stack([c, c, CameraPeek(), CameraPeek()])\nc = CameraPeek()',
        fetchFrame: () async => _png1x1);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsNWidgets(4));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cameraPeekFetchInFlightAtDisposeIsSafe', (tester) async {
    final pending = Completer<Uint8List?>();
    await _pump(tester, 'root = Stack([CameraPeek(), Title("t")])',
        fetchFrame: () => pending.future);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending.complete(_png1x1);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('cameraPeekWithoutFetcherRendersNothing', (tester) async {
    await _pump(tester, 'root = Stack([CameraPeek(), Title("t")])');
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  Rect safeSquare(WidgetTester tester) {
    final host = tester.getRect(find.byKey(_cardKey));
    final side = RoundTheme.safeSquareSide(_canvas);
    return Rect.fromCenter(center: host.center, width: side, height: side)
        .inflate(0.5);
  }

  testWidgets('fitsInsideRoundSquare', (tester) async {
    // A typical demo card (five components) fits without scrolling.
    await _pump(
        tester,
        '''
root = Stack([t, p, c, st, b])
t = Title("Tadka for the dal")
p = PanTemp(180)
c = Callout("Add cumin when it shimmers", "info")
st = Stat("Next step in", "45 s")
b = Button("Start 5 min", @Tara("set_timer", {minutes: 5}))
''',
        pan: 168);
    expect(tester.takeException(), isNull);
    final safe = safeSquare(tester);
    final texts = find.byType(Text);
    expect(texts, findsWidgets);
    for (final e in texts.evaluate()) {
      final r = tester.getRect(find.byWidget(e.widget));
      expect(safe.contains(r.topLeft) && safe.contains(r.bottomRight), isTrue,
          reason: '${(e.widget as Text).data} at $r is outside $safe');
    }
  });

  testWidgets('tallCardScrollsInsideRoundSquare', (tester) async {
    // Six components is past the 0.8 minimum scale: it scrolls, but the
    // scroll viewport is the inscribed square and every line stays within
    // its width, so nothing is drawn under the bezel.
    await _pump(
        tester,
        '''
root = Stack([t, c, p, st, s, b])
t = Title("Tempering the dal")
c = Callout("Mustard seeds will pop, stand back", "warn")
p = PanTemp(180)
st = Stat("Next step in", "45 s")
s = Steps(["Add mustard seeds", "Add curry leaves", "Add chilli", "Pour over dal"])
b = Button("Start 5 min timer", @Tara("set_timer", {minutes: 5}))
''',
        pan: 168);
    expect(tester.takeException(), isNull);
    final safe = safeSquare(tester);
    final viewport = tester.getRect(find.byType(Scrollable));
    expect(
        safe.contains(viewport.topLeft) && safe.contains(viewport.bottomRight),
        isTrue,
        reason: 'viewport $viewport is outside $safe');
    for (final e in find.byType(Text).evaluate()) {
      final r = tester.getRect(find.byWidget(e.widget));
      expect(r.left >= safe.left && r.right <= safe.right, isTrue,
          reason: '${(e.widget as Text).data} at $r is wider than $safe');
    }
    // The last line is reachable by scrolling.
    await tester.drag(find.byType(Scrollable), const Offset(0, -300));
    await tester.pumpAndSettle();
    final btn = tester.getRect(find.text('Start 5 min timer'));
    expect(
        safe.contains(btn.topLeft) && safe.contains(btn.bottomRight), isTrue);
  });
}

/// A valid 1x1 transparent PNG.
final Uint8List _png1x1 = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);
