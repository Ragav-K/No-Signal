import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

class SoloGameScreen extends StatelessWidget {
  final String gameId;
  final String title;
  final Color accent;

  const SoloGameScreen({
    super.key,
    required this.gameId,
    required this.title,
    required this.accent,
  });

  static const _words = {'wordle', 'anagram', 'hangman', 'crossword'};
  static const _arcade = {
    'snake',
    'tetris',
    'tapper',
    'breakout',
    'dino',
    'pong',
    'whack',
    'simon',
  };
  static const _boards = {
    'tic_tac_toe',
    'connect_four',
    'checkers',
    'chess',
    'reversi',
    'dots',
  };

  @override
  Widget build(BuildContext context) {
    final Widget game;
    if (_words.contains(gameId)) {
      game = _WordGame(key: ValueKey(gameId), id: gameId, accent: accent);
    } else if (_arcade.contains(gameId)) {
      game = _ArcadeGame(key: ValueKey(gameId), id: gameId, accent: accent);
    } else if (_boards.contains(gameId)) {
      game = _BoardGame(key: ValueKey(gameId), id: gameId, accent: accent);
    } else if (gameId == 'yahtzee') {
      game = _DiceGame(key: ValueKey(gameId), accent: accent);
    } else {
      game = _PuzzleGame(key: ValueKey(gameId), id: gameId, accent: accent);
    }

    return Scaffold(
      appBar: AppBar(title: Text(title.toUpperCase())),
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: game,
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  final Color accent;
  const _Panel({required this.child, required this.accent});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: AppTheme.stickerBox(fill: AppTheme.panel, borderColor: accent),
    child: child,
  );
}

class _TopLine extends StatelessWidget {
  final String message;
  final String score;
  final VoidCallback onRestart;
  const _TopLine(this.message, this.score, this.onRestart);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(message, style: Theme.of(context).textTheme.titleMedium),
      ),
      Text(score, style: Theme.of(context).textTheme.titleLarge),
      IconButton(
        tooltip: 'Restart',
        onPressed: onRestart,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ],
  );
}

class _PuzzleGame extends StatefulWidget {
  final String id;
  final Color accent;
  const _PuzzleGame({super.key, required this.id, required this.accent});

  @override
  State<_PuzzleGame> createState() => _PuzzleGameState();
}

class _PuzzleGameState extends State<_PuzzleGame> {
  final _random = Random();
  late List<int> _cells;
  late Set<int> _target;
  int _moves = 0;
  int? _first;
  bool _won = false;

