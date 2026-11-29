import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../solo_puzzle_logic.dart';
import '../solo_widgets.dart';
import 'puzzle_logic.dart';

/// A square grid of tiles.
class _Tiles extends StatelessWidget {
  final int side;
  final Color Function(int i) colour;
  final Widget? Function(int i) child;
  final void Function(int i) onTap;
  final void Function(int i)? onLongPress;

  const _Tiles({
    required this.side,
    required this.colour,
    required this.child,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => GridView.builder(
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.zero,
    itemCount: side * side,
    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: side,
      mainAxisSpacing: 5,
      crossAxisSpacing: 5,
    ),
    itemBuilder: (_, i) => GestureDetector(
      onTap: () => onTap(i),
      onLongPress: onLongPress == null ? null : () => onLongPress!(i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colour(i),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppTheme.ink.withValues(alpha: .3),
            width: 1.5,
          ),
        ),
        child: child(i),
      ),
    ),
  );
}

class _PuzzleFrame extends StatelessWidget {
  final String message;
  final String score;
  final VoidCallback onRestart;
  final Widget board;
  final Widget? footer;

  const _PuzzleFrame({
    required this.message,
    required this.score,
    required this.onRestart,
    required this.board,
    this.footer,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(message: message, score: score, onRestart: onRestart),
      const SizedBox(height: 12),
      Expanded(
        child: Center(child: AspectRatio(aspectRatio: 1, child: board)),
      ),
      if (footer != null) ...[const SizedBox(height: 10), footer!],
    ],
  );
}

Widget _number(Object value, {double size = 26, Color color = AppTheme.ink}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '$value',
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );

// --- Sudoku --------------------------------------------------------------

class SudokuGame extends StatefulWidget {
  final Color accent;
  const SudokuGame({super.key, required this.accent});

  @override
  State<SudokuGame> createState() => _SudokuGameState();
}

class _SudokuGameState extends State<SudokuGame> {
  final _random = Random();
  late List<int> _cells;
  late Set<int> _fixed;
  int? _selected;
  int _moves = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _cells = sudokuSixSolution(shift: _random.nextInt(6));
    // Relabelling the digits gives far more than six different grids.
    final digits = [1, 2, 3, 4, 5, 6]..shuffle(_random);
    _cells = [for (final v in _cells) digits[v - 1]];
    _fixed = {};
    for (var i = 0; i < 36; i++) {
      if (_random.nextDouble() < .52) {
        _fixed.add(i);
      } else {
        _cells[i] = 0;
      }
    }
    _selected = null;
    _moves = 0;
  }

  void _enter(int value) {
    final i = _selected;
    if (i == null || isSolvedSudokuSix(_cells)) return;
    setState(() {
      _cells[i] = value;
      _moves++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bad = sudokuSixConflicts(_cells);
    return _PuzzleFrame(
      message: isSolvedSudokuSix(_cells)
          ? 'Puzzle complete!'
          : 'Each row, column and 2×3 box holds 1 to 6.',
      score: '$_moves',
      onRestart: () => setState(_reset),
      board: _Tiles(
        side: 6,
        onTap: (i) {
          if (!_fixed.contains(i)) setState(() => _selected = i);
        },
        colour: (i) => i == _selected
            ? widget.accent.withValues(alpha: .5)
            : (i ~/ 12 + (i % 6) ~/ 3).isEven
            ? AppTheme.panelLight
            : AppTheme.offGround,
        child: (i) => _cells[i] == 0
            ? null
            : _number(
                _cells[i],
                color: bad.contains(i)
                    ? AppTheme.ctaFill
                    : _fixed.contains(i)
                    ? AppTheme.ink
                    : widget.accent,
              ),
      ),
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var n = 1; n <= 6; n++)
            Expanded(
              child: TextButton(onPressed: () => _enter(n), child: _number(n)),
            ),
          IconButton(
            tooltip: 'Erase',
            onPressed: () => _enter(0),
            icon: const Icon(Icons.backspace_outlined),
          ),
        ],
      ),
    );
  }
}

// --- 2048 ----------------------------------------------------------------

class Game2048 extends StatefulWidget {
  final Color accent;
  const Game2048({super.key, required this.accent});

  @override
  State<Game2048> createState() => _Game2048State();
}

