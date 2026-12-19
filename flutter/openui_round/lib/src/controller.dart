/// Holds a streamed card and decides when it goes.
///
/// Feed it events shaped `{"seq": int, "text": string, "done": bool}`, for
/// example from a server-sent event stream:
///
/// - `text` is the whole OpenUI Lang program so far (it grows per chunk);
///   an empty `text` clears the card. A producer may open every turn with
///   `(seq, "", false)`, so an empty text does not close its seq: the
///   turn's own chunks still follow it.
/// - `seq` rises per voice turn. A lower seq than the current one is stale
///   and ignored; a turn the user dismissed stays dismissed even if more of
///   its chunks arrive.
/// - The card goes on a tap away ([dismiss]), when a new wake word starts
///   listening from idle ([onVoicePhase]; the assistant's own question or
///   follow-up window keeps it), or [linger] after the last event (normally
///   the `done` one; a stream that stalls without `done` goes the same way,
///   so a card can never stay stuck with its buttons disabled), and never
///   later than [maxOnScreen] after the turn's first card.
/// - `{"reset": true}` (send it on every new connection to the producer,
///   since a restarted producer counts seq from the start again) clears the
///   card and forgets the seq.
///
/// Never throws on any input.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'openui_lang.dart';

/// Where the voice assistant is in a conversation, as far as the card cares.
enum VoicePhase {
  /// No conversation.
  idle,

  /// Listening to the user (after a wake word, or for a follow-up).
  listening,

  /// Working out an answer.
  thinking,

  /// Speaking its answer.
  replying,
}

class GenUiController extends ChangeNotifier {
  GenUiController({
    this.linger = const Duration(seconds: 30),
    this.maxOnScreen = const Duration(seconds: 45),
  });

  /// The longest one turn's card stays up, from its first event, however
  /// the stream behaves: a card must never trap the screen.
  final Duration maxOnScreen;
  Timer? _maxTimer;

  /// How long a card stays after its last event.
  final Duration linger;

  OuProgram? _program;
  bool _streaming = false;
  int _seq = 0;

  /// The seq the user last dismissed; its later chunks are ignored. Null
  /// until a dismissal, so a producer that counts from 0 still shows its
  /// first card.
  int? _closedSeq;
  VoicePhase _phase = VoicePhase.idle;
  Timer? _lingerTimer;
  bool _disposed = false;

  /// The card to show, or null for none. A chunk with no root statement yet
  /// shows nothing (a new turn's rootless first chunk takes the old card
  /// away). A root whose children have not streamed in yet is shown as it
  /// is, so the scrim can stand for a moment over an empty card until they
  /// arrive.
  OuProgram? get program => _program;

  /// True while the current card is still streaming in (its buttons stay
  /// disabled).
  bool get streaming => _streaming;

  /// The seq of the latest accepted event.
  int get seq => _seq;

  /// Applies one `genui` event.
  void onEvent(Map<String, dynamic> data) {
    if (_disposed) return;
    try {
      _apply(data);
    } catch (_) {
      // The contract is never to throw; a bad frame changes nothing.
    }
  }

  void _apply(Map<String, dynamic> data) {
    if (data['reset'] == true) {
      _seq = 0;
      _closedSeq = null;
      _clear();
      return;
    }
    final rawSeq = data['seq'];
    final text = data['text'];
    if (rawSeq is! num || rawSeq != rawSeq.roundToDouble() || text is! String) {
      return;
    }
    final seq = rawSeq.toInt();
    final closed = _closedSeq;
    if (seq < _seq || (closed != null && seq <= closed)) return;
    final done = data['done'] == true;
    final newTurn = seq != _seq;
    _seq = seq;
    if (newTurn) {
      // A new turn's limit starts with its first card (below), not here:
      // a producer may open every turn with an empty event that clears.
      _maxTimer?.cancel();
      _maxTimer = null;
    }

    if (text.isEmpty) {
      _clear();
      return;
    }

    final parsed = parseOpenUiLang(text);
    if (parsed.root != null) {
      _program = parsed;
    } else if (newTurn) {
      // A new turn whose first chunk has no root yet: the old card goes.
      _program = null;
    }
    _streaming = !done;
    // Counted from the moment this turn first has something on screen
    // (or is streaming), whatever seq it uses, so an empty opener
    // and a turn numbered 0 are covered too.
    _maxTimer ??= Timer(maxOnScreen, dismiss);
    _armLinger();
    notifyListeners();
  }

  /// Takes the card away (a tap outside it, an action that completed).
  void dismiss() {
    if (_disposed) return;
    _closedSeq = _seq;
    _clear();
  }

  /// Fed every voice phase; the change from [VoicePhase.idle] to
  /// [VoicePhase.listening] (a fresh wake word) dismisses the card.
  /// `thinking` or `replying` to `listening` does not: the assistant listens
  /// again for its own questions and for a follow-up window, and the card
  /// stays for those. A phase that stays `listening` does not dismiss again.
  /// With no card up it closes no seq: the next turn's opener
  /// `(N+1, "", false)` can arrive before the phase change, and a producer
  /// may number its first turn 0.
  void onVoicePhase(VoicePhase p) {
    if (_disposed) return;
    final was = _phase;
    _phase = p;
    if (p == VoicePhase.listening &&
        was == VoicePhase.idle &&
        (_program != null || _streaming)) {
      dismiss();
    }
  }

  void _clear() {
    _lingerTimer?.cancel();
    _lingerTimer = null;
    _maxTimer?.cancel();
    _maxTimer = null;
    final changed = _program != null || _streaming;
    _program = null;
    _streaming = false;
    if (changed) notifyListeners();
  }

  void _armLinger() {
    _lingerTimer?.cancel();
    _lingerTimer = Timer(linger, dismiss);
  }

  @override
  void dispose() {
    _disposed = true;
    _lingerTimer?.cancel();
    _lingerTimer = null;
    _maxTimer?.cancel();
    _maxTimer = null;
    super.dispose();
  }
}
