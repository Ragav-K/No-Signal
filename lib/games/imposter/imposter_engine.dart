// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../content/decoy_pairs.dart';
import '../../content/secret_words.dart' show Difficulty;
import 'imposter_state.dart';

/// The rules of Imposter.
///
/// No widgets, no storage, no idea whether a move arrived from a tap or a
/// Bluetooth packet. Everything here is a pure function, which is why the
/// whole game is covered by unit tests that run on a laptop with no phone
/// attached — and why Step 9 can reuse this file unchanged.
class ImposterEngine
    implements GameEngine<ImposterState, ImposterMove, ImposterView> {
  const ImposterEngine();

  @override
  int get minPlayers => 4;

  @override
  int? get maxPlayers => null;

  /// Points for catching the imposter, per innocent player.
  static const kInnocentWin = 1;

  /// Points for the imposter surviving the vote.
  ///
  /// Worth more than an innocent's win because it's one player against the
  /// table, and because a tie also counts as survival.
  static const kImposterWin = 3;

  @override
  ImposterState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Imposter needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }

    // Every random choice in the round comes from this one seeded generator.
    // Same seed, same deal — see the note on GameSetup.seed.
    final rng = Random(setup.seed);

    final pairs = decoyPairsFor(
      categoryId: setup.categoryId,
      difficulty: _difficultyFrom(setup.difficulty),
    );
    final pair = pairs[rng.nextInt(pairs.length)];

    final order = setup.players.map((p) => p.id).toList();

    // Two independent draws: who's the imposter, and who speaks first. They
    // are deliberately unrelated — if the imposter were never allowed to lead,
    // going first would be proof of innocence.
    final imposterId = order[rng.nextInt(order.length)];
    final firstClueGiverIndex = rng.nextInt(order.length);

    // Which of the pair is "real" also flips, so a player who saw 'Cat' last
    // round can't infer that Cat is always the decoy.
    final flip = rng.nextBool();

    return ImposterState(
      playerOrder: order,
      imposterId: imposterId,
      realWord: flip ? pair.decoy : pair.real,
      decoyWord: flip ? pair.real : pair.decoy,
      firstClueGiverIndex: firstClueGiverIndex,
      phase: ImposterPhase.reveal,
      revealed: const {},
      votes: const {},
    );
  }

  static Difficulty? _difficultyFrom(String? raw) => switch (raw) {
    'easy' => Difficulty.easy,
    'medium' => Difficulty.medium,
    'hard' => Difficulty.hard,
    _ => null,
  };

  @override
  MoveOutcome<ImposterState> applyMove(ImposterState state, ImposterMove move) {
    // Dart note: switching on a sealed type with patterns. Each case both
    // matches the subclass and destructures its fields in one go — closer to
    // Rust's `match` than to a TS switch on a discriminant field.
    switch (move) {
      case MarkRevealed(:final playerId):
        if (state.phase != ImposterPhase.reveal) {
          return const MoveRejected('Not in the reveal phase');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (state.revealed.contains(playerId)) {
          return const MoveRejected('Player has already seen their word');
        }

        final revealed = {...state.revealed, playerId};
        return MoveAccepted(
          state.copyWith(
            revealed: revealed,
            // Advance automatically once the last person has looked. Requiring a
            // separate "everyone done" tap would just be a button someone has to
            // remember to press.
            phase: revealed.length == state.playerOrder.length
                ? ImposterPhase.describe
                : ImposterPhase.reveal,
          ),
        );

      case StartDiscussion():
        if (state.phase != ImposterPhase.describe) {
          return const MoveRejected('Clues are not being given right now');
        }
        return MoveAccepted(state.copyWith(phase: ImposterPhase.discuss));

      case StartVoting():
        if (state.phase != ImposterPhase.discuss) {
          return const MoveRejected('Discussion is not in progress');
        }
        return MoveAccepted(state.copyWith(phase: ImposterPhase.vote));

      case CastVote(:final voterId, :final accusedId):
        if (state.phase != ImposterPhase.vote) {
          return const MoveRejected('Not in the voting phase');
        }
        if (!state.playerOrder.contains(voterId)) {
          return const MoveRejected('Unknown voter');
        }
        if (!state.playerOrder.contains(accusedId)) {
          return const MoveRejected('Unknown accused player');
        }
        if (voterId == accusedId) {
          return const MoveRejected('You cannot vote for yourself');
        }
        if (state.votes.containsKey(voterId)) {
          return const MoveRejected('You have already voted');
        }

        final votes = {...state.votes, voterId: accusedId};
        return MoveAccepted(
          state.copyWith(
            votes: votes,
            phase: votes.length == state.playerOrder.length
                ? ImposterPhase.result
                : ImposterPhase.vote,
          ),
        );
    }
  }

  @override
  ImposterView viewFor(ImposterState state, PlayerId viewer) {
    final isResult = state.phase == ImposterPhase.result;

    return ImposterView(
      phase: state.phase,
      yourWord: state.wordFor(viewer),
      clueOrder: state.clueOrder,
      youAreFirstClueGiver: state.clueOrder.first == viewer,
      youHaveRevealed: state.revealed.contains(viewer),
      youHaveVoted: state.votes.containsKey(viewer),
      revealedCount: state.revealed.length,
      votesCast: state.votes.length,
      totalPlayers: state.playerOrder.length,

      // The answer is attached only once the round is over. Before that these
      // are null for *everyone*, including whoever happens to be holding the
      // phone — there is no privileged viewer.
      imposterId: isResult ? state.imposterId : null,
      votedOut: isResult ? state.votedOut : null,
      realWord: isResult ? state.realWord : null,
      decoyWord: isResult ? state.decoyWord : null,
      imposterCaught: isResult ? state.imposterCaught : null,
      voteTally: isResult ? state.voteTally : null,
    );
  }

  @override
  bool isComplete(ImposterState state) => state.phase == ImposterPhase.result;

  @override
  Map<PlayerId, int> roundScores(ImposterState state) {
    if (!isComplete(state)) return const {};

    final scores = <PlayerId, int>{};

    if (state.imposterCaught) {
      for (final id in state.playerOrder) {
        if (id != state.imposterId) scores[id] = kInnocentWin;
      }
    } else {
      // Covers both "wrong person voted out" and "the table tied".
      scores[state.imposterId] = kImposterWin;
    }

    return scores;
  }

  // --- Serialisation. Unused until Step 8; kept honest by a round-trip test. ---

  @override
  MoveAuthority authorityOf(ImposterState state, ImposterMove move) =>
      switch (move) {
        // Both of these name their own sender, and both are worth forging:
        // marking somebody else revealed rushes the round, and casting
        // somebody else's vote steals it outright.
        MarkRevealed(:final playerId) => AuthoredBy(playerId),
        CastVote(:final voterId) => AuthoredBy(voterId),
        // Phase controls. A client that could send these would be able to cut
        // the discussion short the moment the clues started going badly.
        StartDiscussion() => const HostOnly(),
        StartVoting() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(ImposterMove move) => switch (move) {
    MarkRevealed(:final playerId) => {
      'type': 'markRevealed',
      'playerId': playerId,
    },
    StartDiscussion() => {'type': 'startDiscussion'},
    StartVoting() => {'type': 'startVoting'},
    CastVote(:final voterId, :final accusedId) => {
      'type': 'castVote',
      'voterId': voterId,
      'accusedId': accusedId,
    },
  };

  @override
  ImposterMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'markRevealed' => MarkRevealed(json['playerId']! as PlayerId),
        'startDiscussion' => const StartDiscussion(),
        'startVoting' => const StartVoting(),
        'castVote' => CastVote(
          voterId: json['voterId']! as PlayerId,
          accusedId: json['accusedId']! as PlayerId,
        ),
        final unknown => throw ArgumentError(
          'Unknown Imposter move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(ImposterView view) => {
    'phase': view.phase.name,
    'yourWord': view.yourWord,
    'clueOrder': view.clueOrder,
    'youAreFirstClueGiver': view.youAreFirstClueGiver,
    'youHaveRevealed': view.youHaveRevealed,
    'youHaveVoted': view.youHaveVoted,
    'revealedCount': view.revealedCount,
    'votesCast': view.votesCast,
    'totalPlayers': view.totalPlayers,
    'imposterId': view.imposterId,
    'votedOut': view.votedOut,
    'realWord': view.realWord,
    'decoyWord': view.decoyWord,
    'imposterCaught': view.imposterCaught,
    'voteTally': view.voteTally,
  };

  @override
  ImposterView viewFromJson(Map<String, Object?> json) => ImposterView(
    phase: ImposterPhase.values.byName(json['phase']! as String),
    yourWord: json['yourWord']! as String,
    clueOrder: (json['clueOrder']! as List).cast<PlayerId>(),
    youAreFirstClueGiver: json['youAreFirstClueGiver']! as bool,
    youHaveRevealed: json['youHaveRevealed']! as bool,
    youHaveVoted: json['youHaveVoted']! as bool,
    revealedCount: json['revealedCount']! as int,
    votesCast: json['votesCast']! as int,
    totalPlayers: json['totalPlayers']! as int,
    imposterId: json['imposterId'] as PlayerId?,
    votedOut: json['votedOut'] as PlayerId?,
    realWord: json['realWord'] as String?,
    decoyWord: json['decoyWord'] as String?,
    imposterCaught: json['imposterCaught'] as bool?,
    voteTally: (json['voteTally'] as Map?)?.cast<PlayerId, int>(),
  );
}