class _Game2048State extends State<Game2048> {
  final _random = Random();
  late List<int> _cells;
  int _moves = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _cells = List.filled(16, 0);
    spawn2048(_cells, _random);
    spawn2048(_cells, _random);
    _moves = 0;
  }

  void _slide(SlideDirection direction) {
    setState(() {
      if (!move2048(_cells, direction)) return;
      _moves++;
      spawn2048(_cells, _random);
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = _cells.reduce(max);
    Widget arrow(IconData icon, String tip, SlideDirection direction) =>
        IconButton.filledTonal(
          tooltip: tip,
          onPressed: () => _slide(direction),
          icon: Icon(icon),
        );
    return _PuzzleFrame(
      message: isStuck2048(_cells)
          ? 'No moves left. Best tile $top'
          : top >= 2048
          ? '2048! Keep going.'
          : 'Swipe to merge equal tiles.',
      score: '$_moves',
      onRestart: () => setState(_reset),
      board: GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v != 0) {
            _slide(v < 0 ? SlideDirection.left : SlideDirection.right);
          }
        },
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v != 0) _slide(v < 0 ? SlideDirection.up : SlideDirection.down);
        },
        child: _Tiles(
          side: 4,
          onTap: (_) {},
          colour: (i) => _cells[i] == 0
              ? AppTheme.panelLight
              : Color.lerp(
                  AppTheme.offGround,
                  widget.accent,
                  min(1, (_cells[i].bitLength - 1) / 11),
                )!,
          child: (i) => _cells[i] == 0
              ? null
              : _number(
                  _cells[i],
                  color: _cells[i] >= 64 ? AppTheme.night : AppTheme.ink,
                ),
        ),
      ),
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          arrow(Icons.arrow_left_rounded, 'Move left', SlideDirection.left),
          arrow(Icons.arrow_drop_up_rounded, 'Move up', SlideDirection.up),
          arrow(
            Icons.arrow_drop_down_rounded,
            'Move down',
            SlideDirection.down,
          ),
          arrow(Icons.arrow_right_rounded, 'Move right', SlideDirection.right),
        ],
      ),
    );
  }
}

// --- Minesweeper ---------------------------------------------------------

class MinesweeperGame extends StatefulWidget {
  final Color accent;
  const MinesweeperGame({super.key, required this.accent});

  @override
  State<MinesweeperGame> createState() => _MinesweeperGameState();
}

class _MinesweeperGameState extends State<MinesweeperGame> {
  static const _side = 8, _mineCount = 10;
  final _random = Random();

  /// Laid on the first tap, so that tap is never a mine.
  List<int>? _counts;
  final Set<int> _open = {};
  final Set<int> _flags = {};
  bool _lost = false;

  bool get _won => _open.length == _side * _side - _mineCount && !_lost;

  void _reset() => setState(() {
    _counts = null;
    _open.clear();
    _flags.clear();
    _lost = false;
  });

  List<int> _layMines(int safe) {
    final choices = [
      for (var i = 0; i < _side * _side; i++)
        // Keeps the whole neighbourhood of the first tap clear.
        if ((i ~/ _side - safe ~/ _side).abs() > 1 ||
            (i % _side - safe % _side).abs() > 1)
          i,
    ]..shuffle(_random);
    return mineNeighbourCounts(_side, choices.take(_mineCount).toSet());
  }

  void _tap(int i) {
    if (_lost || _won || _flags.contains(i) || _open.contains(i)) return;
    setState(() {
      final counts = _counts ??= _layMines(i);
      if (counts[i] < 0) {
        _lost = true;
        for (var n = 0; n < counts.length; n++) {
          if (counts[n] < 0) _open.add(n);
        }
      } else {
        final region = revealMinesweeperRegion(counts, _side, i);
        _open.addAll(region);
        _flags.removeAll(region);
      }
    });
  }

  void _flag(int i) {
    if (_lost || _won || _open.contains(i)) return;
    setState(() => _flags.contains(i) ? _flags.remove(i) : _flags.add(i));
  }

  @override
  Widget build(BuildContext context) => _PuzzleFrame(
    message: _lost
        ? 'Mine hit. Try again!'
        : _won
        ? 'Field cleared!'
        : 'Tap to dig. Hold to flag.',
    score: '${_mineCount - _flags.length}',
    onRestart: _reset,
    board: _Tiles(
      side: _side,
      onTap: _tap,
      onLongPress: _flag,
      colour: (i) => !_open.contains(i)
          ? AppTheme.offGround
          : _counts![i] < 0
          ? AppTheme.ctaFill
          : AppTheme.night,
      child: (i) {
        if (!_open.contains(i)) {
          return _flags.contains(i)
              ? Icon(Icons.flag_rounded, color: widget.accent, size: 20)
              : null;
        }
        if (_counts![i] < 0) {
          return const Icon(Icons.dangerous_rounded, size: 20);
        }
        return _counts![i] == 0 ? null : _number(_counts![i], size: 20);
      },
    ),
  );
}

// --- Nonogram ------------------------------------------------------------

class NonogramGame extends StatefulWidget {
  final Color accent;
  const NonogramGame({super.key, required this.accent});

  @override
  State<NonogramGame> createState() => _NonogramGameState();
}

class _NonogramGameState extends State<NonogramGame> {
  static const _side = 5;
  final _random = Random();
  late List<bool> _picture;

