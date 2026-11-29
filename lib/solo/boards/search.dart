// PURE DART. The game-tree search shared by the solo board games.
import 'dart:math';

const kWinScore = 1000000.0;

/// Alpha-beta search that asks whose turn it is at every node, so games where
/// one side may move twice (multi-jumps, passes) need no special case.
///
/// [score] is always from the AI's point of view. Returns null if there is no
/// move. Equal moves are chosen between at random.
M? bestMove<S, M>({
  required S state,
  required int depth,
  required List<M> Function(S) moves,
  required S Function(S, M) apply,
  required bool Function(S) aiToMove,
  required double Function(S) score,
  Random? random,
}) {
  double search(S s, int d, double alpha, double beta) {
    final options = d == 0 ? <M>[] : moves(s);
    if (options.isEmpty) {
      // Prefer the quicker win and the slower loss.
      final value = score(s);
      return value.abs() >= kWinScore ? value * (1 + d) : value;
    }
    final maximising = aiToMove(s);
    var best = maximising ? double.negativeInfinity : double.infinity;
    for (final m in options) {
      final value = search(apply(s, m), d - 1, alpha, beta);
      if (maximising) {
        best = max(best, value);
        alpha = max(alpha, value);
      } else {
        best = min(best, value);
        beta = min(beta, value);
      }
      if (alpha >= beta) break;
    }
    return best;
  }

  final options = moves(state)..shuffle(random);
  M? choice;
  var best = double.negativeInfinity;
  for (final m in options) {
    // The window is opened a whisker below the best so far, so a move that
    // only ties is not mistaken for one that was cut off.
    final value = search(
      apply(state, m),
      depth - 1,
      best - 0.001,
      double.infinity,
    );
    if (choice == null || value > best) {
      best = value;
      choice = m;
    }
  }
  return choice;
}
