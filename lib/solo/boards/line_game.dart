import 'dart:math';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../solo_puzzle_logic.dart';
import '../solo_widgets.dart';

/// Tic-tac-toe and Connect Four.
class LineGame extends StatefulWidget {
  final String id;
  final Color accent;
  const LineGame({super.key, required this.id, required this.accent});
  @override
  State<LineGame> createState() => _LineGameState();
}

class _LineGameState extends State<LineGame> {
  late List<int> _board;
  bool _over = false;
  String _message = 'Your turn';
  int get _columns => widget.id == 'connect_four' ? 7 : 3;
  int get _rows => widget.id == 'connect_four' ? 6 : 3;
  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _board = List.filled(_columns * _rows, 0);
    _over = false;
    _message = 'Your turn';
  }

  List<List<int>> get _lines {
    final lines = <List<int>>[];
    final need = widget.id == 'connect_four' ? 4 : 3;
    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _columns; c++) {
        // Across, down, and both diagonals from this square.
        for (final (dr, dc) in const [(0, 1), (1, 0), (1, 1), (1, -1)]) {
          final endRow = r + dr * (need - 1), endColumn = c + dc * (need - 1);
          if (endRow >= _rows || endColumn < 0 || endColumn >= _columns) {
            continue;
          }
          lines.add([
            for (var n = 0; n < need; n++) (r + dr * n) * _columns + c + dc * n,
          ]);
        }
      }
    }
    return lines;
  }

  int _winner() {
    for (final line in _lines) {
      final v = _board[line.first];
      if (v != 0 && line.every((i) => _board[i] == v)) return v;
    }
    return 0;
  }

  void _tap(int i) {
    if (_over) return;
    if (widget.id == 'connect_four') {
      final col = i % _columns;
      final spots = [for (var r = _rows - 1; r >= 0; r--) r * _columns + col];
      i = spots.firstWhere((p) => _board[p] == 0, orElse: () => -1);
    }
    if (i < 0 || _board[i] != 0) return;
    setState(() {
      _board[i] = 1;
      _finishOrAi();
    });
  }

  void _finishOrAi() {
    if (_winner() == 1) {
      _over = true;
      _message = 'You win!';
      return;
    }
    final empty = [
      for (var i = 0; i < _board.length; i++)
        if (_board[i] == 0) i,
    ];
    if (empty.isEmpty) {
      _over = true;
      _message = 'Draw';
      return;
    }
    // In Connect Four only the lowest free cell of a column can be played.
    final legal = widget.id != 'connect_four'
        ? empty
        : [
            for (final i in empty)
              if (i + _columns >= _board.length || _board[i + _columns] != 0) i,
          ];
    final ai = chooseLineGameMove(
      board: _board,
      lines: _lines,
      moves: legal,
      columns: _columns,
      random: Random(),
    );
    _board[ai] = 2;
    if (_winner() == 2) {
      _over = true;
      _message = 'AI wins';
    } else {
      _message = 'Your turn';
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(
        message: _message,
        score: 'YOU vs AI',
        onRestart: () => setState(_reset),
      ),
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: _columns / _rows,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _board.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _columns,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemBuilder: (_, i) => InkWell(
                onTap: () => _tap(i),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.panelLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppTheme.ink.withValues(alpha: .25),
                    ),
                  ),
                  child: _board[i] == 0
                      ? null
                      : Icon(
                          _board[i] == 1
                              ? Icons.close_rounded
                              : Icons.circle_outlined,
                          color: _board[i] == 1
                              ? widget.accent
                              : AppTheme.ctaFill,
                          size: _columns == 7 ? 32 : 42,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
      Text(
        'Make a line before the AI.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}
