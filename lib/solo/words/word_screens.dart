import 'dart:math';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../solo_widgets.dart';
import 'word_logic.dart';

const _correct = Color(0xFF4E8F3A);
const _present = Color(0xFFC59322);
const _absent = Color(0xFF33404C);

Color _markColour(Mark mark) => switch (mark) {
  Mark.correct => _correct,
  Mark.present => _present,
  Mark.absent => _absent,
};

String _randomWord(Random random) =>
    kFiveLetterWords[random.nextInt(kFiveLetterWords.length)];

/// An on-screen keyboard, so the phone's own never covers the board.
class LetterKeyboard extends StatelessWidget {
  final void Function(String letter) onLetter;
  final Color? Function(String letter) colourOf;
  final VoidCallback? onEnter;
  final VoidCallback? onDelete;

  const LetterKeyboard({
    super.key,
    required this.onLetter,
    required this.colourOf,
    this.onEnter,
    this.onDelete,
  });

  Widget _key(Widget label, VoidCallback onTap, {int flex = 2, Color? fill}) =>
      Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: fill ?? AppTheme.panelLight,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: onTap,
              child: SizedBox(height: 44, child: Center(child: label)),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final row in const ['QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'])
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (row.startsWith('Z') && onEnter != null)
              _key(const Icon(Icons.check_rounded), onEnter!, flex: 3),
            for (final letter in row.split(''))
              _key(
                Text(
                  letter,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                () => onLetter(letter),
                fill: colourOf(letter),
              ),
            if (row.startsWith('Z') && onDelete != null)
              _key(const Icon(Icons.backspace_outlined), onDelete!, flex: 3),
          ],
        ),
    ],
  );
}

class _Tile extends StatelessWidget {
  final String letter;
  final Color fill;
  final Color border;
  const _Tile(this.letter, {required this.fill, required this.border});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 250),
    margin: const EdgeInsets.all(3),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: border, width: 2),
    ),
    child: FittedBox(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Text(
          letter,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
        ),
      ),
    ),
  );
}

// --- Wordle --------------------------------------------------------------

class WordleGame extends StatefulWidget {
  final Color accent;
  const WordleGame({super.key, required this.accent});

  @override
  State<WordleGame> createState() => _WordleGameState();
}

class _WordleGameState extends State<WordleGame> {
  static const _tries = 6;
  final _random = Random();
  late String _answer = _randomWord(_random);
  final List<String> _guesses = [];
  String _typing = '';
  int _streak = 0;

  bool get _won => _guesses.contains(_answer);
  bool get _over => _won || _guesses.length == _tries;

  void _next() => setState(() {
    if (!_won) _streak = 0;
    _answer = _randomWord(_random);
    _guesses.clear();
    _typing = '';
  });

  void _enter() {
    if (_over || _typing.length != 5) return;
    setState(() {
      _guesses.add(_typing);
      _typing = '';
      if (_won) _streak++;
    });
  }

  Color? _keyColour(String letter) {
    Mark? best;
    for (final guess in _guesses) {
      final marks = scoreGuess(_answer, guess);
      for (var i = 0; i < 5; i++) {
        if (guess[i] == letter &&
            (best == null || marks[i].index > best.index)) {
          best = marks[i];
        }
      }
    }
    return best == null ? null : _markColour(best);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(
        message: _won
            ? 'Got it!'
            : _over
            ? 'The word was $_answer'
            : 'Guess the five-letter word',
        score: '$_streak streak',
        onRestart: _next,
      ),
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: 5 / _tries,
            child: Column(
              children: [
                for (var row = 0; row < _tries; row++)
                  Expanded(child: _row(row)),
              ],
            ),
          ),
        ),
      ),
      if (_over)
        FilledButton(onPressed: _next, child: const Text('NEXT WORD'))
      else
        LetterKeyboard(
          colourOf: _keyColour,
          onLetter: (l) {
            if (_typing.length < 5) setState(() => _typing += l);
          },
          onEnter: _enter,
          onDelete: () {
            if (_typing.isNotEmpty) {
              setState(
                () => _typing = _typing.substring(0, _typing.length - 1),
              );
            }
          },
        ),
    ],
  );

  Widget _row(int row) {
    final done = row < _guesses.length;
    final text = done
        ? _guesses[row]
        : row == _guesses.length
        ? _typing
        : '';
    final marks = done ? scoreGuess(_answer, text) : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 5; i++)
          Expanded(
            child: _Tile(
              i < text.length ? text[i] : '',
              fill: marks == null ? AppTheme.panel : _markColour(marks[i]),
              border: marks == null ? Colors.white24 : _markColour(marks[i]),
            ),
          ),
      ],
    );
  }
}

// --- Anagram -------------------------------------------------------------