  int get _side => widget.id == 'sudoku' ? 6 : 4;
  String get _help => switch (widget.id) {
    'sudoku' => 'Tap blanks until every row contains 1 to 6.',
    '2048' => 'Tap adjacent equal tiles to merge toward 2048.',
    'minesweeper' => 'Reveal every safe square. Red squares are mines.',
    'nonogram' => 'Match the small target pattern shown above the board.',
    'fifteen' => 'Slide tiles beside the empty space into number order.',
    'lights' => 'A tap flips that light and its neighbours. Turn all off.',
    'flow' => 'Pair matching numbers without reusing a square.',
    _ => 'Find and match every pair.',
  };

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _moves = 0;
    _first = null;
    _won = false;
    final count = _side * _side;
    _target = {
      for (var i = 0; i < count; i++)
        if (_random.nextBool()) i,
    };
    if (widget.id == 'fifteen') {
      _cells = List.generate(16, (i) => i)..shuffle(_random);
    } else if (widget.id == 'memory' || widget.id == 'flow') {
      _cells = [
        ...List.generate(count ~/ 2, (i) => i + 1),
        ...List.generate(count ~/ 2, (i) => i + 1),
      ]..shuffle(_random);
    } else if (widget.id == 'sudoku') {
      _cells = List.generate(count, (i) => (i + i ~/ _side) % _side + 1);
      for (var i = 0; i < count; i++) if (_random.nextBool()) _cells[i] = 0;
    } else if (widget.id == '2048') {
      _cells = List.filled(16, 0)..[_random.nextInt(16)] = 2;
      _cells[_random.nextInt(16)] = 2;
    } else if (widget.id == 'minesweeper') {
      _cells = List.generate(count, (i) => _target.contains(i) ? -1 : 0);
    } else {
      _cells = List.filled(count, 0);
      if (widget.id == 'lights') {
        for (var i = 0; i < count; i++) _cells[i] = _random.nextInt(2);
      }
    }
  }

  void _tap(int i) {
    if (_won) return;
    setState(() {
      _moves++;
      if (widget.id == 'fifteen') {
        final empty = _cells.indexOf(0);
        if ((empty - i).abs() == 1 || (empty - i).abs() == 4) {
          _cells[empty] = _cells[i];
          _cells[i] = 0;
        }
        _won = List.generate(
          15,
          (n) => n + 1,
        ).asMap().entries.every((e) => _cells[e.key] == e.value);
      } else if (widget.id == 'lights') {
        for (final p in [i, i - 1, i + 1, i - _side, i + _side]) {
          if (p >= 0 &&
              p < _cells.length &&
              (p == i || p ~/ _side == i ~/ _side || p % _side == i % _side)) {
            _cells[p] = 1 - _cells[p];
          }
        }
        _won = _cells.every((v) => v == 0);
      } else if (widget.id == 'memory' || widget.id == 'flow') {
        if (_cells[i] <= 0) return;
        if (_first == null) {
          _first = i;
        } else if (_first != i) {
          if (_cells[_first!] == _cells[i]) {
            _cells[_first!] *= -1;
            _cells[i] *= -1;
          }
          _first = null;
          _won = _cells.every((v) => v < 0);
        }
      } else if (widget.id == 'sudoku') {
        _cells[i] = _cells[i] % _side + 1;
        _won =
            !_cells.contains(0) &&
            List.generate(
              _side,
              (r) => _cells.skip(r * _side).take(_side).toSet().length == _side,
            ).every((v) => v);
      } else if (widget.id == '2048') {
        if (_first == null) {
          _first = i;
        } else {
          if (_first != i &&
              _cells[_first!] > 0 &&
              _cells[_first!] == _cells[i]) {
            _cells[i] *= 2;
            _cells[_first!] = 0;
            final empty = [
              for (var n = 0; n < 16; n++)
                if (_cells[n] == 0) n,
            ];
            if (empty.isNotEmpty)
              _cells[empty[_random.nextInt(empty.length)]] =
                  _random.nextInt(5) == 0 ? 4 : 2;
          }
          _first = null;
          _won = _cells.any((v) => v >= 2048);
        }
      } else if (widget.id == 'minesweeper') {
        if (_cells[i] == -1) {
          _cells[i] = -2;
          _won = true;
        } else {
          _cells[i] = 2;
          _won = !_cells.contains(0);
        }
      } else {
        _cells[i] = 1 - _cells[i];
        _won = List.generate(
          _cells.length,
          (n) => _cells[n] == (_target.contains(n) ? 1 : 0),
        ).every((v) => v);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _TopLine(
        _won
            ? (widget.id == 'minesweeper' && _cells.contains(-2)
                  ? 'Mine hit. Try again!'
                  : 'Puzzle complete!')
            : _help,
        '$_moves',
        () => setState(_reset),
      ),
      const SizedBox(height: 12),
      if (widget.id == 'nonogram')
        Wrap(
          spacing: 4,
          children: [for (final i in _target) Chip(label: Text('${i + 1}'))],
        ),
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _cells.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _side,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemBuilder: (_, i) {
                final v = _cells[i];
                final hidden =
                    (widget.id == 'memory' || widget.id == 'flow') &&
                    _first != i &&
                    v > 0;
                final active = v < 0 || v == 1 || v == 2;
                return InkWell(
                  onTap: () => _tap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    decoration: BoxDecoration(
                      color: active ? widget.accent : AppTheme.panelLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTheme.ink.withValues(alpha: .35),
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      hidden
                          ? '?'
                          : v == 0
                          ? ''
                          : v == -2
                          ? 'X'
                          : '${v.abs()}',
                      style: TextStyle(
                        fontSize: _side == 6 ? 20 : 28,
                        fontWeight: FontWeight.w900,
                        color: active ? AppTheme.night : AppTheme.ink,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ],
  );
}

class _WordGame extends StatefulWidget {
  final String id;
  final Color accent;
  const _WordGame({super.key, required this.id, required this.accent});
  @override
  State<_WordGame> createState() => _WordGameState();
}

class _WordGameState extends State<_WordGame> {
  static const _bank = [
    ('SIGNAL', 'A transmitted indication'),
    ('PARTY', 'A fun gathering'),
    ('BOARD', 'A flat game surface'),
    ('PIXEL', 'A tiny screen element'),
    ('QUICK', 'Fast'),
  ];
  final _controller = TextEditingController();
  late (String, String) _round;
  int _score = 0;
  int _tries = 0;
  String _notice = '';

  @override
  void initState() {
    super.initState();
    _newRound();
  }

  void _newRound() {
    _round = _bank[Random().nextInt(_bank.length)];
    _controller.clear();
    _tries = 0;
    _notice = '';
  }

  void _submit() {
    final answer = _controller.text.trim().toUpperCase();
    setState(() {
      _tries++;
      if (answer == _round.$1) {
        _score += max(1, 7 - _tries);
        _notice = 'Correct! +${max(1, 7 - _tries)}';
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted) setState(_newRound);
        });
      } else {
        _notice = widget.id == 'hangman'
            ? '${6 - _tries} guesses left'
            : 'Not quite. Try again.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final clue = widget.id == 'anagram'
        ? (_round.$1.split('')..shuffle()).join(' ')
        : _round.$2;
    return Column(
      children: [
        _TopLine(
          widget.id == 'crossword'
              ? 'Solve the clue'
              : widget.id == 'hangman'
              ? 'Guess before six misses'
              : 'Find the word',
          '$_score pts',
          () => setState(_newRound),
        ),
        const Spacer(),
        _Panel(
          accent: widget.accent,
          child: Column(
            children: [
              Text(
                clue.toUpperCase(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _controller,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(hintText: 'TYPE YOUR ANSWER'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _tries >= 6 ? () => setState(_newRound) : _submit,
                child: Text(_tries >= 6 ? 'NEXT WORD' : 'CHECK'),
              ),
              if (_notice.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _notice,
                    style: TextStyle(
                      color: widget.accent,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Spacer(),
      ],
    );
  }
}

class _ArcadeGame extends StatefulWidget {
  final String id;
  final Color accent;
  const _ArcadeGame({super.key, required this.id, required this.accent});
  @override
  State<_ArcadeGame> createState() => _ArcadeGameState();
}

class _ArcadeGameState extends State<_ArcadeGame> {
  final _random = Random();
  Timer? _timer;
  int _score = 0, _seconds = 30, _target = 12;
  bool _running = false;

  void _start() {
    _timer?.cancel();
    setState(() {
      _score = 0;
      _seconds = 30;
      _running = true;
      _target = _random.nextInt(25);
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _seconds--;
        if (_seconds <= 0) {
          _running = false;
          timer.cancel();
        }
      });
    });
  }

  void _hit(int i) {
    if (_running && i == _target)
      setState(() {
        _score++;
        _target = _random.nextInt(25);
      });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _verb => switch (widget.id) {
    'snake' => 'Catch the food',
    'tetris' => 'Clear the flashing block',
    'breakout' => 'Break the brick',
    'dino' => 'Jump the obstacle',
    'pong' => 'Return the ball',
    'simon' => 'Repeat the signal',
    _ => 'Hit the target',
  };

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _TopLine(
        _running
            ? _verb
            : _seconds == 0
            ? 'Time! Final score: $_score'
            : '30-second challenge',
        '$_seconds s',
        _start,
      ),
      const SizedBox(height: 14),
      Expanded(
        child: _Panel(
          accent: widget.accent,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 25,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
            ),
            itemBuilder: (_, i) => InkWell(
              onTap: () => _hit(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                decoration: BoxDecoration(
                  color: _running && i == _target
                      ? widget.accent
                      : AppTheme.panelLight,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: _running && i == _target
                    ? Icon(
                        widget.id == 'dino'
                            ? Icons.landscape_rounded
                            : Icons.bolt_rounded,
                        color: AppTheme.night,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        'SCORE  $_score',
        style: Theme.of(context).textTheme.displaySmall
            ?.copyWith(color: widget.accent),
      ),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: _running ? null : _start,
        child: Text(_seconds == 30 ? 'START' : 'PLAY AGAIN'),
      ),
    ],
  );
}

class _BoardGame extends StatefulWidget {
  final String id;
  final Color accent;
  const _BoardGame({super.key, required this.id, required this.accent});
  @override
  State<_BoardGame> createState() => _BoardGameState();
}

class _BoardGameState extends State<_BoardGame> {
  late List<int> _board;
  bool _over = false;
  String _message = 'Your turn';
  int get _columns => widget.id == 'connect_four'
      ? 7
      : widget.id == 'checkers' ||
            widget.id == 'chess' ||
            widget.id == 'reversi'
      ? 8
      : 3;
  int get _rows => widget.id == 'connect_four' ? 6 : _columns;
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
    for (var r = 0; r < _rows; r++)
      for (var c = 0; c <= _columns - need; c++)
        lines.add([for (var n = 0; n < need; n++) r * _columns + c + n]);
    for (var c = 0; c < _columns; c++)
      for (var r = 0; r <= _rows - need; r++)
        lines.add([for (var n = 0; n < need; n++) (r + n) * _columns + c]);
    for (var r = 0; r <= _rows - need; r++)
      for (var c = 0; c <= _columns - need; c++)
        lines.add([for (var n = 0; n < need; n++) (r + n) * _columns + c + n]);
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
    final ai = empty[Random().nextInt(empty.length)];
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
      _TopLine(_message, 'YOU vs AI', () => setState(_reset)),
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
                          size: _columns == 8 ? 24 : 42,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
      Text(
        widget.id == 'dots'
            ? 'Complete a row of three boxes to score.'
            : 'Make a line before the AI.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}

class _DiceGame extends StatefulWidget {
  final Color accent;
  const _DiceGame({super.key, required this.accent});
  @override
  State<_DiceGame> createState() => _DiceGameState();
}

class _DiceGameState extends State<_DiceGame> {
  final _random = Random();
  List<int> _dice = List.filled(5, 1);
  Set<int> _held = {};
  int _rolls = 0, _round = 1, _score = 0;
  void _roll() {
    if (_rolls >= 3) return;
    setState(() {
      for (var i = 0; i < 5; i++)
        if (!_held.contains(i)) _dice[i] = _random.nextInt(6) + 1;
      _rolls++;
    });
  }

  void _bank() {
    if (_rolls == 0) return;
    setState(() {
      final counts = {
        for (final d in _dice) d: _dice.where((v) => v == d).length,
      };
      final best = counts.values.reduce(max);
      _score += best >= 5
          ? 50
          : best >= 4
          ? _dice.reduce((a, b) => a + b) + 20
          : _dice.reduce((a, b) => a + b);
      _round++;
      _rolls = 0;
      _held = {};
      _dice = List.filled(5, 1);
    });
  }

  void _reset() {
    _dice = List.filled(5, 1);
    _held = {};
    _rolls = 0;
    _round = 1;
    _score = 0;
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _TopLine(
        _round > 13 ? 'Scorecard complete!' : 'Round $_round of 13',
        '$_score pts',
        () => setState(_reset),
      ),
      const Spacer(),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: [
          for (var i = 0; i < 5; i++)
            InkWell(
              onTap: _rolls == 0
                  ? null
                  : () => setState(
                      () => _held.contains(i) ? _held.remove(i) : _held.add(i),
                    ),
              child: Container(
                width: 62,
                height: 62,
                alignment: Alignment.center,
                decoration: AppTheme.stickerBox(
                  fill: _held.contains(i) ? widget.accent : AppTheme.panelLight,
                  borderColor: widget.accent,
                ),
                child: Text(
                  '${_dice[i]}',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: _held.contains(i) ? AppTheme.night : AppTheme.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 28),
      Text('ROLL $_rolls / 3', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _round > 13
            ? null
            : _rolls < 3
            ? _roll
            : null,
        child: const Text('ROLL DICE'),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: _round > 13 || _rolls == 0 ? null : _bank,
        child: const Text('BANK THIS ROUND'),
      ),
      const Spacer(),
    ],
  );
}
