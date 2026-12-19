/// What a card's buttons ask the app to do.
///
/// The model writes a button's action in OpenUI Lang (`@Name(args...)`). The
/// app decides which of those it supports with an [OpenUiActionMapper]: it
/// returns an [OpenUiCommand] for an action it can run, or null to ignore it.
/// The card enables a button only when its action maps, and the overlay hands
/// the mapped command to the app's [OpenUiCommandRunner].
library;

import 'package:flutter/widgets.dart';

import 'openui_lang.dart';

/// An app-defined command a card button asks for.
///
/// Subclass it for typed commands, or use [name] and [params] directly.
class OpenUiCommand {
  const OpenUiCommand(
    this.name, {
    this.params,
    this.icon,
    this.keepsCard = false,
  });

  /// What to do, in the app's own terms.
  final String name;

  /// Its arguments, if any.
  final Map<String, Object?>? params;

  /// Icon shown on the button before its label, if any.
  final IconData? icon;

  /// True when the card should stay up after the command succeeds (for
  /// example a follow-up question whose answer streams in as a new card).
  /// Otherwise a successful command takes the card away.
  final bool keepsCard;

  @override
  String toString() => 'OpenUiCommand($name, $params)';
}

/// Maps a button's action to a command, or null when the app cannot run it.
/// Must not throw; a mapper that does is treated as returning null.
typedef OpenUiActionMapper = OpenUiCommand? Function(OuAction action);

/// Runs a mapped command; completes with true when it worked.
typedef OpenUiCommandRunner = Future<bool> Function(OpenUiCommand command);

/// Calls [mapper] and turns a throw into null.
OpenUiCommand? safeMap(OpenUiActionMapper mapper, OuAction action) {
  try {
    return mapper(action);
  } catch (_) {
    return null;
  }
}

/// The [i]th argument of [args] when it is a string literal, else null.
/// A helper for writing mappers.
String? litString(List<OuValue> args, int i) {
  if (i < 0 || i >= args.length) return null;
  final v = args[i];
  if (v is OuLit && v.value is String) return v.value as String;
  return null;
}

/// The finite number at [key] of the map in the [i]th argument of [args],
/// else null. A helper for writing mappers (`@Act("x", {minutes: 5})`).
num? litMapNum(List<OuValue> args, int i, String key) {
  if (i < 0 || i >= args.length) return null;
  final opts = args[i];
  if (opts is! OuMap) return null;
  final v = opts.entries[key];
  if (v is! OuLit) return null;
  final n = v.value;
  if (n is! num || !n.isFinite) return null;
  return n;
}
