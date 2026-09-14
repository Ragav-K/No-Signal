import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/pass_phone.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/round_timer.dart';
import 'scattergories_controller.dart';
import 'scattergories_state.dart';

/// Scattergories: writing -> reviewing -> writing (next round) -> ... -> done.
///
/// Each round is a private writing pass — [PassPhoneGate] hands the phone to
/// one player at a time, who fills their sheet and never sees anyone else's
/// until the whole round has gone in. That handoff, and the writing timer's
/// countdown, are pure I/O and live entirely here; the engine only ever
/// hears [SubmitAnswers] and [NextRound].
class ScattergoriesScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const ScattergoriesScreen({super.key, required this.args});

  @override
  State<ScattergoriesScreen> createState() => _ScattergoriesScreenState();
}

class _ScattergoriesScreenState extends State<ScattergoriesScreen> {
  late ScattergoriesController _game;

  /// Whether the pass-the-phone handoff for the current writer has been
  /// confirmed yet. Reset every time the writer changes.
  bool _gateCleared = false;

  List<TextEditingController> _fields = [];

  /// Which round numbers have already had their score handed to the
  /// session. Guards against re-applying a delta if this widget rebuilds
  /// after the round has already been scored — `roundScores` would otherwise
  /// be added to the running total twice.
  final Set<int> _scoredRounds = {};

  static const kWritingSeconds = 90;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
    _rebuildFields();
  }

  ScattergoriesController _newGame(int seed) {
    final game = ScattergoriesController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  void _rebuildFields() {
    for (final c in _fields) {
      c.dispose();
    }
    _fields = [
      for (var i = 0; i < _game.viewFor(_game.currentWriter).categories.length; i++)
        TextEditingController(),
    ];
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;

    if (_game.phase == ScattergoriesPhase.writing) {
      _gateCleared = false;
      _rebuildFields();
    }

    // A round has just finished being scored — this fires the instant the
    // last writer submits (phase flips to reviewing, possibly straight to
    // done for round 3). See ScattergoriesEngine.roundScores' doc comment
    // for why this happens per round rather than once at the very end.
    if (_game.phase != ScattergoriesPhase.writing &&
        _scoredRounds.add(_game.round)) {
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }

    setState(() {});
  }

  void _submitCurrent() {
    final writer = _game.currentWriter;
    final answers = [for (final c in _fields) c.text];
    _game.submitAnswers(writer, answers);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _game.phase == ScattergoriesPhase.done,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmQuit();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text('Scattergories — round ${_game.round}/3'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _game.phase == ScattergoriesPhase.done
              ? () => Navigator.pop(context)
              : _confirmQuit,
        ),
      ),
      body: SafeArea(child: _buildPhase()),
    ),
  );

  Widget _buildPhase() => switch (_game.phase) {
    ScattergoriesPhase.writing => _buildWriting(),
    ScattergoriesPhase.reviewing => _buildReviewing(),
    ScattergoriesPhase.done => _buildDone(),
  };

  Widget _buildWriting() {
    final writer = _game.playerById(_game.currentWriter);

    if (!_gateCleared) {
      return PassPhoneGate(
        toPlayerName: writer.name,
        subtitle:
            'Letter ${_game.viewFor(writer.id).letter}. '
            '$kWritingSeconds seconds once you start.',
        onReady: () => setState(() => _gateCleared = true),
      );
    }

    final view = _game.viewFor(writer.id);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Everything starts with',
                style: theme.textTheme.titleMedium,
              ),
              RoundTimer(
                duration: const Duration(seconds: kWritingSeconds),
                showControls: false,
                onComplete: _submitCurrent,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            view.letter,
            style: theme.textTheme.displayMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: view.categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, i) => TextField(
                controller: _fields[i],
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: view.categories[i],
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _submitCurrent,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              writer.id == _game.players.last.id
                  ? 'Submit — reveal the round'
                  : 'Submit — pass the phone',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewing() {
    // Any seat's view will do — everyone sees the same thing once the round
    // has finished writing.
    final view = _game.viewFor(_game.players.first.id);
    final answers = view.answers!;
    final theme = Theme.of(context);

    // Which normalised answers were matched (and so forfeited) in each
    // category, purely to decide what to strike through on screen. This
    // mirrors the engine's own scoring rule rather than re-deciding it.
    List<Set<String>> duplicatesPerCategory() {
      final result = <Set<String>>[];
      for (var c = 0; c < view.categories.length; c++) {
        final counts = <String, int>{};
        answers.forEach((_, sheet) {
          final raw = c < sheet.length ? sheet[c] : '';
          final n = raw.trim().toLowerCase();
          if (n.isEmpty) return;
          counts[n] = (counts[n] ?? 0) + 1;
        });
        result.add({
          for (final e in counts.entries)
            if (e.value > 1) e.key,
        });
      }
      return result;
    }

    final duplicates = duplicatesPerCategory();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Round ${view.round} — letter ${view.letter}',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          for (var c = 0; c < view.categories.length; c++) ...[
            Text(view.categories[c], style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            for (final id in _game.players.map((p) => p.id))
              if (answers.containsKey(id))
                _AnswerRow(
                  name: _game.playerById(id).name,
                  answer: c < answers[id]!.length ? answers[id]![c] : '',
                  struckThrough:
                      c < answers[id]!.length &&
                      duplicates[c].contains(
                        answers[id]![c].trim().toLowerCase(),
                      ),
                ),
            const SizedBox(height: 14),
          ],
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.lastRoundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _game.nextRound(),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              view.round >= view.totalRounds
                  ? 'See final scores'
                  : 'Start round ${view.round + 1}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDone() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(
            'Final scores',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          RoundScores(
            scores: view.scores,
            nameOf: (id) => _game.playerById(id).name,
            emptyLabel: 'Nobody scored a single point. Rough game.',
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quit the game?'),
        content: const Text(
          'The match ends now. Points from finished rounds are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quit'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.pop(context);
  }
}

/// One player's answer for one category, struck through if it matched
/// someone else's and so scored nobody.
class _AnswerRow extends StatelessWidget {
  final String name;
  final String answer;
  final bool struckThrough;

  const _AnswerRow({
    required this.name,
    required this.answer,
    required this.struckThrough,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blank = answer.trim().isEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              name,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              blank ? '—' : answer,
              style: theme.textTheme.bodyLarge?.copyWith(
                decoration: struckThrough ? TextDecoration.lineThrough : null,
                color: blank || struckThrough
                    ? theme.colorScheme.onSurfaceVariant
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
