/// OpenUI Lang the demo streams, in order. The first is the package's test
/// fixture, Gemini's answer to "Hey Tara, is my oil ready?" captured from a
/// live run; the others are written by hand in the same style.
library;

/// One card and the question it answers.
class SampleCard {
  const SampleCard(this.prompt, this.text, {required this.panC});

  /// What the user said (shown under the panel).
  final String prompt;

  /// The OpenUI Lang the model streams back.
  final String text;

  /// Where the simulated pan reading drifts while this card is up.
  final double panC;
}

/// Identical to `test/fixtures/genui_sample.txt` (a test checks this).
const String fixtureCard = 'root = Stack([title, callout, temp, cam])\n'
    'title = Title("Tadka Dal")\n'
    'callout = Callout("Oil is at frying temperature.", "good")\n'
    'temp = PanTemp(180)\n'
    'cam = CameraPeek()\n';

const List<SampleCard> sampleCards = [
  SampleCard('"Hey Tara, is my oil ready?"', fixtureCard, panC: 178),
  SampleCard(
    '"Hey Tara, what do I do next?"',
    'root = Stack([title, steps, timer, next])\n'
        'title = Title("Tempering")\n'
        'steps = Steps(["Add cumin seeds", "Add garlic", "Stir 30 seconds"])\n'
        'timer = Button("Start 5 min", @Tara("set_timer", {minutes: 5}))\n'
        'next = Button("Next step", @Tara("next_step"))\n',
    panC: 176,
  ),
  SampleCard(
    '(no prompt: the pan got too hot)',
    'root = Stack([title, warn, temp, ask])\n'
        'title = Title("Pan is very hot")\n'
        'warn = Callout("Lower the flame before adding garlic.", "warn")\n'
        'temp = PanTemp(180)\n'
        'ask = Button("Why does it matter?", '
        '@ToAssistant("Why does a very hot pan matter for garlic?"))\n',
    panC: 214,
  ),
];

/// The card streamed after a `@ToAssistant` button is tapped.
const SampleCard followUpCard = SampleCard(
  '(follow-up from the card)',
  'root = Stack([title, why, stat])\n'
      'title = Title("Garlic burns fast")\n'
      'why = Callout("Above 200°C it turns bitter in seconds.", "info")\n'
      'stat = Stat("Aim for", "170-180°C")\n',
  panC: 205,
);
