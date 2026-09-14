// PURE DART. No Flutter imports.
import '../../content/taboo_cards.dart';
import '../../core/player.dart';

enum TabooTeam { a, b }

enum TabooPhase {
  /// The card is picked, the phone is with the clue-giver, but the clock
  /// has not started — mirrors [CharadesPhase.ready] in `charades_state.dart`.
  /// The pass-phone screen and the "ready to describe" screen live in this
  /// window.
  ready,

  /// The clock is running. Guesses are being shouted, the clue-giver taps
  /// Got it! or Skip.
  active,

  gameOver,
}

/// One card and what happened to it.
class TabooCall {
  final String word;
  final bool correct;
  final TabooTeam team;

  const TabooCall({
    required this.word,
    required this.correct,
    required this.team,
  });

  Map<String, Object?> toJson() => {
    'word': word,
    'correct': correct,
    'team': team.name,
  };

  factory TabooCall.fromJson(Map<String, Object?> json) => TabooCall(
    word: json['word']! as String,
    correct: json['correct']! as bool,
    team: TabooTeam.values.byName(json['team']! as String),
  );
}

/// The complete truth about a game of Taboo.
///
/// **Team split.** Players are dealt to teams by alternating seat order —
/// seat 0 to team A, seat 1 to team B, seat 2 to team A, and so on. It needs
/// no randomness and no configuration screen, and it keeps the teams within
/// one player of each other for any table size from 4 to 12.
///
/// **Clue-giver rotation.** Each team keeps its own turn index into its own
/// roster. Turns alternate strictly A, B, A, B... and within a team the next
/// person in seat order gives the clue, wrapping back to the start once
/// everyone on that team has had a go.
///
/// **What's secret.** [currentCard] is the one genuinely secret value in this
/// game — unlike Charades, where geometry (the phone facing away) does the
/// hiding, here the taboo words must never reach the guessing team's eyes or
/// the round is ruined. See [TabooView.card], which is non-null only for the
/// current clue-giver.
class TabooState {
  final List<PlayerId> playerOrder;
  final List<PlayerId> teamA;
  final List<PlayerId> teamB;

  final TabooTeam currentTeam;

  /// Index into the current team's roster for whoever gives the next clue.
  /// Advances only when a turn ends (on [TimeExpired]), never mid-turn.
  final int teamATurnIndex;
  final int teamBTurnIndex;

  /// Undrawn cards, shuffled at deal and reshuffled if the deck runs dry.
  final List<TabooCard> deck;
  final TabooCard currentCard;

  final List<TabooCall> calls;

  final int scoreA;
  final int scoreB;

  final TabooPhase phase;

  const TabooState({
    required this.playerOrder,
    required this.teamA,
    required this.teamB,
    required this.currentTeam,
    required this.teamATurnIndex,
    required this.teamBTurnIndex,
    required this.deck,
    required this.currentCard,
    required this.calls,
    required this.scoreA,
    required this.scoreB,
    required this.phase,
  });

  /// First team to this many points wins, checked whenever a turn ends.
  static const kTargetScore = 30;

  TabooState copyWith({
    TabooTeam? currentTeam,
    int? teamATurnIndex,
    int? teamBTurnIndex,
    List<TabooCard>? deck,
    TabooCard? currentCard,
    List<TabooCall>? calls,
    int? scoreA,
    int? scoreB,
    TabooPhase? phase,
  }) => TabooState(
    playerOrder: playerOrder,
    teamA: teamA,
    teamB: teamB,
    currentTeam: currentTeam ?? this.currentTeam,
    teamATurnIndex: teamATurnIndex ?? this.teamATurnIndex,
    teamBTurnIndex: teamBTurnIndex ?? this.teamBTurnIndex,
    deck: deck ?? this.deck,
    currentCard: currentCard ?? this.currentCard,
    calls: calls ?? this.calls,
    scoreA: scoreA ?? this.scoreA,
    scoreB: scoreB ?? this.scoreB,
    phase: phase ?? this.phase,
  );

  List<PlayerId> rosterOf(TabooTeam team) => team == TabooTeam.a
      ? teamA
      : teamB;

  int turnIndexOf(TabooTeam team) =>
      team == TabooTeam.a ? teamATurnIndex : teamBTurnIndex;

  /// Whoever is holding the phone right now.
  PlayerId get clueGiverId {
    final roster = rosterOf(currentTeam);
    return roster[turnIndexOf(currentTeam) % roster.length];
  }

  int scoreOf(TabooTeam team) => team == TabooTeam.a ? scoreA : scoreB;

  TabooTeam get otherTeam =>
      currentTeam == TabooTeam.a ? TabooTeam.b : TabooTeam.a;

  int get correctCount =>
      calls.where((c) => c.correct && c.team == currentTeam).length;
  int get skippedCount =>
      calls.where((c) => !c.correct && c.team == currentTeam).length;

  /// The winner once [phase] is [TabooPhase.gameOver], null before that.
  TabooTeam? get winner {
    if (phase != TabooPhase.gameOver) return null;
    return scoreA >= scoreB ? TabooTeam.a : TabooTeam.b;
  }
}

sealed class TabooMove {
  const TabooMove();
}

/// The clue-giver has the phone, has seen the word, and starts the clock.
final class StartTurn extends TabooMove {
  const StartTurn();
}

final class MarkCorrect extends TabooMove {
  const MarkCorrect();
}

/// The clue-giver skips the card. No penalty — see `taboo_engine.dart` for
/// why: it matches how `MarkPassed` already works in `charades_engine.dart`,
/// and a penalty just teaches groups to never skip a hard card, which is a
/// worse game than skipping freely and losing the tempo instead.
final class MarkSkip extends TabooMove {
  const MarkSkip();
}

/// The round timer hit zero. An explicit move rather than a real clock inside
/// the engine, exactly as `charades_engine.dart`'s `EndRound` does it — the
/// engine has no idea wall-clock time exists, only that something told it the
/// turn is over.
final class TimeExpired extends TabooMove {
  const TimeExpired();
}

/// What one player may know.
class TabooView {
  final TabooPhase phase;
  final TabooTeam currentTeam;
  final PlayerId clueGiverId;
  final bool youAreClueGiver;

  /// The secret word and its taboo list. **Null for everyone except the
  /// current clue-giver** — this is the one place in the whole app where the
  /// hiding has to be done by software, because there is no lucky geometry to
  /// lean on the way there is in Charades.
  final TabooCard? card;

  final int scoreA;
  final int scoreB;
  final int correctThisTurn;
  final int skippedThisTurn;
  final List<PlayerId> teamA;
  final List<PlayerId> teamB;

  // --- Only populated once phase == gameOver ---
  final TabooTeam? winner;
  final List<TabooCall>? calls;

  const TabooView({
    required this.phase,
    required this.currentTeam,
    required this.clueGiverId,
    required this.youAreClueGiver,
    required this.scoreA,
    required this.scoreB,
    required this.correctThisTurn,
    required this.skippedThisTurn,
    required this.teamA,
    required this.teamB,
    this.card,
    this.winner,
    this.calls,
  });
}
