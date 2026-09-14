// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum CharadesPhase {
  /// Phone is being lifted to the forehead; nobody should be looking yet.
  ready,

  /// Words are flying past. Tilt to score or pass.
  playing,

  result,
}

/// One word and what happened to it.
class CharadesCall {
  final String word;
  final bool correct;

  const CharadesCall({required this.word, required this.correct});

  Map<String, Object?> toJson() => {'word': word, 'correct': correct};

  factory CharadesCall.fromJson(Map<String, Object?> json) => CharadesCall(
    word: json['word']! as String,
    correct: json['correct']! as bool,
  );
}

/// The complete truth about a round.
///
/// Note what is *not* here: anything about tilt, gravity or degrees. The
/// accelerometer is I/O, so it lives in the widget and reaches the engine only
/// as [MarkCorrect] or [MarkPassed]. That keeps rule #1 intact and means the
/// whole game is testable without a phone — which is how the tests below run.
class CharadesState {
  final List<PlayerId> playerOrder;

  /// Who has the phone on their forehead.
  final PlayerId holderId;

  /// Undrawn words, shuffled at deal.
  final List<String> deck;

  /// What they're guessing right now.
  final String currentWord;

  /// Everything called so far, in order.
  final List<CharadesCall> calls;

  final CharadesPhase phase;

  const CharadesState({
    required this.playerOrder,
    required this.holderId,
    required this.deck,
    required this.currentWord,
    required this.calls,
    required this.phase,
  });

  CharadesState copyWith({
    List<String>? deck,
    String? currentWord,
    List<CharadesCall>? calls,
    CharadesPhase? phase,
  }) => CharadesState(
    playerOrder: playerOrder,
    holderId: holderId,
    deck: deck ?? this.deck,
    currentWord: currentWord ?? this.currentWord,
    calls: calls ?? this.calls,
    phase: phase ?? this.phase,
  );

  int get correctCount => calls.where((c) => c.correct).length;
  int get passedCount => calls.where((c) => !c.correct).length;
}

sealed class CharadesMove {
  const CharadesMove();
}

/// The holder has the phone up and the round begins.
final class StartPlaying extends CharadesMove {
  const StartPlaying();
}

final class MarkCorrect extends CharadesMove {
  const MarkCorrect();
}

final class MarkPassed extends CharadesMove {
  const MarkPassed();
}

/// The clock ran out, or the group stopped early.
final class EndRound extends CharadesMove {
  const EndRound();
}

class CharadesView {
  final CharadesPhase phase;
  final PlayerId holderId;
  final bool youAreHolding;

  /// The word on screen.
  ///
  /// Public, and that is correct: the holder is the *only* person who cannot
  /// see it, because the screen is pointed away from them at their own
  /// forehead. Physical secrecy, not software secrecy — the one place in this
  /// app where the hiding is done by geometry.
  final String currentWord;

  final int correctCount;
  final int passedCount;
  final int wordsLeft;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final List<CharadesCall>? calls;

  const CharadesView({
    required this.phase,
    required this.holderId,
    required this.youAreHolding,
    required this.currentWord,
    required this.correctCount,
    required this.passedCount,
    required this.wordsLeft,
    required this.totalPlayers,
    this.calls,
  });
}
