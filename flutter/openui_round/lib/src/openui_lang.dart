/// Parser for OpenUI Lang, the line-based card language the LLM emits.
///
/// One statement per line: `name = Expr`. Arguments are positional,
/// `@Name(...)` is an action, strings are double quoted with backslash
/// escapes. The parser is tolerant: it never throws, skips lines it cannot
/// parse (prose, code fences, truncated streaming tails) and keeps the last
/// definition of a name.
library;

sealed class OuValue {
  const OuValue();
}

/// A literal: String, num, bool or null.
class OuLit extends OuValue {
  final Object? value;
  const OuLit(this.value);
}

class OuList extends OuValue {
  final List<OuValue> items;
  const OuList(this.items);
}

class OuMap extends OuValue {
  final Map<String, OuValue> entries;
  const OuMap(this.entries);
}

class OuRef extends OuValue {
  final String name;
  const OuRef(this.name);
}

/// `Component(...)`.
class OuCall extends OuValue {
  final String name;
  final List<OuValue> args;
  const OuCall(this.name, [this.args = const []]);
}

/// `@Name(...)`.
class OuAction extends OuValue {
  final String name;
  final List<OuValue> args;
  const OuAction(this.name, [this.args = const []]);
}

class OuProgram {
  /// Statements by name; the last definition wins.
  final Map<String, OuValue> statements;
  const OuProgram(this.statements);

  static const int _maxDepth = 16;

  /// The `root` statement, else the first statement that is a `Stack` call.
  OuValue? get root {
    final r = statements['root'];
    if (r != null) return r;
    for (final v in statements.values) {
      if (v is OuCall && v.name == 'Stack') return v;
    }
    return null;
  }

  /// Follows [OuRef] chains. Null for unknown names, cycles or chains deeper
  /// than 16.
  OuValue? resolve(OuValue v) {
    var cur = v;
    for (var i = 0; i <= _maxDepth; i++) {
      if (cur is! OuRef) return cur;
      final next = statements[cur.name];
      if (next == null) return null;
      cur = next;
    }
    return null;
  }
}

final RegExp _stmt = RegExp(r'^\s*(\$?[A-Za-z_]\w*)\s*=');

/// Parses [text]. Never throws.
OuProgram parseOpenUiLang(String text) {
  final out = <String, OuValue>{};
  try {
    for (final line in text.split('\n')) {
      final m = _stmt.firstMatch(line);
      if (m == null) continue;
      try {
        final p = _Parser(line, m.end);
        final v = p.parseExpr();
        p.skipWs();
        if (!p.atEnd) continue;
        out[m.group(1)!] = v;
      } on _ParseError {
        continue;
      } on RangeError {
        continue;
      }
    }
  } catch (_) {
    // Defensive: the contract is never to throw.
  }
  return OuProgram(out);
}

class _ParseError implements Exception {
  const _ParseError();
}

class _Parser {
  final String s;
  int i;
  int _depth = 0;
  _Parser(this.s, this.i);

  static const int _maxNest = 64;

  bool get atEnd => i >= s.length;

  void skipWs() {
    while (i < s.length && (s[i] == ' ' || s[i] == '\t' || s[i] == '\r')) {
      i++;
    }
  }

  Never _fail() => throw const _ParseError();

  static bool _isIdStart(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || u == 95;
  }

  static bool _isIdChar(String c) {
    final u = c.codeUnitAt(0);
    return _isIdStart(c) || (u >= 48 && u <= 57);
  }

  OuValue parseExpr() {
    if (++_depth > _maxNest) _fail();
    try {
      return _expr();
    } finally {
      _depth--;
    }
  }

