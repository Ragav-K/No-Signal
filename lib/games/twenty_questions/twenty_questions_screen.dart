import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/vote_panel.dart';
import 'twenty_questions_controller.dart';
import 'twenty_questions_engine.dart';
import 'twenty_questions_state.dart';

/// 20 Questions: reveal -> asking -> result.
class TwentyQuestionsScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const TwentyQuestionsScreen({super.key, required this.args});

  @override
  State<TwentyQuestionsScreen> createState() => _TwentyQuestionsScreenState();
}

class _TwentyQuestionsScreenState extends State<TwentyQuestionsScreen> {
  late TwentyQuestionsController _game;
  bool _hasPeeked = false;
  bool _scoresApplied = false;

  /// Whether the knower is picking who guessed it. UI-only: the engine has no
  /// concept of a half-finished declaration.
  bool _choosingWinner = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  TwentyQuestionsController _newGame(int seed) {
    final game = TwentyQuestionsController(
      setup: GameSetup(
        players: widget.args.players,
        seed: seed,
        categoryId: widget.args.categoryId,
        difficulty: widget.args.difficulty,
      ),
    );
    game.addListener(_onGameChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    super.dispose();
  }

  void _onGameChanged() {
    if (!mounted) return;
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final finished = _game.phase == TwentyQuestionsPhase.result;

    return PopScope(
      canPop: finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('20 Questions'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: finished ? () => Navigator.pop(context) : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _buildPhase()),
      ),
    );
  }

  Widget _buildPhase() => switch (_game.phase) {
    TwentyQuestionsPhase.reveal => _buildReveal(),
    TwentyQuestionsPhase.asking => _buildAsking(),
    TwentyQuestionsPhase.result => _buildResult(),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal() {
    final knower = _game.playerById(_game.knowerId);

    // The one private moment in this game, so the handover gate earns its place
    // even though only one person ever looks.
    return PlayerRelay(
      player: knower,
      subtitle: 'Everyone else, look away — only ${knower.name} sees this.',
      builder: (context, knower) => _KnowerSetup(
        knowerName: knower.name,
        view: _game.viewFor(knower.id),
        onPeeked: () => setState(() => _hasPeeked = true),
        hasPeeked: _hasPeeked,
        onUseOwn: _promptForOwnSecret,
        onStart: () => _game.submit(const ConfirmSecret()),
      ),
    );
  }

  Future<void> _promptForOwnSecret() async {
    final controller = TextEditingController();
    final typed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Your own answer'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: TwentyQuestionsEngine.kMaxSecretLength,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'e.g. the hostel warden',
            helperText: 'Nobody else sees this until the end.',
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Use this'),
          ),
        ],
      ),
    );

    if (typed == null || !mounted) return;

    // The engine is the validator, not the text field. Blank and over-long
    // inputs bounce here exactly as they would from a remote client in Step 9.
    final ok = _game.submit(SetOwnSecret(typed));
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_game.lastRejection ?? 'That answer won\'t do')),
      );
    }
  }

  // ---------------------------------------------------------------- asking

  Widget _buildAsking() {
    final knower = _game.playerById(_game.knowerId);
    // A guesser's view: it has the counter and no secret, so this screen
    // physically cannot leak the answer while it's face-up on the table.
    final view = _game.viewFor(_game.guessers.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_choosingWinner) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: VotePanel(
          candidates: _game.guessers,
          title: 'Who got it first?',
          confirmLabel: 'They win the round',
          onSubmit: (winnerId) {
            setState(() => _choosingWinner = false);
            _game.submit(DeclareWinner(winnerId));
          },
        ),
      );
    }

    final low = view.questionsRemaining <= 5;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            '${knower.name} knows the answer',
            style: theme.textTheme.titleMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (view.isCustomSecret) ...[
            const SizedBox(height: 8),
            Chip(
              avatar: const Icon(Icons.edit_outlined, size: 16),
              label: Text('${knower.name} chose this one'),
              visualDensity: VisualDensity.compact,
            ),
          ],
          const SizedBox(height: 28),
          // Questions *remaining* rather than asked: the whole tension of this
          // game is the number running out, and a countdown says that where a
          // count-up doesn't.
          Text(
            '${view.questionsRemaining}',
            style: theme.textTheme.displayLarge?.copyWith(
              fontWeight: FontWeight.w900,
              height: 1,
              color: low ? scheme.error : scheme.onSurface,
            ),
          ),
          Text(
            view.questionsRemaining == 1 ? 'question left' : 'questions left',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: low ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${view.questionsAsked} of ${view.questionLimit} used',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: view.outOfQuestions
                ? null
                : () => _game.submit(const CountQuestion()),
            icon: const Icon(Icons.add),
            label: Text(
              view.outOfQuestions ? 'No questions left' : 'Count a question',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: view.questionsAsked == 0
                ? null
                : () => _game.submit(const UncountQuestion()),
            icon: const Icon(Icons.undo, size: 18),
            label: const Text('Miscounted'),
          ),
          const Spacer(),
          if (view.outOfQuestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'No questions left. Last guesses now.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.error,
                ),
              ),
            ),
          FilledButton(
            onPressed: () => setState(() => _choosingWinner = true),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Someone got it!'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _game.submit(const DeclareNobodyGuessed()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Nobody got it — reveal'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult() {
    final view = _game.viewFor(_game.guessers.first.id);
    final knower = _game.playerById(_game.knowerId);
    final winner = view.winnerId == null
        ? null
        : _game.playerById(view.winnerId!);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Icon(
            winner != null ? Icons.emoji_events_outlined : Icons.lock_outline,
            size: 64,
            color: winner != null ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            winner != null
                ? '${winner.name} got it!'
                : '${knower.name} held the line',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            winner != null
                ? 'After ${view.questionsAsked} of ${view.questionLimit} '
                      'questions.'
                : 'Nobody guessed it in ${view.questionLimit} questions.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text('The answer was', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Text(
                  view.revealedSecret!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (view.isCustomSecret) ...[
                  const SizedBox(height: 12),
                  Text(
                    '${knower.name} came up with that one',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Back to games'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _playAgain,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Play again'),
          ),
        ],
      ),
    );
  }

  void _playAgain() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    setState(() {
      _scoresApplied = false;
      _hasPeeked = false;
      _choosingWinner = false;
      _game = _newGame(DateTime.now().microsecondsSinceEpoch & 0x7fffffff);
    });
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abandon the round?'),
        content: const Text('Nobody gets points.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abandon'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.pop(context);
  }
}

/// The knower's private screen: see the word, optionally replace it, start.
class _KnowerSetup extends StatelessWidget {
  final String knowerName;
  final TwentyQuestionsView view;
  final VoidCallback onPeeked;
  final bool hasPeeked;
  final VoidCallback onUseOwn;
  final VoidCallback onStart;

  const _KnowerSetup({
    required this.knowerName,
    required this.view,
    required this.onPeeked,
    required this.hasPeeked,
    required this.onUseOwn,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            'You know. They guess.',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Center(
              child: HoldToReveal(
                hideFrom: HideFrom.everyoneElse,
                viewerName: knowerName,
                onRevealed: onPeeked,
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      view.isCustomSecret ? 'Your own answer' : 'Your answer',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      view.secret!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Answer only yes or no.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onUseOwn,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(
              view.isCustomSecret
                  ? 'Change my answer'
                  : 'Use my own answer instead',
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: hasPeeked ? onStart : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(hasPeeked ? 'Start the round' : 'Hold above to see'),
          ),
        ],
      ),
    );
  }
}
