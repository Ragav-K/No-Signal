import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'tic_tac_toe_engine.dart';
import 'tic_tac_toe_state.dart';

/// Tic-Tac-Toe's controller.
///
/// Nothing secret to keep behind [GameController.viewFor] here — a
/// Tic-Tac-Toe board hides nothing from anybody, so this is a thin wrapper
/// exposing the handful of facts the screen needs as getters.
class TicTacToeController
    extends GameController<TicTacToeState, TicTacToeMove, TicTacToeView> {
  TicTacToeController({required super.setup})
    : super(engine: const TicTacToeEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;

  PlayerId? get winnerId => state.winnerId;

  bool get isDraw => state.isDraw;
}
