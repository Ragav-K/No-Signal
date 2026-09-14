// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'two_truths_and_a_lie_state.dart';

/// The rules of Two Truths and a Lie.
///
/// No widgets, no storage, no idea whether a move arrived from a tap or a
/// Bluetooth packet. Everything here is a pure function.
///
/// Turn structure: each player authors exactly once, in roster order. A turn
/// runs authoring -> voting -> reveal, then [AdvanceTurn] either starts the
/// next player's authoring turn or ends the game once the last player's turn
/// has been revealed. See the doc comment on [TwoTruthsAndALieState] for why
/// there's no second round.
class TwoTruthsAndALieEngine
    implements
        GameEngine<
          TwoTruthsAndALieState,
          TwoTruthsMove,
          TwoTruthsAndALieView
        > {
  const TwoTruthsAndALieEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => 10;

  /// Points for a voter who correctly spots the lie.
  static const kCorrectGuess = 1;

  /// Points for the author, per voter they fooled.
  static const kFooledGuesser = 1;

  @override
  TwoTruthsAndALieState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Two Truths and a Lie needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }
    if (maxPlayers != null && setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Two Truths and a Lie supports at most $maxPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();

    return TwoTruthsAndALieState(
      playerOrder: order,
      authorIndex: 0,
      phase: TwoTruthsPhase.authoring,
      current: null,
      votes: const {},
      totalScores: {for (final id in order) id: 0},
      playersWhoHaveAuthored: const {},
    );
  }

  @override
  MoveOutcome<TwoTruthsAndALieState> applyMove(
    TwoTruthsAndALieState state,
    TwoTruthsMove move,
  ) {
    switch (move) {
      case SubmitStatements(
        :final playerId,
        :final threeStatements,
        :final lieIndex,
      ):
        if (state.phase != TwoTruthsPhase.authoring) {
          return const MoveRejected('Not the authoring phase');
        }
        if (playerId != state.authorId) {
          return const MoveRejected('It is not your turn to author');
        }
        if (threeStatements.length != 3) {
          return const MoveRejected('Exactly three statements are required');
        }
        if (threeStatements.any((s) => s.trim().isEmpty)) {
          return const MoveRejected('Statements cannot be blank');
        }
        if (lieIndex < 0 || lieIndex > 2) {
          return const MoveRejected('lieIndex must be 0, 1 or 2');
        }

        return MoveAccepted(
          state.copyWith(
            phase: TwoTruthsPhase.voting,
            current: Statements(
              authorId: playerId,
              texts: threeStatements
                  .map((s) => s.trim())
                  .toList(growable: false),
              lieIndex: lieIndex,
            ),
          ),
        );

      case CastVote(:final playerId, :final guessedLieIndex):
        if (state.phase != TwoTruthsPhase.voting) {
          return const MoveRejected('Not the voting phase');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (playerId == state.authorId) {
          return const MoveRejected('You cannot vote on your own statements');
        }
        if (guessedLieIndex < 0 || guessedLieIndex > 2) {
          return const MoveRejected('guessedLieIndex must be 0, 1 or 2');
        }
        if (state.votes.containsKey(playerId)) {
          return const MoveRejected('You have already voted');
        }

        final votes = {...state.votes, playerId: guessedLieIndex};
        final everyoneVoted = votes.length == state.voters.length;

        if (!everyoneVoted) {
          return MoveAccepted(state.copyWith(votes: votes));
        }

        // Last vote is in: score this turn and move straight to reveal.
        final current = state.current!;
        final scored = {...state.totalScores};
        for (final entry in votes.entries) {
          if (entry.value == current.lieIndex) {
            scored[entry.key] = (scored[entry.key] ?? 0) + kCorrectGuess;
          } else {
            scored[current.authorId] =
                (scored[current.authorId] ?? 0) + kFooledGuesser;
          }
        }

        return MoveAccepted(
          state.copyWith(
            votes: votes,
            phase: TwoTruthsPhase.reveal,
            totalScores: scored,
            playersWhoHaveAuthored: {
              ...state.playersWhoHaveAuthored,
              current.authorId,
            },
          ),
        );

      case AdvanceTurn():
        if (state.phase != TwoTruthsPhase.reveal) {
          return const MoveRejected('Not in the reveal phase');
        }
        if (state.gameOver) {
          return const MoveRejected('The game is already over');
        }

        final nextIndex = (state.authorIndex + 1) % state.playerOrder.length;
        return MoveAccepted(
          state.copyWith(
            authorIndex: nextIndex,
            phase: TwoTruthsPhase.authoring,
            votes: const {},
            clearCurrent: true,
          ),
        );
    }
  }

  @override
  TwoTruthsAndALieView viewFor(
    TwoTruthsAndALieState state,
    PlayerId viewer,
  ) {
    final isReveal = state.phase == TwoTruthsPhase.reveal;
    final isAuthor = viewer == state.authorId;

    return TwoTruthsAndALieView(
      phase: state.phase,
      authorId: state.authorId,
      youAreAuthor: isAuthor,
      // Statements are public once authored, hidden before that (nobody has
      // written them yet). The lie index inside them is what stays secret.
      statements: state.current?.texts,
      youHaveVoted: state.votes.containsKey(viewer),
      votesCast: state.votes.length,
      totalVoters: state.voters.length,

      // The author always knows their own lie — they wrote it. Nobody else
      // gets this, at any phase, before reveal.
      yourLieIndex: isAuthor ? state.current?.lieIndex : null,

      // Everything else about the answer is attached only once the round is
      // over, and identically for every viewer — there is no privileged
      // observer.
      lieIndex: isReveal ? state.current?.lieIndex : null,
      votes: isReveal ? state.votes : null,
      correctCount: isReveal ? state.correctCountThisTurn : null,
      foolCount: isReveal ? state.foolCountThisTurn : null,
      gameOver: isReveal ? state.gameOver : null,
      totalScores: isReveal ? state.totalScores : null,
    );
  }

  @override
  bool isComplete(TwoTruthsAndALieState state) => state.gameOver;

  @override
  Map<PlayerId, int> roundScores(TwoTruthsAndALieState state) {
    if (!isComplete(state)) return const {};
    return state.totalScores;
  }

  // --- Serialisation. Unused until Step 8; kept honest by a round-trip test. ---

  @override
  MoveAuthority authorityOf(TwoTruthsAndALieState state, TwoTruthsMove move) =>
      switch (move) {
        // Names its own sender, and forging it would mean speaking as another
        // player's authored turn.
        SubmitStatements(:final playerId) => AuthoredBy(playerId),
        // Names its own sender, and forging it would mean stealing another
        // player's vote.
        CastVote(:final playerId) => AuthoredBy(playerId),
        // A table control rather than a personal move — nobody "owns" moving
        // on from the reveal screen.
        AdvanceTurn() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(TwoTruthsMove move) => switch (move) {
    SubmitStatements(:final playerId, :final threeStatements, :final lieIndex) =>
      {
        'type': 'submitStatements',
        'playerId': playerId,
        'threeStatements': threeStatements,
        'lieIndex': lieIndex,
      },
    CastVote(:final playerId, :final guessedLieIndex) => {
      'type': 'castVote',
      'playerId': playerId,
      'guessedLieIndex': guessedLieIndex,
    },
    AdvanceTurn() => {'type': 'advanceTurn'},
  };

  @override
  TwoTruthsMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'submitStatements' => SubmitStatements(
          playerId: json['playerId']! as PlayerId,
          threeStatements: (json['threeStatements']! as List).cast<String>(),
          lieIndex: json['lieIndex']! as int,
        ),
        'castVote' => CastVote(
          playerId: json['playerId']! as PlayerId,
          guessedLieIndex: json['guessedLieIndex']! as int,
        ),
        'advanceTurn' => const AdvanceTurn(),
        final unknown => throw ArgumentError(
          'Unknown Two Truths and a Lie move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(TwoTruthsAndALieView view) => {
    'phase': view.phase.name,
    'authorId': view.authorId,
    'youAreAuthor': view.youAreAuthor,
    'statements': view.statements,
    'youHaveVoted': view.youHaveVoted,
    'votesCast': view.votesCast,
    'totalVoters': view.totalVoters,
    'yourLieIndex': view.yourLieIndex,
    'lieIndex': view.lieIndex,
    'votes': view.votes,
    'correctCount': view.correctCount,
    'foolCount': view.foolCount,
    'gameOver': view.gameOver,
    'totalScores': view.totalScores,
  };

  @override
  TwoTruthsAndALieView viewFromJson(Map<String, Object?> json) =>
      TwoTruthsAndALieView(
        phase: TwoTruthsPhase.values.byName(json['phase']! as String),
        authorId: json['authorId']! as PlayerId,
        youAreAuthor: json['youAreAuthor']! as bool,
        statements: (json['statements'] as List?)?.cast<String>(),
        youHaveVoted: json['youHaveVoted']! as bool,
        votesCast: json['votesCast']! as int,
        totalVoters: json['totalVoters']! as int,
        yourLieIndex: json['yourLieIndex'] as int?,
        lieIndex: json['lieIndex'] as int?,
        votes: (json['votes'] as Map?)?.cast<PlayerId, int>(),
        correctCount: json['correctCount'] as int?,
        foolCount: json['foolCount'] as int?,
        gameOver: json['gameOver'] as bool?,
        totalScores: (json['totalScores'] as Map?)?.cast<PlayerId, int>(),
      );
}