  OuValue _expr() {
    skipWs();
    if (atEnd) _fail();
    final c = s[i];
    if (c == '"') return OuLit(_string());
    if (c == '[') return _list();
    if (c == '{') return _map();
    if (c == '@') {
      i++;
      final name = _ident();
      skipWs();
      if (atEnd || s[i] != '(') _fail();
      return OuAction(name, _args());
    }
    if (c == '-' ||
        c == '+' ||
        (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57)) {
      return OuLit(_number());
    }
    if (c == '.') return OuLit(_number());
    if (_isIdStart(c) || c == r'$') {
      final name = _ident();
      skipWs();
      if (!atEnd && s[i] == '(') return OuCall(name, _args());
      switch (name) {
        case 'true':
          return const OuLit(true);
        case 'false':
          return const OuLit(false);
        case 'null':
          return const OuLit(null);
      }
      return OuRef(name);
    }
    _fail();
  }

  String _ident() {
    final start = i;
    if (!atEnd && s[i] == r'$') i++;
    if (atEnd || !_isIdStart(s[i])) _fail();
    while (!atEnd && _isIdChar(s[i])) {
      i++;
    }
    return s.substring(start, i);
  }

  num _number() {
    final m =
        RegExp(r'[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?').matchAsPrefix(s, i);
    if (m == null) _fail();
    i = m.end;
    final t = m.group(0)!;
    final n =
        num.tryParse(t) ?? (t.endsWith('.') ? num.tryParse('${t}0') : null);
    if (n == null) _fail();
    return n;
  }

  String _string() {
    i++; // opening quote
    final b = StringBuffer();
    while (true) {
      if (atEnd) _fail(); // unterminated
      final c = s[i++];
      if (c == '"') return b.toString();
      if (c != '\\') {
        b.write(c);
        continue;
      }
      if (atEnd) _fail();
      final e = s[i++];
      switch (e) {
        case 'n':
          b.write('\n');
        case 't':
          b.write('\t');
        case 'r':
          b.write('\r');
        case 'u':
          if (i + 4 > s.length) _fail();
          final code = int.tryParse(s.substring(i, i + 4), radix: 16);
          if (code == null || code < 0) _fail();
          b.writeCharCode(code);
          i += 4;
        default:
          b.write(e); // \" \\ \/ and unknown escapes pass through
      }
    }
  }

  List<OuValue> _args() {
    i++; // (
    final args = <OuValue>[];
    skipWs();
    if (!atEnd && s[i] == ')') {
      i++;
      return args;
    }
    while (true) {
      args.add(parseExpr());
      skipWs();
      if (atEnd) _fail();
      if (s[i] == ',') {
        i++;
        skipWs();
        if (!atEnd && s[i] == ')') {
          i++;
          return args; // trailing comma
        }
        continue;
      }
      if (s[i] == ')') {
        i++;
        return args;
      }
      _fail();
    }
  }

  OuList _list() {
    i++; // [
    final items = <OuValue>[];
    skipWs();
    if (!atEnd && s[i] == ']') {
      i++;
      return OuList(items);
    }
    while (true) {
      items.add(parseExpr());
      skipWs();
      if (atEnd) _fail();
      if (s[i] == ',') {
        i++;
        skipWs();
        if (!atEnd && s[i] == ']') {
          i++;
          return OuList(items);
        }
        continue;
      }
      if (s[i] == ']') {
        i++;
        return OuList(items);
      }
      _fail();
    }
  }

  OuMap _map() {
    i++; // {
    final entries = <String, OuValue>{};
    skipWs();
    if (!atEnd && s[i] == '}') {
      i++;
      return OuMap(entries);
    }
    while (true) {
      skipWs();
      if (atEnd) _fail();
      final String key;
      if (s[i] == '"') {
        key = _string();
      } else {
        key = _ident();
      }
      skipWs();
      if (atEnd || s[i] != ':') _fail();
      i++;
      entries[key] = parseExpr();
      skipWs();
      if (atEnd) _fail();
      if (s[i] == ',') {
        i++;
        skipWs();
        if (!atEnd && s[i] == '}') {
          i++;
          return OuMap(entries);
        }
        continue;
      }
      if (s[i] == '}') {
        i++;
        return OuMap(entries);
      }
      _fail();
    }
  }
}
