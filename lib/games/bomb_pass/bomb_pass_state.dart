// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum BombPassPhase {
  /// Fuse burning. Name something in the category and pass it on.
  ticking,

  /// It went off — the group says who was holding it.
  blaming,

  result,
}

/// The complete truth about a round.
///
/// The interesting one for architecture rule #3. [fuseMillis] is the single
/// most spoiler-ish value in the whole app: knowing it turns a tense game into
/// arithmetic. See [BombPassView] for how it's handled.
class BombPassState {
  final List<PlayerId> playerOrder;

  final String category;

  /// How long the fuse burns. Fixed at deal time from the seed, so a round is
  /// reproducible — and hidden from every player.
  final int fuseMillis;

  /// The seat that owns the countdown.
  ///
  /// In pass-and-play this is simply the device: one phone runs the clock. It's
  /// modelled as a *player* rather than as "the app" because in Step 9 that is
  /// exactly what it becomes — the host runs the fuse and clients are told
  /// nothing but "it exploded". Building it this way now means the networked
  /// version needs no new concept.
  final PlayerId timekeeperId;

  final BombPassPhase phase;

  /// Who was holding it when it went off.
  final PlayerId? loserId;

  const BombPassState({
    required this.playerOrder,
    required this.category,
    required this.fuseMillis,
    required this.timekeeperId,
    required this.phase,
    this.loserId,
  });

  /// Fuse bounds. Short enough that the round stays frantic, long enough that
  /// the bomb goes round the circle at least twice.
  static const kMinFuseMillis = 20000;
  static const kMaxFuseMillis = 60000;

  BombPassState copyWith({BombPassPhase? phase, PlayerId? loserId}) =>
      BombPassState(
        playerOrder: playerOrder,
        category: category,
        fuseMillis: fuseMillis,
        timekeeperId: timekeeperId,
        phase: phase ?? this.phase,
        loserId: loserId ?? this.loserId,
      );

  List<PlayerId> get survivors =>
      playerOrder.where((id) => id != loserId).toList();
}

sealed class BombPassMove {
  const BombPassMove();
}

/// The fuse burned out. Only the timekeeper can say so.
final class Detonate extends BombPassMove {
  final PlayerId byTimekeeper;
  const Detonate(this.byTimekeeper);
}

/// The group names whoever was caught holding it.
final class BlameHolder extends BombPassMove {
  final PlayerId holderId;
  const BlameHolder(this.holderId);
}

/// What one player may know.
class BombPassView {
  final BombPassPhase phase;
  final String category;

  /// **Null for everybody except the timekeeper.**
  ///
  /// This is the rule doing real work. The countdown has to run somewhere, so
  /// exactly one seat is trusted with the number and everyone else is handed
  /// null. A player who could read the fuse would just wait out the clock and
  /// hand the phone over at 0:02, which is not a game.
  final int? fuseMillis;

  final bool youAreTimekeeper;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final PlayerId? loserId;
  final int? revealedFuseMillis;

  const BombPassView({
    required this.phase,
    required this.category,
    required this.youAreTimekeeper,
    required this.totalPlayers,
    this.fuseMillis,
    this.loserId,
    this.revealedFuseMillis,
  });
}
