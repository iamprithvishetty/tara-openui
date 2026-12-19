import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openui_round/openui_round.dart';
import 'package:openui_round_example/main.dart';
import 'package:openui_round_example/sample_cards.dart';
import 'package:openui_round_example/tara_actions.dart';

/// The action written in `a = <src>`, as the card would hand it over.
OuAction _action(String src) {
  final v = parseOpenUiLang('a = $src').statements['a'];
  expect(v, isA<OuAction>(), reason: 'test source must parse to an action');
  return v as OuAction;
}

void main() {
  test('the first sample card is the package test fixture', () {
    final fixture =
        File('../test/fixtures/genui_sample.txt').readAsStringSync();
    expect(fixtureCard, fixture);
  });

  test('every sample card parses to a Stack root', () {
    for (final c in [...sampleCards, followUpCard]) {
      final root = parseOpenUiLang(c.text).root;
      expect(root, isA<OuCall>(), reason: c.prompt);
      expect((root! as OuCall).name, 'Stack', reason: c.prompt);
    }
  });

  group('mapTaraAction', () {
    test('set_timer with minutes starts a timer', () {
      final cmd = mapTaraAction(_action('@Tara("set_timer", {minutes: 5})'));
      expect(cmd, isA<SetTimerCommand>());
      expect((cmd! as SetTimerCommand).duration, const Duration(minutes: 5));
      expect(cmd.params, {'seconds': 300});
      expect(cmd.icon, Icons.timer_outlined);
    });

    test('set_timer takes fractional minutes', () {
      final cmd = mapTaraAction(_action('@Tara("set_timer", {minutes: 1.5})'));
      expect((cmd! as SetTimerCommand).duration.inSeconds, 90);
    });

    test('set_timer without a sane minutes is ignored', () {
      for (final src in [
        '@Tara("set_timer")',
        '@Tara("set_timer", {minutes: 0})',
        '@Tara("set_timer", {minutes: -3})',
        '@Tara("set_timer", {minutes: 181})',
        '@Tara("set_timer", {minutes: "5"})',
        '@Tara("set_timer", {mins: 5})',
      ]) {
        expect(mapTaraAction(_action(src)), isNull, reason: src);
      }
    });

    test('next_step moves on', () {
      final cmd = mapTaraAction(_action('@Tara("next_step")'));
      expect(cmd, isA<NextStepCommand>());
      expect(cmd!.params, isNull);
      expect(cmd.keepsCard, isFalse);
    });

    test('ToAssistant asks and keeps the card', () {
      final cmd = mapTaraAction(_action('@ToAssistant("more on this")'));
      expect(cmd, isA<AskCommand>());
      expect((cmd! as AskCommand).text, 'more on this');
      expect(cmd.keepsCard, isTrue);
      expect(mapTaraAction(_action('@ToAssistant("  ")')), isNull);
      expect(mapTaraAction(_action('@ToAssistant()')), isNull);
      final long = 'x' * 600;
      expect(
          (mapTaraAction(_action('@ToAssistant("$long")'))! as AskCommand)
              .text
              .length,
          maxAskLength);
    });

    test('anything else is ignored', () {
      expect(mapTaraAction(_action('@OpenUrl("https://example.com")')), isNull);
      expect(mapTaraAction(_action('@Tara("self_destruct")')), isNull);
      expect(mapTaraAction(_action('@Tara()')), isNull);
      expect(mapTaraAction(_action('@Tara(5)')), isNull);
    });
  });

  testWidgets('the demo streams the first card onto the panel', (tester) async {
    await tester.pumpWidget(DemoApp(fetchFrame: () async => null));
    expect(find.text('Tadka Dal'), findsNothing);
    // Thinking pause, then the whole card at 6 characters per tick.
    await tester.pump(const Duration(milliseconds: 1300));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 70));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Tadka Dal'), findsOneWidget);
    expect(find.text('Oil is at frying temperature.'), findsOneWidget);
    expect(find.text('PAN'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });
}
