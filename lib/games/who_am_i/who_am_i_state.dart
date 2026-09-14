// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum WhoAmIPhase {
  /// Everyone except the guesser looks at the secret — together, in one go.
  reveal,

  /// The guesser asks yes/no questions out loud. The app counts, nothing more.
  asking,

  result,
}

/// The complete truth about a round.
///
/// Much smaller than Imposter's or Spyfall's state, and that's the point: this
/// game deliberately does almost nothing. The group answers questions verbally
/// and decides between themselves what counts as a question and whether a guess
/// was close enough. Encoding those judgements would make the app an arbiter it
/// has no business being — see the note on [questionsAsked].
class WhoAmIState {
  final List<PlayerId> playerOrder;

  /// The one player kept in the dark. Public information — everybody, including
  /// the guesser, knows who is guessing.
  final PlayerId guesserId;

  /// The thing the guesser is trying to name.
  final String secret;

  /// Purely a tally.
  ///
  /// No limit, and no record of the answers. The app cannot know whether
  /// "is it bigger than a car?" was a real question or a clarification, and it
  /// certainly cannot judge whether "a big cat" counts as guessing *Tiger*.
  /// A group settles that in half a second by talking; an app that tried would
  /// be wrong often and infuriating when it was.
  final int questionsAsked;

  final WhoAmIPhase phase;

  /// Whether the group has confirmed they've seen the secret.
  final bool secretSeen;

  /// Set at the end: did the guesser get there? Null until then.
  final bool? guesserWon;

  const WhoAmIState({
    required this.playerOrder,
    required this.guesserId,
    required this.secret,
    required this.questionsAsked,
    required this.phase,
    required this.secretSeen,
    this.guesserWon,
  });

  WhoAmIState copyWith({
    int? questionsAsked,
    WhoAmIPhase? phase,
    bool? secretSeen,
    bool? guesserWon,
  }) => WhoAmIState(
    playerOrder: playerOrder,
    guesserId: guesserId,
    secret: secret,
    questionsAsked: questionsAsked ?? this.questionsAsked,
    phase: phase ?? this.phase,
    secretSeen: secretSeen ?? this.secretSeen,
    guesserWon: guesserWon ?? this.guesserWon,
  );

  bool isGuesser(PlayerId id) => id == guesserId;

  /// Null for the guesser — genuinely absent, not hidden by the UI.
  String? secretFor(PlayerId id) => isGuesser(id) ? null : secret;

  /// Everyone who can see the secret.
  List<PlayerId> get knowers =>
      playerOrder.where((id) => id != guesserId).toList();
}

sealed class WhoAmIMove {
  const WhoAmIMove();
}

/// "We've all seen it." Sent by anyone who isn't the guesser.
///
/// Unlike Imposter and Spyfall there is no per-player reveal loop: the whole
/// group can look at once while the guesser covers their eyes, so one
/// acknowledgement is enough and passing the phone round would be busywork.
final class ConfirmSecretSeen extends WhoAmIMove {
  const ConfirmSecretSeen();
}

final class CountQuestion extends WhoAmIMove {
  const CountQuestion();
}

/// Undo a miscount. Someone will double-tap; the counter is social currency
/// ("you've had fifteen already") so it needs to be correctable.
final class UncountQuestion extends WhoAmIMove {
  const UncountQuestion();
}

/// End the round. [guesserWon] is the group's verdict, not the app's.
final class FinishRound extends WhoAmIMove {
  final bool guesserWon;
  const FinishRound({required this.guesserWon});
}

/// What one player may know.
class WhoAmIView {
  final WhoAmIPhase phase;

  final bool youAreTheGuesser;

  /// Null for the guesser, at every phase until the result.
  final String? secret;

  /// Public — everyone knows who's guessing.
  final PlayerId guesserId;

  final int questionsAsked;
  final bool secretSeen;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final String? revealedSecret;
  final bool? guesserWon;

  const WhoAmIView({
    required this.phase,
    required this.youAreTheGuesser,
    required this.guesserId,
    required this.questionsAsked,
    required this.secretSeen,
    required this.totalPlayers,
    this.secret,
    this.revealedSecret,
    this.guesserWon,
  });
}
