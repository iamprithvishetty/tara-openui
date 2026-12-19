import 'package:flutter/material.dart';
import 'package:openui_round/openui_round.dart';

/// A mapper like a real app's: `@Tara("set_timer", {minutes: N})`,
/// `@Tara("next_step")` and `@ToAssistant("text")` map; nothing else does.
OpenUiCommand? testMapAction(OuAction a) {
  switch (a.name) {
    case 'Tara':
      final verb = litString(a.args, 0);
      if (verb == 'next_step') {
        return const OpenUiCommand('next_step',
            icon: Icons.arrow_forward_rounded);
      }
      if (verb == 'set_timer') {
        final m = litMapNum(a.args, 1, 'minutes');
        if (m == null || m <= 0 || m > 180) return null;
        return OpenUiCommand('set_timer',
            params: {'minutes': m}, icon: Icons.timer_outlined);
      }
      return null;
    case 'ToAssistant':
      final text = litString(a.args, 0)?.trim();
      if (text == null || text.isEmpty) return null;
      return OpenUiCommand('ask', params: {'text': text}, keepsCard: true);
    default:
      return null;
  }
}