  /// 0 blank, 1 filled, 2 crossed out.
  late List<int> _cells;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _picture = List.generate(_side * _side, (_) => _random.nextDouble() < .55);
    _cells = List.filled(_side * _side, 0);
  }

  @override
  Widget build(BuildContext context) {
    final solved = matchesClues(
      [for (final v in _cells) v == 1],
      _picture,
      _side,
    );
    final rows = rowClues(_picture, _side);
    final columns = columnClues(_picture, _side);
    return _PuzzleFrame(
      message: solved
          ? 'Picture complete!'
          : 'Numbers are runs of filled squares. Tap: fill, cross, clear.',
      score: '${_cells.where((v) => v == 1).length}',
      onRestart: () => setState(_reset),
      board: LayoutBuilder(
        builder: (context, box) {
          final clueSize = box.maxWidth * .2;
          return Column(
            children: [
              SizedBox(
                height: clueSize,
                child: Row(
                  children: [
                    SizedBox(width: clueSize),
                    for (final clue in columns)
                      Expanded(
                        child: Center(
                          child: _number(clue.join('\n'), size: 15),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: clueSize,
                      child: Column(
                        children: [
                          for (final clue in rows)
                            Expanded(
                              child: Center(
                                child: _number(clue.join(' '), size: 15),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _Tiles(
                        side: _side,
                        onTap: (i) {
                          if (!solved) {
                            setState(() => _cells[i] = (_cells[i] + 1) % 3);
                          }
                        },
                        colour: (i) => _cells[i] == 1
                            ? widget.accent
                            : AppTheme.panelLight,
                        child: (i) => _cells[i] == 2
                            ? const Icon(Icons.close_rounded)
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// --- 15-Puzzle -----------------------------------------------------------

class FifteenGame extends StatefulWidget {
  final Color accent;
  const FifteenGame({super.key, required this.accent});

  @override
  State<FifteenGame> createState() => _FifteenGameState();
}

class _FifteenGameState extends State<FifteenGame> {
  final _random = Random();
  late List<int> _cells = shuffledSolvableFifteen(_random);
  int _moves = 0;

  @override
  Widget build(BuildContext context) => _PuzzleFrame(
    message: isSolvedFifteen(_cells)
        ? 'Puzzle complete!'
        : 'Slide tiles into number order.',
    score: '$_moves',
    onRestart: () => setState(() {
      _cells = shuffledSolvableFifteen(_random);
      _moves = 0;
    }),
    board: _Tiles(
      side: 4,
      onTap: (i) {
        if (isSolvedFifteen(_cells)) return;
        setState(() {
          if (moveFifteenTile(_cells, i)) _moves++;
        });
      },
      colour: (i) => _cells[i] == 0 ? AppTheme.night : AppTheme.panelLight,
      child: (i) => _cells[i] == 0 ? null : _number(_cells[i]),
    ),
  );
}

// --- Lights Out ----------------------------------------------------------

class LightsGame extends StatefulWidget {
  final Color accent;
  const LightsGame({super.key, required this.accent});

  @override
  State<LightsGame> createState() => _LightsGameState();
}

class _LightsGameState extends State<LightsGame> {
  final _random = Random();
  late List<int> _cells = solvableLightsBoard(_random, 5);
  int _moves = 0;

  @override
  Widget build(BuildContext context) {
    final solved = _cells.every((v) => v == 0);
    return _PuzzleFrame(
      message: solved
          ? 'All out!'
          : 'A tap flips a light and its neighbours. Turn all off.',
      score: '$_moves',
      onRestart: () => setState(() {
        _cells = solvableLightsBoard(_random, 5);
        _moves = 0;
      }),
      board: _Tiles(
        side: 5,
        onTap: (i) {
          if (solved) return;
          setState(() {
            pressLight(_cells, 5, i);
            _moves++;
          });
        },
        colour: (i) => _cells[i] == 1 ? widget.accent : AppTheme.panelLight,
        child: (_) => null,
      ),
    );
  }
}

// --- Memory --------------------------------------------------------------

class MemoryGame extends StatefulWidget {
  final Color accent;
  const MemoryGame({super.key, required this.accent});

  @override
  State<MemoryGame> createState() => _MemoryGameState();
}

class _MemoryGameState extends State<MemoryGame> {
  static const _icons = [
    Icons.star_rounded,
    Icons.favorite_rounded,
    Icons.bolt_rounded,
    Icons.pets_rounded,
    Icons.local_pizza_rounded,
    Icons.music_note_rounded,
    Icons.rocket_launch_rounded,
    Icons.anchor_rounded,
  ];
  final _random = Random();
  late List<int> _cards;
  final Set<int> _matched = {};
  final List<int> _faceUp = [];
  Timer? _hide;
  int _turns = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _hide?.cancel();
    _cards = [for (var i = 0; i < 16; i++) i % 8]..shuffle(_random);
    _matched.clear();
    _faceUp.clear();
    _turns = 0;
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _tap(int i) {
    if (_matched.contains(i) || _faceUp.contains(i) || _faceUp.length == 2) {
      return;
    }
    setState(() {
      _faceUp.add(i);
      if (_faceUp.length < 2) return;
      _turns++;
      if (_cards[_faceUp[0]] == _cards[_faceUp[1]]) {
        _matched.addAll(_faceUp);
        _faceUp.clear();
      } else {
        // Long enough to remember both before they turn back.
        _hide = Timer(const Duration(milliseconds: 800), () {
          if (mounted) setState(_faceUp.clear);
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => _PuzzleFrame(
    message: _matched.length == 16
        ? 'All pairs found!'
        : 'Find every matching pair.',
    score: '$_turns',
    onRestart: () => setState(_reset),
    board: _Tiles(
      side: 4,
      onTap: _tap,
      colour: (i) => _matched.contains(i)
          ? widget.accent
          : _faceUp.contains(i)
          ? AppTheme.offGround
          : AppTheme.panelLight,
      child: (i) => _matched.contains(i) || _faceUp.contains(i)
          ? Icon(
              _icons[_cards[i]],
              size: 34,
              color: _matched.contains(i) ? AppTheme.night : AppTheme.ink,
            )
          : const Icon(Icons.question_mark_rounded, color: Colors.white38),
    ),
  );
}

// --- Flow ----------------------------------------------------------------

class FlowGame extends StatefulWidget {
  final Color accent;
  const FlowGame({super.key, required this.accent});

  @override
  State<FlowGame> createState() => _FlowGameState();
}

class _FlowGameState extends State<FlowGame> {
  final _random = Random();
  late FlowBoard _board = FlowBoard(generateFlow(_random));
  int? _drawing;

  void _reset() => setState(() {
    _board = FlowBoard(generateFlow(_random));
    _drawing = null;
  });

  @override
  Widget build(BuildContext context) {
    final connected = List.generate(
      _board.ends.length,
      _board.isConnected,
    ).where((c) => c).length;
    return _PuzzleFrame(
      message: _board.isSolved
          ? 'Puzzle complete!'
          : 'Drag between matching dots. Fill every square.',
      score: '$connected/${_board.ends.length}',
      onRestart: _reset,
      board: LayoutBuilder(
        builder: (context, box) {
          int? cellAt(Offset at) {
            final unit = box.maxWidth / _board.side;
            final column = (at.dx / unit).floor(), row = (at.dy / unit).floor();
            return column < 0 ||
                    column >= _board.side ||
                    row < 0 ||
                    row >= _board.side
                ? null
                : row * _board.side + column;
          }

          return Listener(
            onPointerDown: (e) {
              final cell = cellAt(e.localPosition);
              if (cell == null || _board.isSolved) return;
              setState(() => _drawing = _board.begin(cell));
            },
            onPointerMove: (e) {
              final cell = cellAt(e.localPosition);
              if (cell == null || _drawing == null || _board.isSolved) return;
              setState(() => _board.extend(_drawing!, cell));
            },
            onPointerUp: (_) => _drawing = null,
            child: CustomPaint(
              size: Size.square(box.maxWidth),
              painter: _FlowPainter(_board),
            ),
          );
        },
      ),
    );
  }
}

class _FlowPainter extends CustomPainter {
  final FlowBoard board;
  const _FlowPainter(this.board);

  static const _colours = [
    Color(0xFFE24B4A),
    Color(0xFF378ADD),
    Color(0xFF63A022),
    Color(0xFFEF9F27),
    Color(0xFFAF6FE0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / board.side;
    Offset centre(int cell) =>
        Offset(cell % board.side + .5, cell ~/ board.side + .5) * unit;

    for (var i = 0; i < board.side * board.side; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: centre(i),
            width: unit,
            height: unit,
          ).deflate(2),
          const Radius.circular(8),
        ),
        Paint()..color = AppTheme.panelLight,
      );
    }
    for (var colour = 0; colour < board.ends.length; colour++) {
      final paint = Paint()
        ..color = _colours[colour]
        ..strokeWidth = unit * .3
        ..strokeCap = StrokeCap.round;
      final path = board.paths[colour];
      for (var i = 1; i < path.length; i++) {
        canvas.drawLine(centre(path[i - 1]), centre(path[i]), paint);
      }
      for (final dot in [board.ends[colour].$1, board.ends[colour].$2]) {
        canvas.drawCircle(centre(dot), unit * .32, paint);
      }
    }
  }

  // The board is mutated in place while dragging.
  @override
  bool shouldRepaint(_FlowPainter old) => true;
}
