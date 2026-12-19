import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openui_round/openui_round.dart';

import 'support/test_actions.dart';

/// test/fixtures/genui_sample.txt is Gemini's answer to "Hey Tara, is my oil
/// ready?" with the pan at 172 C, captured from a live run with the system
/// prompt in openui/system-prompt.txt.
String _fixture() => File('test/fixtures/genui_sample.txt').readAsStringSync();

void main() {
  testWidgets('sample card renders on the round canvas', (tester) async {
    const canvas = RoundTheme.canvas;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: MediaQuery(
            data: const MediaQueryData(size: Size(canvas, canvas)),
            child: SizedBox(
              width: canvas,
              height: canvas,
              child: GenUiCard(
                program: parseOpenUiLang(_fixture()),
                panTemperatureC: 172,
                onAction: (_) {},
                mapAction: testMapAction,
              ),
            ),
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('172'), findsOneWidget);
    expect(find.text('PAN'), findsOneWidget);
    // The fixture is real model output, so check whatever Title and
    // Callout text it carries rather than fixed wording.
    final strings = RegExp(r'(?:Title|Callout)\("((?:[^"\\]|\\.)*)"')
        .allMatches(_fixture())
        .map((m) => m.group(1)!.replaceAll(r'\"', '"').replaceAll(r'\\', '\\'))
        .toList();
    expect(strings, isNotEmpty);
    for (final s in strings) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
  });

  test('every prefix of the sample streams through the controller', () {
    final text = _fixture();
    final c = GenUiController();
    addTearDown(c.dispose);
    for (var i = 0; i <= text.length; i++) {
      c.onEvent({'seq': 1, 'text': text.substring(0, i), 'done': false});
    }
    c.onEvent({'seq': 1, 'text': text, 'done': true});
    expect(c.program?.root, isNotNull);
  });
}
