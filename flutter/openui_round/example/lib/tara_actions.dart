/// The action mapping Tara uses, as an example of an [OpenUiActionMapper].
///
/// The system prompt (openui/library.ts) offers the model three button
/// actions; this maps each to a typed command and refuses anything else, so a
/// button the model invents stays disabled:
///
/// - `@Tara("set_timer", {minutes: N})`, 0 < N <= 180: [SetTimerCommand].
/// - `@Tara("next_step")`: [NextStepCommand].
/// - `@ToAssistant("text")`: [AskCommand] (text trimmed, capped at 500
///   characters). It keeps the card up: the answer streams in as a new card.
/// - Anything else (`@OpenUrl`, an unknown `@Tara` name, ...): null.
library;

import 'package:flutter/material.dart';
import 'package:openui_round/openui_round.dart';

/// Longest timer a card may start, in minutes. Anything longer is a model
/// mistake, not a cooking timer.
const double maxTimerMinutes = 180;

/// Longest question a card may send back to the assistant.
const int maxAskLength = 500;

class SetTimerCommand extends OpenUiCommand {
  SetTimerCommand(this.duration)
      : super('set_timer',
            params: {'seconds': duration.inSeconds},
            icon: Icons.timer_outlined);

  final Duration duration;
}

class NextStepCommand extends OpenUiCommand {
  const NextStepCommand()
      : super('next_step', icon: Icons.arrow_forward_rounded);
}

class AskCommand extends OpenUiCommand {
  AskCommand(this.text) : super('ask', params: {'text': text}, keepsCard: true);

  final String text;
}

OpenUiCommand? mapTaraAction(OuAction a) {
  switch (a.name) {
    case 'Tara':
      final verb = litString(a.args, 0);
      if (verb == 'next_step') return const NextStepCommand();
      if (verb == 'set_timer') {
        final minutes = litMapNum(a.args, 1, 'minutes');
        if (minutes == null || minutes <= 0 || minutes > maxTimerMinutes) {
          return null;
        }
        final seconds = (minutes * 60).round();
        if (seconds < 1) return null;
        return SetTimerCommand(Duration(seconds: seconds));
      }
      return null;
    case 'ToAssistant':
      final text = litString(a.args, 0)?.trim();
      if (text == null || text.isEmpty) return null;
      return AskCommand(
          text.length > maxAskLength ? text.substring(0, maxAskLength) : text);
    default:
      return null;
  }
}
