import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/question_counter.dart';
import 'who_am_i_controller.dart';
import 'who_am_i_state.dart';

/// Who Am I?: reveal -> asking -> result.
///
/// The first game to use [HideFrom.chosenPlayer], and the first with no
/// pass-the-phone loop at all. Everyone except the guesser looks at the same
/// screen together while the guesser looks away — passing it round would be
/// pointless busywork when the whole group shares the same secret.
class WhoAmIScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const WhoAmIScreen({super.key, required this.args});

  @override
  State<WhoAmIScreen> createState() => _WhoAmIScreenState();
}

class _WhoAmIScreenState extends State<WhoAmIScreen> {
  late WhoAmIController _game;
  bool _hasPeeked = false;
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  WhoAmIController _newGame(int seed) {
    final game = WhoAmIController(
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
    final finished = _game.phase == WhoAmIPhase.result;

    return PopScope(
      canPop: finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Who Am I?'),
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
    WhoAmIPhase.reveal => _buildReveal(),
    WhoAmIPhase.asking => _buildAsking(),
    WhoAmIPhase.result => _buildResult(),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal() {
    final guesser = _game.playerById(_game.guesserId);
    // Read the round through a player who is *allowed* to see the secret.
    // Asking for the guesser's view here would correctly return null — the
    // filtering is real, not cosmetic.
    final view = _game.viewFor(_game.aKnowerId);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  '${guesser.name} is guessing',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${guesser.name}, look away. Everyone else, come closer.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Center(
              child: HoldToReveal(
                // The other branch of the flag, exercised for the first time:
                // one named player is kept out, everybody else may look.
                hideFrom: HideFrom.chosenPlayer,
                viewerName: guesser.name,
                onRevealed: () => setState(() => _hasPeeked = true),
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${guesser.name} is…',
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
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _hasPeeked
                ? () => _game.submit(const ConfirmSecretSeen())
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              _hasPeeked ? "We've all seen it — start" : 'Hold above to see',
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- asking

  Widget _buildAsking() {
    final guesser = _game.playerById(_game.guesserId);
    // Safe to use the guesser's own view: it contains the counter and no secret.
    final view = _game.viewFor(_game.guesserId);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            '${guesser.name} is asking',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          // The tally is the whole of the app's job here. The group answers
          // out loud and decides what counts — see the engine's note on why
          // adjudicating would make this worse, not better.
          QuestionCounter(current: view.questionsAsked, noun: 'Question'),
          const SizedBox(height: 32),
          Text(
            '${view.questionsAsked}',
            style: theme.textTheme.displayLarge?.copyWith(
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          Text(
            view.questionsAsked == 1 ? 'question asked' : 'questions asked',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: () => _game.submit(const CountQuestion()),
            icon: const Icon(Icons.add),
            label: const Text('Count a question'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            // Miscounts happen and the number is social currency
            // ("you've had fifteen already"), so it has to be correctable.
            onPressed: view.questionsAsked == 0
                ? null
                : () => _game.submit(const UncountQuestion()),
            icon: const Icon(Icons.undo, size: 18),
            label: const Text('Miscounted'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => _game.submit(const FinishRound(guesserWon: true)),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: theme.colorScheme.primary,
            ),
            child: Text('${guesser.name} got it!'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _game.submit(const FinishRound(guesserWon: false)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Give up — reveal the answer'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult() {
    final view = _game.viewFor(_game.guesserId);
    final guesser = _game.playerById(_game.guesserId);
    final won = view.guesserWon!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Icon(
            won ? Icons.emoji_events_outlined : Icons.help_outline,
            size: 64,
            color: won ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            won ? '${guesser.name} got it!' : '${guesser.name} gave up',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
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
                const SizedBox(height: 16),
                Text(
                  view.questionsAsked == 1
                      ? 'after 1 question'
                      : 'after ${view.questionsAsked} questions',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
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
