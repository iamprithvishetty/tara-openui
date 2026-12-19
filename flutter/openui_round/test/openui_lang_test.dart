import 'package:flutter_test/flutter_test.dart';
import 'package:openui_round/openui_round.dart';

void main() {
  group('parseOpenUiLang', () {
    const program = 'root = Stack([t, g])\n'
        't = Title("Oil check")\n'
        'g = PanTemp(180)\n';

    test('parsesStatementsAndRoot', () {
      final p = parseOpenUiLang(program);
      final root = p.root as OuCall;
      expect(root.name, 'Stack');
      final items = (root.args[0] as OuList).items;
      expect(items.length, 2);
      expect(items.every((e) => e is OuRef), isTrue);
      final g = p.resolve(const OuRef('g')) as OuCall;
      expect(g.name, 'PanTemp');
      expect((g.args[0] as OuLit).value, 180);
    });

    test('parsesLiteralsListsMapsActions', () {
      final p = parseOpenUiLang(
          'b = Button("Start 5 min", @Tara("set_timer", {minutes: 5}))\n'
          'l = L([true, false, null, -2.5, "a\\"b\\nc"])\n'
          'm = M({"k": 1, x: "y"})\n');
      final b = p.statements['b'] as OuCall;
      final a = b.args[1] as OuAction;
      expect(a.name, 'Tara');
      expect((a.args[0] as OuLit).value, 'set_timer');
      final m = a.args[1] as OuMap;
      expect((m.entries['minutes'] as OuLit).value, 5);
      final l = ((p.statements['l'] as OuCall).args[0] as OuList)
          .items
          .map((e) => (e as OuLit).value)
          .toList();
      expect(l, [true, false, null, -2.5, 'a"b\nc']);
      final mm = (p.statements['m'] as OuCall).args[0] as OuMap;
      expect(mm.entries.keys, ['k', 'x']);
    });

    test('ignoresUnterminatedLastLine', () {
      final p = parseOpenUiLang('root = Stack([a])\na = Title("Hal');
      expect(p.statements.containsKey('a'), isFalse);
      expect(p.root, isNotNull);
    });

    test('ignoresCodeFencesAndProse', () {
      final p = parseOpenUiLang('```openui\nHere is your card:\n$program```\n');
      expect(p.statements.keys.toSet(), {'root', 't', 'g'});
    });

    test('noRootFallsBackToFirstStack', () {
      final p = parseOpenUiLang('page = Stack([x])\n');
      expect((p.root as OuCall).name, 'Stack');
    });

    test('malformedLineSkipped', () {
      final p = parseOpenUiLang('x = Title("a"\ny = Title("b")\n');
      expect(p.statements.containsKey('x'), isFalse);
      expect(p.statements.containsKey('y'), isTrue);
    });

    test('lastLineWithoutNewlineParsedWhenComplete', () {
      final p = parseOpenUiLang('y = Title("b")');
      expect(p.statements.containsKey('y'), isTrue);
    });

    test('lastDefinitionWins', () {
      final p = parseOpenUiLang('a = 1\na = 2\n');
      expect((p.statements['a'] as OuLit).value, 2);
    });

    test('refCycleResolvesNull', () {
      final p = parseOpenUiLang('a = b\nb = a\n');
      expect(p.resolve(const OuRef('a')), isNull);
      expect(p.resolve(const OuRef('nope')), isNull);
    });

    test('streamingPrefixesNeverThrow', () {
      for (var i = 0; i <= program.length; i++) {
        expect(() => parseOpenUiLang(program.substring(0, i)), returnsNormally);
      }
    });

    test('pathologicalInputsReturnNormally', () {
      final inputs = <String>[
        '[' * 10000,
        'root = ${'[' * 10000}',
        'root = ${'Stack(' * 5000}',
        'x = Action([@ToAssistant("a")])',
        'b = Button("Go", @OpenUrl("u"))',
        r'$v = 3',
        'q = Query("a")',
        r'a = "\u-123"',
        r'a = "\u12"',
        r'a = "x\u',
      ];
      for (final input in inputs) {
        expect(() => parseOpenUiLang(input), returnsNormally,
            reason: input.length > 40 ? input.substring(0, 40) : input);
      }
    });

    test('dollarKeyDoesNotShadowPlainName', () {
      final p = parseOpenUiLang('count = 1\n\$count = 0\n');
      expect((p.statements['count'] as OuLit).value, 1);
      expect((p.statements[r'$count'] as OuLit).value, 0);
    });

    test('richProgramEveryPrefixNeverThrows', () {
      const rich = 'root = Stack([t, b])\n'
          'b = Button("Go \\"now\\"\\n\\u00e9", @Tara("set_timer", {minutes: 5, "k": [1, -2.5, true, null]}))\n'
          '\$v = Query("a")\n'
          't = Title("x")\n';
      for (var i = 0; i <= rich.length; i++) {
        expect(() => parseOpenUiLang(rich.substring(0, i)), returnsNormally,
            reason: 'prefix $i');
      }
      expect(parseOpenUiLang(rich).statements.length, 4);
    });
  });
}
