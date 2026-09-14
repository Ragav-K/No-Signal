// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/taboo_cards.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'taboo_state.dart';

class TabooEngine implements GameEngine<TabooState, TabooMove, TabooView> {
  const TabooEngine();

  /// Two teams of two, minimum.
  @override
  int get minPlayers => 4;

  @override
  int? get maxPlayers => 12;

  /// Per card the clue-giver's team gets past them.
  static const kPerCorrect = 1;

  /// Every player on the winning team, once the game ends. Fixed like
  /// Werewolf's `kWinnerPoints` rather than handing out the raw team score —
  /// see `werewolf_engine.dart`'s `roundScores` for the precedent. A flat
  /// award keeps the session leaderboard readable; the team score itself is
  /// still shown in the result screen for bragging rights.
  static const kWinnerPoints = 2;

  @override
  TabooState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Taboo needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (maxPlayers != null && setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Taboo takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    // Alternating seats keeps the two teams within one player of each other
    // for any table size, with no shuffling and no configuration screen.
    final teamA = <PlayerId>[];
    final teamB = <PlayerId>[];
    for (var i = 0; i < order.length; i++) {
      (i.isEven ? teamA : teamB).add(order[i]);
    }

    final deck = [...kTabooCards]..shuffle(rng);

    return TabooState(
      playerOrder: order,
      teamA: teamA,
      teamB: teamB,
      currentTeam: TabooTeam.a,
      teamATurnIndex: 0,
      teamBTurnIndex: 0,
      deck: deck.sublist(1),
      currentCard: deck.first,
      calls: const [],
      scoreA: 0,
      scoreB: 0,
      phase: TabooPhase.ready,
    );
  }

  @override
  MoveOutcome<TabooState> applyMove(TabooState state, TabooMove move) {
    switch (move) {
      case StartTurn():
        if (state.phase != TabooPhase.ready) {
          return const MoveRejected('The turn has already started');
        }
        return MoveAccepted(state.copyWith(phase: TabooPhase.active));

      case MarkCorrect():
        if (state.phase != TabooPhase.active) {
          return const MoveRejected('The turn is not running');
        }
        return MoveAccepted(_advance(state, correct: true));

      case MarkSkip():
        if (state.phase != TabooPhase.active) {
          return const MoveRejected('The turn is not running');
        }
        return MoveAccepted(_advance(state, correct: false));

      case TimeExpired():
        if (state.phase != TabooPhase.active) {
          return const MoveRejected('The turn is not running');
        }
        return MoveAccepted(_endTurn(state));
    }
  }

  /// Record the call, score it, and flip to the next card.
  TabooState _advance(TabooState state, {required bool correct}) {
    final calls = [
      ...state.calls,
      TabooCall(
        word: state.currentCard.word,
        correct: correct,
        team: state.currentTeam,
      ),
    ];

    final points = correct ? kPerCorrect : 0;
    final scoreA = state.scoreA + (state.currentTeam == TabooTeam.a
        ? points
        : 0);
    final scoreB = state.scoreB + (state.currentTeam == TabooTeam.b
        ? points
        : 0);

    // A fast team can burn through the deck inside one turn. Reshuffling
    // beats ending the turn on "no more cards", exactly as
    // `charades_engine.dart`'s `_advance` does for its word bank.
    if (state.deck.isEmpty) {
      final refilled = [...kTabooCards]..shuffle(Random(calls.length));
      return state.copyWith(
        calls: calls,
        scoreA: scoreA,
        scoreB: scoreB,
        currentCard: refilled.first,
        deck: refilled.sublist(1),
      );
    }

    return state.copyWith(
      calls: calls,
      scoreA: scoreA,
      scoreB: scoreB,
      currentCard: state.deck.first,
      deck: state.deck.sublist(1),
    );
  }

  /// The clock ran out. Hand the phone to the other team's next clue-giver,
  /// unless the team that just finished has already reached the target.
  TabooState _endTurn(TabooState state) {
    if (state.scoreA >= TabooState.kTargetScore ||
        state.scoreB >= TabooState.kTargetScore) {
      return state.copyWith(phase: TabooPhase.gameOver);
    }

    final finishedTeam = state.currentTeam;
    final nextTeam = state.otherTeam;

    // Advance the *finishing* team's turn index now, so the next time it is
    // their turn the roster has moved on to the next person.
    final nextTeamATurnIndex = finishedTeam == TabooTeam.a
        ? state.teamATurnIndex + 1
        : state.teamATurnIndex;
    final nextTeamBTurnIndex = finishedTeam == TabooTeam.b
        ? state.teamBTurnIndex + 1
        : state.teamBTurnIndex;

    return state.copyWith(
      currentTeam: nextTeam,
      teamATurnIndex: nextTeamATurnIndex,
      teamBTurnIndex: nextTeamBTurnIndex,
      phase: TabooPhase.ready,
    );
  }

