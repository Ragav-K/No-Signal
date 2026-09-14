// PURE DART. No Flutter imports.
import 'game_setup.dart';
import 'player.dart';

/// The result of asking an engine to apply a move.
///
/// Dart note: `sealed` is a Dart 3 feature with no direct TS equivalent. It
/// means every subclass must live in *this file*, so the compiler knows the
/// complete list. That makes `switch` exhaustive — if you add a third outcome
/// later, every `switch` over `MoveOutcome` stops compiling until you handle
/// it. It's a discriminated union that the compiler polices for you.
sealed class MoveOutcome<S> {
  const MoveOutcome();
}

/// The move was legal. [state] is the new state; the old one is untouched.
final class MoveAccepted<S> extends MoveOutcome<S> {
  final S state;
  const MoveAccepted(this.state);
}

/// The move was illegal and changed nothing. [reason] is for developers and
/// logs, not for players — the UI should generally prevent illegal moves from
/// being offered at all.
final class MoveRejected<S> extends MoveOutcome<S> {
  final String reason;
  const MoveRejected(this.reason);
}

/// Who is entitled to send a given move.
///
/// A move arriving over the radio carries no proof of who sent it beyond the
/// connection it came in on. The host knows *which seat* a packet came from;
/// only the engine knows whether the move inside it is one that seat is
/// allowed to make. This type is how the engine says so.
///
/// Without it, a client can submit a move signed as somebody else — casting
/// another player's vote, or in a card game, playing a card out of another
/// player's hand.
sealed class MoveAuthority {
  const MoveAuthority();
}

/// Only [playerId] may send this move. The host compares this against the seat
/// the packet arrived on and refuses a mismatch.
final class AuthoredBy extends MoveAuthority {
  final PlayerId playerId;
  const AuthoredBy(this.playerId);
}

/// A table control rather than a personal move — starting the discussion,
/// ending the round. Only the device running the round may send it.
///
/// On a passed phone this is everybody, because there is only one device. Over
/// the radio it is the host, and a client that tries to skip a phase is
/// refused.
final class HostOnly extends MoveAuthority {
  const HostOnly();
}

/// Anyone at the table may send it, and the engine cannot tell from the move
/// alone who should have.
///
/// This is the honest answer for a shared decision — a team guess — and the
/// correct answer for a game that has never been networked. Before hosting a
/// game across devices, re-read its [GameEngine.authorityOf] and make sure
/// every move that belongs to one person says so.
final class AnyPlayer extends MoveAuthority {
  const AnyPlayer();
}

/// A game's rules. Pure functions over immutable state.
///
/// This is architecture rule #1 made concrete. An engine may not import
/// Flutter, may not touch storage or the network, and may not know whether a
/// move arrived from a tap on this phone or a Bluetooth packet from across the
/// room. Given the same state and move it must always produce the same result.
///
/// Dart note: `abstract interface class` (Dart 3) declares a type that can only
/// be `implement`ed, never `extend`ed. It prevents a game from inheriting
/// half-finished behaviour from a base class — each engine states its rules in
/// full. Think of it as a TypeScript `interface`.
///
/// The three type parameters:
///   S — the full state. The complete truth. Only the engine and the host hold this.
///   M — a move. Must be serialisable; in Step 8 these cross the radio.
///   V — one player's *view*. What a single person is allowed to know.
abstract interface class GameEngine<
  S extends Object,
  M extends Object,
  V extends Object
> {
  /// Deal a fresh round.
  S createInitialState(GameSetup setup);

  /// The heart of the whole architecture: `applyMove(state, move) -> newState`.
  ///
  /// Must be pure. Must not mutate [state].
  ///
  /// Returns a [MoveOutcome] rather than a bare new state so that rejection is
  /// part of the same call. See the note in the Step 1 summary — this is a
  /// small deliberate change from the original spec, so that the host has
  /// exactly one code path for "validate and apply" and cannot drift from what
  /// clients do.
  MoveOutcome<S> applyMove(S state, M move);

  /// Who may send [move], given the current [state].
  ///
  /// [applyMove] answers "is this legal *now*". This answers "is this legal
  /// *from you*" — a separate question, and one only the engine can answer,
  /// because only the engine knows that `CastVote.voterId` names the sender
  /// while `BlameHolder.holderId` names somebody else.
  ///
  /// Pure, like everything else here: it may read [state] but must not change
  /// it, and it must not care how the move arrived.
  MoveAuthority authorityOf(S state, M move);

  /// Architecture rule #3: the filtered per-player view.
  ///
  /// Given the full state, return only what [viewer] is entitled to see. The
  /// imposter's word, the spy's ignorance, another player's hand — the
  /// filtering happens *here*, once, in pure logic. The UI never gets handed
  /// the raw state and asked to be discreet about it.
  ///
  /// Rule #4's corollary: the host renders `viewFor(state, hostId)` like
  /// everyone else. There is no "host sees all" path.
  V viewFor(S state, PlayerId viewer);

  /// True when the round is finished and scores are final.
  bool isComplete(S state);

  /// Points earned *this round*, by player. The session adds these to the
  /// running total; the engine itself keeps no memory across rounds.
  Map<PlayerId, int> roundScores(S state);

  /// Minimum players this game needs. Enforced by the home screen.
  int get minPlayers;

  /// Null means no practical upper limit.
  int? get maxPlayers;

  // --- Serialisation. Unused until Step 8, required from the start. ---
  //
  // Declaring these now means every engine is born network-ready. If they were
  // bolted on at Step 8 instead, each existing game would need retrofitting,
  // which is exactly the "adding game #5 breaks game #1" failure that rule #5
  // exists to prevent.

  Map<String, Object?> moveToJson(M move);
  M moveFromJson(Map<String, Object?> json);
  Map<String, Object?> viewToJson(V view);
  V viewFromJson(Map<String, Object?> json);
}
