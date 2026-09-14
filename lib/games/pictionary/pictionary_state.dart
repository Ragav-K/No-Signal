// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum PictionaryPhase {
  /// The drawer alone sees the word.
  reveal,

  /// Drawing, with everyone else watching the same screen and shouting.
  drawing,

  result,
}

/// The complete truth about a round.
///
/// **The strokes are not in here.** They live in the widget as ephemeral
/// drawing input, exactly like the accelerometer in Charades: the rules of the
/// game do not depend on what the picture looks like, only on whether somebody
/// guessed it. Keeping pixels out of the engine keeps rule #1 clean and keeps
/// state small.
///
/// The one place that will need revisiting is networked Pictionary — strokes
/// would have to go over the wire as their own message type, alongside moves
/// rather than inside them. Flagged rather than pre-built, because guessing
/// that wire format now would almost certainly be wrong.
class PictionaryState {
  final List<PlayerId> playerOrder;

  /// Who is holding the pen.
  final PlayerId drawerId;

  final String word;

  final PictionaryPhase phase;

  /// Who got it, or null if nobody did.
  final PlayerId? winnerId;

  const PictionaryState({
    required this.playerOrder,
    required this.drawerId,
    required this.word,
    required this.phase,
    this.winnerId,
  });

  PictionaryState copyWith({PictionaryPhase? phase, PlayerId? winnerId}) =>
      PictionaryState(
        playerOrder: playerOrder,
        drawerId: drawerId,
        word: word,
        phase: phase ?? this.phase,
        winnerId: winnerId ?? this.winnerId,
      );

  bool isDrawer(PlayerId id) => id == drawerId;

  /// Null for everyone except the drawer.
  String? wordFor(PlayerId id) => isDrawer(id) ? word : null;

  List<PlayerId> get guessers =>
      playerOrder.where((id) => id != drawerId).toList();
}

sealed class PictionaryMove {
  const PictionaryMove();
}

/// The drawer has seen the word and is ready to draw.
final class StartDrawing extends PictionaryMove {
  const StartDrawing();
}

/// Somebody shouted the right answer. The drawer says who.
final class DeclareGuesser extends PictionaryMove {
  final PlayerId guesserId;
  const DeclareGuesser(this.guesserId);
}

/// Time ran out, or the picture defeated everybody.
final class GiveUp extends PictionaryMove {
  const GiveUp();
}

class PictionaryView {
  final PictionaryPhase phase;

  /// Only the drawer.
  final String? word;

  final PlayerId drawerId;
  final bool youAreDrawing;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final String? revealedWord;
  final PlayerId? winnerId;
  final bool? nobodyGuessed;

  const PictionaryView({
    required this.phase,
    required this.drawerId,
    required this.youAreDrawing,
    required this.totalPlayers,
    this.word,
    this.revealedWord,
    this.winnerId,
    this.nobodyGuessed,
  });
}