  @override
  TabooView viewFor(TabooState state, PlayerId viewer) {
    final isClueGiver = viewer == state.clueGiverId;
    final over = state.phase == TabooPhase.gameOver;

    return TabooView(
      phase: state.phase,
      currentTeam: state.currentTeam,
      clueGiverId: state.clueGiverId,
      youAreClueGiver: isClueGiver,
      card: isClueGiver ? state.currentCard : null,
      scoreA: state.scoreA,
      scoreB: state.scoreB,
      correctThisTurn: state.correctCount,
      skippedThisTurn: state.skippedCount,
      teamA: state.teamA,
      teamB: state.teamB,
      winner: over ? state.winner : null,
      calls: over ? state.calls : null,
    );
  }

  @override
  bool isComplete(TabooState state) => state.phase == TabooPhase.gameOver;

  @override
  Map<PlayerId, int> roundScores(TabooState state) {
    if (!isComplete(state)) return const {};

    final winningRoster = state.winner == TabooTeam.a
        ? state.teamA
        : state.teamB;

    return {for (final id in winningRoster) id: kWinnerPoints};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(TabooState state, TabooMove move) =>
      switch (move) {
        // One phone, passed hand to hand. Every one of these is somebody
        // tapping the phone that is currently in the clue-giver's hand, same
        // as every move in `charades_engine.dart`.
        StartTurn() => const HostOnly(),
        MarkCorrect() => const HostOnly(),
        MarkSkip() => const HostOnly(),
        TimeExpired() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(TabooMove move) => switch (move) {
    StartTurn() => {'type': 'start'},
    MarkCorrect() => {'type': 'correct'},
    MarkSkip() => {'type': 'skip'},
    TimeExpired() => {'type': 'timeExpired'},
  };

  @override
  TabooMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'start' => const StartTurn(),
        'correct' => const MarkCorrect(),
        'skip' => const MarkSkip(),
        'timeExpired' => const TimeExpired(),
        final unknown => throw ArgumentError('Unknown Taboo move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(TabooView view) => {
    'phase': view.phase.name,
    'currentTeam': view.currentTeam.name,
    'clueGiverId': view.clueGiverId,
    'youAreClueGiver': view.youAreClueGiver,
    'card': view.card == null
        ? null
        : {'word': view.card!.word, 'tabooWords': view.card!.tabooWords},
    'scoreA': view.scoreA,
    'scoreB': view.scoreB,
    'correctThisTurn': view.correctThisTurn,
    'skippedThisTurn': view.skippedThisTurn,
    'teamA': view.teamA,
    'teamB': view.teamB,
    'winner': view.winner?.name,
    'calls': view.calls?.map((c) => c.toJson()).toList(),
  };

  @override
  TabooView viewFromJson(Map<String, Object?> json) => TabooView(
    phase: TabooPhase.values.byName(json['phase']! as String),
    currentTeam: TabooTeam.values.byName(json['currentTeam']! as String),
    clueGiverId: json['clueGiverId']! as PlayerId,
    youAreClueGiver: json['youAreClueGiver']! as bool,
    card: json['card'] == null
        ? null
        : TabooCard(
            word: (json['card']! as Map)['word']! as String,
            tabooWords: ((json['card']! as Map)['tabooWords']! as List)
                .cast<String>(),
          ),
    scoreA: json['scoreA']! as int,
    scoreB: json['scoreB']! as int,
    correctThisTurn: json['correctThisTurn']! as int,
    skippedThisTurn: json['skippedThisTurn']! as int,
    teamA: (json['teamA']! as List).cast<PlayerId>(),
    teamB: (json['teamB']! as List).cast<PlayerId>(),
    winner: json['winner'] == null
        ? null
        : TabooTeam.values.byName(json['winner']! as String),
    calls: (json['calls'] as List?)
        ?.map((e) => TabooCall.fromJson(e as Map<String, Object?>))
        .toList(),
  );
}
