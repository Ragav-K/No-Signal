import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../games/checkers/checkers_engine.dart';
import '../../games/checkers/checkers_state.dart';
import '../../games/dots_and_boxes/dots_and_boxes_engine.dart';
import '../../games/dots_and_boxes/dots_and_boxes_state.dart';
import '../../theme.dart';
import '../solo_widgets.dart';
import 'chess_logic.dart';
import 'engine_ais.dart';
import 'reversi_logic.dart';

const _setup = GameSetup(
  players: [
    Player(id: kYou, name: 'You'),
    Player(id: kAi, name: 'AI'),
  ],
  seed: 0,
);

/// Gives the AI a beat before it moves, so you can follow what happened, and
/// drops the move if the board has been restarted or closed meanwhile.
mixin _AiTurns<T extends StatefulWidget> on State<T> {
  Timer? _pending;

  void scheduleAi(VoidCallback play) {
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(play);
    });
  }

  void cancelAi() => _pending?.cancel();

  @override
  void dispose() {
    _pending?.cancel();
    super.dispose();
  }
}

class _BoardFrame extends StatelessWidget {
  final String message;
  final String score;
  final String help;
  final VoidCallback onRestart;
  final Widget board;

  const _BoardFrame({
    required this.message,
    required this.score,
    required this.help,
    required this.onRestart,
    required this.board,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(message: message, score: score, onRestart: onRestart),
      Expanded(
        child: Center(child: AspectRatio(aspectRatio: 1, child: board)),
      ),
      Text(
        help,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}

/// An 8x8 grid of tappable squares.
class _Grid8 extends StatelessWidget {
  final Color Function(int cell) colour;
  final Widget? Function(int cell) child;
  final void Function(int cell) onTap;

  const _Grid8({
    required this.colour,
    required this.child,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GridView.builder(
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.zero,
    itemCount: 64,
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 8,
    ),
    itemBuilder: (_, i) => GestureDetector(
      key: ValueKey('cell-$i'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(i),
      child: ColoredBox(
        color: colour(i),
        child: Center(child: child(i)),
      ),
    ),
  );
}

const _lightSquare = Color(0xFFD9C39A);
const _darkSquare = Color(0xFF7A5536);

// --- Checkers ------------------------------------------------------------

class CheckersSoloGame extends StatefulWidget {
  final Color accent;
  const CheckersSoloGame({super.key, required this.accent});

  @override
  State<CheckersSoloGame> createState() => _CheckersSoloGameState();
}

class _CheckersSoloGameState extends State<CheckersSoloGame>
    with _AiTurns<CheckersSoloGame> {
  static const _engine = CheckersEngine();
  late CheckersState _state;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _state = _engine.createInitialState(_setup);
  }

  void _restart() => setState(() {
    cancelAi();
    _state = _engine.createInitialState(_setup);
    _selected = null;
  });

  void _aiStep() {
    final move = chooseCheckersMove(_state);
    if (move == null) return;
    _state = applyCheckers(_state, move);
    if (!_state.isFinished && _state.currentPlayer == kAi) scheduleAi(_aiStep);
  }

  void _tap(int cell) {
    if (_state.isFinished || _state.currentPlayer != kYou) return;
    final legal = _engine.viewFor(_state, kYou).legalMoves;
    setState(() {
      final from = _state.chainCell ?? _selected;
      if (from != null && (legal[from]?.contains(cell) ?? false)) {
        _state = applyCheckers(
          _state,
          MovePiece(playerId: kYou, fromCell: from, toCell: cell),
        );
        _selected = _state.chainCell;
        if (_state.currentPlayer == kAi && !_state.isFinished) {
          scheduleAi(_aiStep);
        }
      } else {
        _selected = legal.containsKey(cell) ? cell : null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final legal = _engine.viewFor(_state, kYou).legalMoves;
    final selected = _state.chainCell ?? _selected;
    final targets = _state.currentPlayer == kYou
        ? legal[selected] ?? const <int>[]
        : const <int>[];
    final mine = _state.sideOf(kYou);

    return _BoardFrame(
      message: _state.winnerId != null
          ? (_state.winnerId == kYou ? 'You win!' : 'AI wins')
          : _state.currentPlayer == kAi
          ? 'AI is thinking…'
          : _state.chainCell != null
          ? 'Keep jumping!'
          : 'Your turn',
      score:
          '${_state.pieceCountOf(mine)} - '
          '${_state.pieceCountOf(_state.sideOf(kAi))}',
      help: 'Captures are compulsory. Reach the far side to crown a king.',
      onRestart: _restart,
      // The board is turned round so your men start at the bottom.
      board: _Grid8(
        onTap: (i) => _tap(63 - i),
        colour: (i) {
          final cell = 63 - i;
          if (cell == selected) return widget.accent;
          return isDarkSquare(cell ~/ 8, cell % 8) ? _darkSquare : _lightSquare;
        },
        child: (i) {
          final cell = 63 - i;
          final piece = _state.pieceAt(cell);
          if (piece == null) {
            return targets.contains(cell)
                ? Icon(Icons.circle, size: 14, color: widget.accent)
                : null;
          }
          return FractionallySizedBox(
            widthFactor: .76,
            heightFactor: .76,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: piece.side == mine ? AppTheme.ctaFill : AppTheme.night,
                border: Border.all(color: AppTheme.ink, width: 2),
              ),
              child: piece.isKing
                  ? const Icon(Icons.star_rounded, color: AppTheme.ink)
                  : null,
            ),
          );
        },
      ),
    );
  }
}

// --- Chess ---------------------------------------------------------------

class ChessSoloGame extends StatefulWidget {
  final Color accent;
  const ChessSoloGame({super.key, required this.accent});

  @override
  State<ChessSoloGame> createState() => _ChessSoloGameState();
}

class _ChessSoloGameState extends State<ChessSoloGame>
    with _AiTurns<ChessSoloGame> {
  // The filled glyphs for both sides, told apart by colour.
  static const _glyphs = ['', '♟', '♞', '♝', '♜', '♛', '♚'];

  ChessPosition _position = ChessPosition.start();
  late List<ChessMove> _legal = _position.legalMoves();
  int? _selected;
  int? _lastTo;

  /// How often each position has appeared.
  final Map<String, int> _seen = {ChessPosition.start().repetitionKey: 1};

  void _play(ChessMove move) {
    _position = _position.apply(move);
    _legal = _position.legalMoves();
    _lastTo = move.to;
    _selected = null;
    _seen.update(_position.repetitionKey, (n) => n + 1, ifAbsent: () => 1);
  }

  bool get _repeated => (_seen[_position.repetitionKey] ?? 0) >= 3;

  bool get _over => _legal.isEmpty || _position.isDraw || _repeated;

  void _restart() => setState(() {
    cancelAi();
    _position = ChessPosition.start();
    _legal = _position.legalMoves();
    _selected = _lastTo = null;
    _seen
      ..clear()
      ..[_position.repetitionKey] = 1;
  });

  void _tap(int square) {
    if (_over || _position.turn != 1) return;
    final choices = [
      for (final m in _legal)
        if (m.from == _selected && m.to == square) m,
    ];
    if (choices.isEmpty) {
      setState(() => _selected = _position.board[square] > 0 ? square : null);
    } else if (choices.length == 1) {
      _move(choices.first);
    } else {
      _promote(choices);
    }
  }

  Future<void> _promote(List<ChessMove> choices) async {
    final before = _position;
    final move = await showDialog<ChessMove>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Promote to'),
        children: [
          for (final m in choices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, m),
              child: Text(
                '${_glyphs[m.promotion]}  '
                '${const ['', '', 'Knight', 'Bishop', 'Rook', 'Queen'][m.promotion]}',
                style: const TextStyle(fontSize: 24),
              ),
            ),
        ],
      ),
    );
    if (move != null && mounted && identical(before, _position)) _move(move);
  }

  void _move(ChessMove move) {
    setState(() {
      _play(move);
      if (!_over) {
        scheduleAi(() {
          final reply = chooseChessMove(_position);
          if (reply != null) _play(reply);
        });
      }
    });
  }

  String get _message {
    if (_legal.isEmpty && _position.inCheck(_position.turn)) {
      return _position.turn == 1 ? 'Checkmate. AI wins' : 'Checkmate! You win';
    }
    if (_repeated) return 'Draw by repetition';
    if (_position.isDraw) return 'Draw';
    if (_position.turn != 1) return 'AI is thinking…';
    return _position.inCheck(1) ? 'You are in check' : 'Your turn';
  }

  @override
  Widget build(BuildContext context) {
    final targets = {
      for (final m in _legal)
        if (m.from == _selected) m.to,
    };
    return _BoardFrame(
      message: _message,
      score: 'WHITE',
      help: 'Tap a piece, then a marked square.',
      onRestart: _restart,
      board: _Grid8(
        onTap: _tap,
        colour: (i) {
          if (i == _selected) return widget.accent;
          if (targets.contains(i) || i == _lastTo) {
            return widget.accent.withValues(alpha: .65);
          }
          return (i ~/ 8 + i % 8).isOdd ? _darkSquare : _lightSquare;
        },
        child: (i) {
          final piece = _position.board[i];
          if (piece == 0) {
            return targets.contains(i)
                ? const Icon(Icons.circle, size: 12, color: AppTheme.night)
                : null;
          }
          return FittedBox(
            child: Text(
              _glyphs[piece.abs()],
              style: TextStyle(
                fontSize: 36,
                // Stops phones drawing the pawn as an emoji.
                fontFamilyFallback: const ['Noto Sans Symbols2'],
                color: piece > 0 ? Colors.white : Colors.black,
                shadows: [
                  Shadow(
                    color: piece > 0 ? Colors.black : Colors.white54,
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// --- Reversi -------------------------------------------------------------

class ReversiSoloGame extends StatefulWidget {
  final Color accent;
  const ReversiSoloGame({super.key, required this.accent});

  @override
  State<ReversiSoloGame> createState() => _ReversiSoloGameState();
}

class _ReversiSoloGameState extends State<ReversiSoloGame>
    with _AiTurns<ReversiSoloGame> {
  Reversi _game = Reversi.start();

  void _restart() => setState(() {
    cancelAi();
    _game = Reversi.start();
  });

  void _aiStep() {
    final move = chooseReversiMove(_game);
    if (move == null) return;
    _game = _game.apply(move);
    if (!_game.isOver && _game.turn == -1) scheduleAi(_aiStep);
  }

  void _tap(int square) {
    if (_game.turn != 1 || _game.flips(square).isEmpty) return;
    setState(() {
      _game = _game.apply(square);
      if (!_game.isOver && _game.turn == -1) scheduleAi(_aiStep);
    });
  }

  @override
  Widget build(BuildContext context) {
    final mine = _game.count(1), theirs = _game.count(-1);
    final moves = _game.turn == 1 ? _game.movesFor(1).toSet() : <int>{};
    return _BoardFrame(
      message: _game.isOver
          ? (mine == theirs
                ? 'Draw'
                : mine > theirs
                ? 'You win!'
                : 'AI wins')
          : _game.turn == 1
          ? 'Your turn'
          : 'AI is thinking…',
      score: '$mine - $theirs',
      help: 'Trap the AI discs between yours to flip them.',
      onRestart: _restart,
      board: _Grid8(
        onTap: _tap,
        colour: (i) => (i ~/ 8 + i % 8).isOdd
            ? const Color(0xFF1F6B45)
            : const Color(0xFF247A4F),
        child: (i) {
          final owner = _game.board[i];
          if (owner == 0) {
            return moves.contains(i)
                ? Icon(Icons.circle, size: 10, color: widget.accent)
                : null;
          }
          return FractionallySizedBox(
            widthFactor: .76,
            heightFactor: .76,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: owner == 1 ? Colors.black : Colors.white,
              ),
            ),
          );
        },
      ),
    );
  }
}

// --- Dots and Boxes ------------------------------------------------------

class DotsSoloGame extends StatefulWidget {
  final Color accent;
  const DotsSoloGame({super.key, required this.accent});

  @override
  State<DotsSoloGame> createState() => _DotsSoloGameState();
}

class _DotsSoloGameState extends State<DotsSoloGame>
    with _AiTurns<DotsSoloGame> {
  static const _engine = DotsAndBoxesEngine();
  late DotsAndBoxesState _state = _engine.createInitialState(_setup);

  void _restart() => setState(() {
    cancelAi();
    _state = _engine.createInitialState(_setup);
  });

  void _aiStep() {
    final move = chooseDotsMove(_state);
    if (move == null) return;
    _state = applyDots(_state, move);
    if (!_state.isFinished && _state.currentPlayer == kAi) scheduleAi(_aiStep);
  }

  /// Draws the undrawn line nearest to a tap.
  void _tap(Offset at, double unit) {
    if (_state.isFinished || _state.currentPlayer != kYou) return;
    DotsAndBoxesMove? nearest;
    var best = unit * .45;
    for (final move in dotsMoves(_state)) {
      final centre = switch (move) {
        DrawHEdge(:final edge) => Offset(edge.col + 1, edge.row + .5),
        DrawVEdge(:final edge) => Offset(edge.col + .5, edge.row + 1),
      };
      final distance = (centre * unit - at).distance;
      if (distance < best) {
        best = distance;
        nearest = move;
      }
    }
    if (nearest == null) return;
    setState(() {
      _state = applyDots(_state, nearest!);
      if (!_state.isFinished && _state.currentPlayer == kAi) {
        scheduleAi(_aiStep);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mine = _state.boxCountOf(kYou), theirs = _state.boxCountOf(kAi);
    return _BoardFrame(
      message: _state.isFinished
          ? (mine == theirs
                ? 'Draw'
                : mine > theirs
                ? 'You win!'
                : 'AI wins')
          : _state.currentPlayer == kYou
          ? 'Your turn'
          : 'AI is thinking…',
      score: '$mine - $theirs',
      help: 'Tap between two dots. Close a box to claim it and go again.',
      onRestart: _restart,
      board: LayoutBuilder(
        builder: (context, constraints) {
          // Half a cell of margin round the grid.
          final unit = constraints.maxWidth / kDots;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _tap(d.localPosition, unit),
            child: CustomPaint(
              size: Size.square(constraints.maxWidth),
              painter: _DotsPainter(_state, widget.accent),
            ),
          );
        },
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  final DotsAndBoxesState state;
  final Color accent;
  const _DotsPainter(this.state, this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / kDots;
    Offset dot(int row, int col) => Offset(col + .5, row + .5) * unit;
    Color colourOf(String id) => id == kYou ? accent : AppTheme.ctaFill;

    for (final box in allBoxes) {
      final owner = state.boxOwners['${box.row}_${box.col}'];
      if (owner == null) continue;
      canvas.drawRect(
        Rect.fromPoints(dot(box.row, box.col), dot(box.row + 1, box.col + 1)),
        Paint()..color = colourOf(owner).withValues(alpha: .45),
      );
    }

    void line(Offset a, Offset b, String? owner) => canvas.drawLine(
      a,
      b,
      Paint()
        ..strokeWidth = owner == null ? 2 : 7
        ..strokeCap = StrokeCap.round
        ..color = owner == null
            ? AppTheme.ink.withValues(alpha: .15)
            : colourOf(owner),
    );

    for (var r = 0; r < kDots; r++) {
      for (var c = 0; c < kBoxesPerSide; c++) {
        line(dot(r, c), dot(r, c + 1), state.hEdges[HEdge(r, c).key]);
        line(dot(c, r), dot(c + 1, r), state.vEdges[VEdge(c, r).key]);
      }
    }
    for (var r = 0; r < kDots; r++) {
      for (var c = 0; c < kDots; c++) {
        canvas.drawCircle(dot(r, c), 7, Paint()..color = AppTheme.ink);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.state != state;
}
