// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum TwentyQuestionsPhase {
  /// The knower — and only the knower — sees the secret, and may swap it for
  /// one of their own.
  reveal,

  /// Everyone else asks yes/no questions and races to be first with the answer.
  asking,

  result,
}

/// The complete truth about a round.
///
/// The mirror image of Who Am I?: there, one player is kept in the dark and
/// everyone else knows. Here, one player knows and everyone else is in the
/// dark. Same content bank, inverted information.
class TwentyQuestionsState {
  final List<PlayerId> playerOrder;

  /// The one player who knows. Public information.
  final PlayerId knowerId;

  /// What the guessers are chasing. Either drawn from the bank or typed by the
  /// knower — see [isCustomSecret].
  final String secret;

  /// Whether the knower replaced the generated word with their own.
  ///
  /// Public on purpose. It genuinely changes how you play: a word from the bank
  /// is a common noun, whereas the knower's own choice could be their flatmate
  /// or a running joke, and the table deserves to know which game they're in.
  final bool isCustomSecret;

  final int questionsAsked;
  final TwentyQuestionsPhase phase;

  /// Who got it, or null if nobody did.
  final PlayerId? winnerId;

  const TwentyQuestionsState({
    required this.playerOrder,
    required this.knowerId,
    required this.secret,
    required this.isCustomSecret,
    required this.questionsAsked,
    required this.phase,
    this.winnerId,
  });

  /// The question ceiling that gives the game its name.
  static const kQuestionLimit = 20;

  TwentyQuestionsState copyWith({
    String? secret,
    bool? isCustomSecret,
    int? questionsAsked,
    TwentyQuestionsPhase? phase,
    PlayerId? winnerId,
  }) => TwentyQuestionsState(
    playerOrder: playerOrder,
    knowerId: knowerId,
    secret: secret ?? this.secret,
    isCustomSecret: isCustomSecret ?? this.isCustomSecret,
    questionsAsked: questionsAsked ?? this.questionsAsked,
    phase: phase ?? this.phase,
    winnerId: winnerId ?? this.winnerId,
  );

  bool isKnower(PlayerId id) => id == knowerId;

  /// Null for everyone except the knower.
  String? secretFor(PlayerId id) => isKnower(id) ? secret : null;

  List<PlayerId> get guessers =>
      playerOrder.where((id) => id != knowerId).toList();

  int get questionsRemaining => kQuestionLimit - questionsAsked;

  bool get outOfQuestions => questionsAsked >= kQuestionLimit;

  bool get nobodyGuessed =>
      phase == TwentyQuestionsPhase.result && winnerId == null;
}

sealed class TwentyQuestionsMove {
  const TwentyQuestionsMove();
}

/// Replace the generated word with the knower's own.
///
/// The first free-text input in the app, so it's also the first move that can
/// carry junk. Validation lives in the engine rather than the text field: in
/// Step 9 this string arrives over a radio from another device, where there is
/// no text field to have validated it.
final class SetOwnSecret extends TwentyQuestionsMove {
  final String secret;
  const SetOwnSecret(this.secret);
}

/// The knower is happy with the word; start the round.
final class ConfirmSecret extends TwentyQuestionsMove {
  const ConfirmSecret();
}

final class CountQuestion extends TwentyQuestionsMove {
  const CountQuestion();
}

final class UncountQuestion extends TwentyQuestionsMove {
  const UncountQuestion();
}

/// Someone guessed right. The knower decides who — the app never adjudicates
/// whether a guess was close enough.
final class DeclareWinner extends TwentyQuestionsMove {
  final PlayerId winnerId;
  const DeclareWinner(this.winnerId);
}

/// Questions ran out, or the table gave up.
final class DeclareNobodyGuessed extends TwentyQuestionsMove {
  const DeclareNobodyGuessed();
}

/// What one player may know.
class TwentyQuestionsView {
  final TwentyQuestionsPhase phase;

  final bool youAreTheKnower;

  /// Null for every guesser, at every phase before the result.
  final String? secret;

  /// Public.
  final PlayerId knowerId;
  final bool isCustomSecret;

  final int questionsAsked;
  final int questionsRemaining;
  final int questionLimit;
  final bool outOfQuestions;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final String? revealedSecret;
  final PlayerId? winnerId;
  final bool? nobodyGuessed;

  const TwentyQuestionsView({
    required this.phase,
    required this.youAreTheKnower,
    required this.knowerId,
    required this.isCustomSecret,
    required this.questionsAsked,
    required this.questionsRemaining,
    required this.questionLimit,
    required this.outOfQuestions,
    required this.totalPlayers,
    this.secret,
    this.revealedSecret,
    this.winnerId,
    this.nobodyGuessed,
  });
}