class AnagramGame extends StatefulWidget {
  final Color accent;
  const AnagramGame({super.key, required this.accent});

  @override
  State<AnagramGame> createState() => _AnagramGameState();
}

class _AnagramGameState extends State<AnagramGame> {
  final _random = Random();
  late String _answer;
  late List<String> _letters;

  /// Indices of the letters picked so far, in order.
  final List<int> _picked = [];
  int _score = 0;
  String? _solved;

  @override
  void initState() {
    super.initState();
    _newRound();
  }

  void _newRound() {
    _answer = _randomWord(_random);
    _letters = _answer.split('');
    do {
      _letters.shuffle(_random);
    } while (_letters.join() == _answer);
    _picked.clear();
    _solved = null;
  }

  String get _word => [for (final i in _picked) _letters[i]].join();

  void _pick(int i) {
    if (_solved != null || _picked.contains(i)) return;
    setState(() {
      _picked.add(i);
      // Any real word from the list that uses these letters counts.
      if (_picked.length == 5 && kFiveLetterWords.contains(_word)) {
        _score++;
        _solved = _word;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final wrong = _picked.length == 5 && _solved == null;
    return Column(
      children: [
        SoloHeader(
          message: _solved != null
              ? 'Correct!'
              : wrong
              ? 'Not quite. Clear and try again.'
              : 'Unscramble the word',
          score: '$_score pts',
          onRestart: () => setState(_newRound),
        ),
        const Spacer(),
        SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                  child: _Tile(
                    i < _word.length ? _word[i] : '',
                    fill: _solved != null ? _correct : AppTheme.panel,
                    border: wrong ? AppTheme.ctaFill : Colors.white24,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Row(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: SizedBox(
                  height: 62,
                  child: GestureDetector(
                    onTap: () => _pick(i),
                    child: Opacity(
                      opacity: _picked.contains(i) ? .25 : 1,
                      child: _Tile(
                        _letters[i],
                        fill: AppTheme.panelLight,
                        border: widget.accent,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const Spacer(),
        if (_solved != null)
          FilledButton(
            onPressed: () => setState(_newRound),
            child: const Text('NEXT WORD'),
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(_picked.clear),
                  child: const Text('CLEAR'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(_newRound),
                  child: const Text('SKIP'),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

// --- Hangman -------------------------------------------------------------

class HangmanGame extends StatefulWidget {
  final Color accent;
  const HangmanGame({super.key, required this.accent});

  @override
  State<HangmanGame> createState() => _HangmanGameState();
}

class _HangmanGameState extends State<HangmanGame> {
  static const _lives = 6;
  final _random = Random();
  late String _answer = _randomWord(_random);
  final Set<String> _guessed = {};
  int _wins = 0;

  int get _misses => _guessed.where((l) => !_answer.contains(l)).length;
  bool get _won => _answer.split('').every(_guessed.contains);
  bool get _lost => _misses >= _lives;

  void _next() => setState(() {
    if (!_won) _wins = 0;
    _answer = _randomWord(_random);
    _guessed.clear();
  });

  void _guess(String letter) {
    if (_won || _lost || _guessed.contains(letter)) return;
    setState(() {
      _guessed.add(letter);
      if (_won) _wins++;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(
        message: _won
            ? 'Saved!'
            : _lost
            ? 'The word was $_answer'
            : '${_lives - _misses} misses left',
        score: '$_wins in a row',
        onRestart: _next,
      ),
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: CustomPaint(
              painter: _GallowsPainter(_misses, widget.accent),
            ),
          ),
        ),
      ),
      SizedBox(
        height: 56,
        child: Row(
          children: [
            for (final letter in _answer.split(''))
              Expanded(
                child: _Tile(
                  _guessed.contains(letter) || _lost ? letter : '',
                  fill: AppTheme.panel,
                  border: Colors.white24,
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (_won || _lost)
        FilledButton(onPressed: _next, child: const Text('NEXT WORD'))
      else
        LetterKeyboard(
          onLetter: _guess,
          colourOf: (l) => !_guessed.contains(l)
              ? null
              : _answer.contains(l)
              ? _correct
              : _absent,
        ),
    ],
  );
}

class _GallowsPainter extends CustomPainter {
  final int misses;
  final Color accent;
  const _GallowsPainter(this.misses, this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 100;
    Paint stroke(Color colour) => Paint()
      ..color = colour
      ..strokeWidth = unit * 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final wood = stroke(AppTheme.offInk);
    final body = stroke(accent);
    void line(double ax, double ay, double bx, double by, Paint paint) =>
        canvas.drawLine(
          Offset(ax * unit, ay * unit),
          Offset(bx * unit, by * unit),
          paint,
        );

    line(15, 92, 65, 92, wood);
    line(25, 92, 25, 8, wood);
    line(25, 8, 65, 8, wood);
    line(65, 8, 65, 20, wood);
    if (misses > 0) {
      canvas.drawCircle(Offset(65 * unit, 29 * unit), 9 * unit, body);
    }
    if (misses > 1) line(65, 38, 65, 62, body);
    if (misses > 2) line(65, 44, 52, 54, body);
    if (misses > 3) line(65, 44, 78, 54, body);
    if (misses > 4) line(65, 62, 54, 78, body);
    if (misses > 5) line(65, 62, 76, 78, body);
  }

  @override
  bool shouldRepaint(_GallowsPainter old) => old.misses != misses;
}

// --- Crossword -----------------------------------------------------------

class CrosswordGame extends StatefulWidget {
  final Color accent;
  const CrosswordGame({super.key, required this.accent});

  @override
  State<CrosswordGame> createState() => _CrosswordGameState();
}

class _CrosswordGameState extends State<CrosswordGame> {
  int _puzzle = 0;
  int _wordIndex = 0;
  int _cursor = 0;
  final Map<int, String> _entries = {};

  List<CrosswordWord> get _words => kCrosswords[_puzzle];
  CrosswordWord get _word => _words[_wordIndex];

  /// Cell to the letter that belongs there.
  Map<int, String> get _solution => {
    for (final w in _words)
      for (var i = 0; i < w.answer.length; i++)
        w.cellAt(i, kCrosswordWidth): w.answer[i],
  };

  bool get _solved =>
      _solution.entries.every((e) => _entries[e.key] == e.value);

  void _next() => setState(() {
    _puzzle = (_puzzle + 1) % kCrosswords.length;
    _wordIndex = _cursor = 0;
    _entries.clear();
  });

  /// Selects a word through [cell]; tapping a crossing again switches.
  void _select(int cell) {
    final through = [
      for (var w = 0; w < _words.length; w++)
        for (var i = 0; i < _words[w].answer.length; i++)
          if (_words[w].cellAt(i, kCrosswordWidth) == cell) (w, i),
    ];
    if (through.isEmpty) return;
    final current = _word.cellAt(_cursor, kCrosswordWidth);
    final choice = through.firstWhere(
      (t) => cell == current ? t.$1 != _wordIndex : t.$1 == _wordIndex,
      orElse: () => through.first,
    );
    setState(() {
      _wordIndex = choice.$1;
      _cursor = choice.$2;
    });
  }

  void _type(String letter) => setState(() {
    _entries[_word.cellAt(_cursor, kCrosswordWidth)] = letter;
    if (_cursor < _word.answer.length - 1) _cursor++;
  });

  void _delete() => setState(() {
    final cell = _word.cellAt(_cursor, kCrosswordWidth);
    if (_entries.remove(cell) == null && _cursor > 0) {
      _cursor--;
      _entries.remove(_word.cellAt(_cursor, kCrosswordWidth));
    }
  });

  @override
  Widget build(BuildContext context) {
    final solution = _solution;
    final selected = {
      for (var i = 0; i < _word.answer.length; i++)
        _word.cellAt(i, kCrosswordWidth),
    };
    final cursor = _word.cellAt(_cursor, kCrosswordWidth);
    final full = solution.keys.every(_entries.containsKey);

    return Column(
      children: [
        SoloHeader(
          message: _solved
              ? 'Solved!'
              : full
              ? 'Something is not right yet'
              : '${_word.across ? "Across" : "Down"}: ${_word.clue}',
          score: '${_puzzle + 1}/${kCrosswords.length}',
          onRestart: () => setState(_entries.clear),
        ),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: kCrosswordWidth / kCrosswordHeight,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: kCrosswordWidth * kCrosswordHeight,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: kCrosswordWidth,
                ),
                itemBuilder: (_, cell) => !solution.containsKey(cell)
                    ? const SizedBox.shrink()
                    : GestureDetector(
                        onTap: () => _select(cell),
                        child: _Tile(
                          _entries[cell] ?? '',
                          fill: _solved
                              ? _correct
                              : cell == cursor
                              ? widget.accent.withValues(alpha: .5)
                              : selected.contains(cell)
                              ? AppTheme.panelLight
                              : AppTheme.panel,
                          border: selected.contains(cell)
                              ? widget.accent
                              : Colors.white24,
                        ),
                      ),
              ),
            ),
          ),
        ),
        if (_solved)
          FilledButton(onPressed: _next, child: const Text('NEXT PUZZLE'))
        else
          LetterKeyboard(
            onLetter: _type,
            onDelete: _delete,
            colourOf: (_) => null,
          ),
      ],
    );
  }
}
