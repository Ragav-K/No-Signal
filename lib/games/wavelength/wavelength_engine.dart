// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/round_prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'wavelength_state.dart';

class WavelengthEngine
    implements GameEngine<WavelengthState, WavelengthMove, WavelengthView> {
  const WavelengthEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => null;

  /// How far from either end the target can land.
  ///
  /// A target at 2 or 98 is unfair rather than hard: the clue-giver can only
  /// say "the most extreme possible thing", and every group guesses the end
  /// anyway. Keeping it off the rails makes the clue actually informative.
  static const kEdgeMargin = 8;

  @override
  WavelengthState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Wavelength needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final spectrum = kSpectrums[rng.nextInt(kSpectrums.length)];
    final order = setup.players.map((p) => p.id).toList();

    // Half the time the poles are swapped, so a spectrum that comes up twice
    // in an evening doesn't feel identical.
    final flipped = rng.nextBool();

    return WavelengthState(
      playerOrder: order,
      leftPole: flipped ? spectrum.right : spectrum.left,
      rightPole: flipped ? spectrum.left : spectrum.right,
      target: kEdgeMargin + rng.nextInt(100 - 2 * kEdgeMargin + 1),
      clueGiverId: order[rng.nextInt(order.length)],
      phase: WavelengthPhase.clue,
    );
  }

  @override
  MoveOutcome<WavelengthState> applyMove(
    WavelengthState state,
    WavelengthMove move,
  ) {
    switch (move) {
      case ClueGiven():
        if (state.phase != WavelengthPhase.clue) {
          return const MoveRejected('The clue has already been given');
        }
        return MoveAccepted(state.copyWith(phase: WavelengthPhase.guessing));

      case SubmitGuess(:final position):
        if (state.phase != WavelengthPhase.guessing) {
          return const MoveRejected('The group is not guessing right now');
        }
        if (position < 0 || position > 100) {
          return const MoveRejected('That is off the dial');
        }
        return MoveAccepted(
          state.copyWith(guess: position, phase: WavelengthPhase.result),
        );
    }
  }

  @override
  WavelengthView viewFor(WavelengthState state, PlayerId viewer) {
    final isResult = state.phase == WavelengthPhase.result;

    return WavelengthView(
      phase: state.phase,
      leftPole: state.leftPole,
      rightPole: state.rightPole,

      // The clue-giver sees the target; nobody else does, at any point before
      // the reveal. The guessing screen is safe to leave face-up on the table.
      target: state.targetFor(viewer),

      clueGiverId: state.clueGiverId,
      youAreClueGiver: state.isClueGiver(viewer),
      guess: state.guess,
      totalPlayers: state.playerOrder.length,

      revealedTarget: isResult ? state.target : null,
      distance: isResult ? state.distance : null,
      band: isResult ? state.band : null,
    );
  }

  @override
  bool isComplete(WavelengthState state) =>
      state.phase == WavelengthPhase.result;

  @override
  Map<PlayerId, int> roundScores(WavelengthState state) {
    if (!isComplete(state)) return const {};

    final points = state.band;
    if (points == 0) return const {};

    // Everyone, clue-giver included. It's one team.
    return {for (final id in state.playerOrder) id: points};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(WavelengthState state, WavelengthMove move) =>
      switch (move) {
        ClueGiven() => AuthoredBy(state.clueGiverId),
        // The guess is the rest of the table arguing over one dial until
        // somebody commits. It genuinely has no single owner.
        SubmitGuess() => const AnyPlayer(),
      };

  @override
  Map<String, Object?> moveToJson(WavelengthMove move) => switch (move) {
    ClueGiven() => {'type': 'clueGiven'},
    SubmitGuess(:final position) => {'type': 'guess', 'position': position},
  };

  @override
  WavelengthMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'clueGiven' => const ClueGiven(),
        'guess' => SubmitGuess(json['position']! as int),
        final unknown => throw ArgumentError(
          'Unknown Wavelength move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(WavelengthView view) => {
    'phase': view.phase.name,
    'leftPole': view.leftPole,
    'rightPole': view.rightPole,
    'target': view.target,
    'clueGiverId': view.clueGiverId,
    'youAreClueGiver': view.youAreClueGiver,
    'guess': view.guess,
    'totalPlayers': view.totalPlayers,
    'revealedTarget': view.revealedTarget,
    'distance': view.distance,
    'band': view.band,
  };

  @override
  WavelengthView viewFromJson(Map<String, Object?> json) => WavelengthView(
    phase: WavelengthPhase.values.byName(json['phase']! as String),
    leftPole: json['leftPole']! as String,
    rightPole: json['rightPole']! as String,
    target: json['target'] as int?,
    clueGiverId: json['clueGiverId']! as PlayerId,
    youAreClueGiver: json['youAreClueGiver']! as bool,
    guess: json['guess'] as int?,
    totalPlayers: json['totalPlayers']! as int,
    revealedTarget: json['revealedTarget'] as int?,
    distance: json['distance'] as int?,
    band: json['band'] as int?,
  );
}
