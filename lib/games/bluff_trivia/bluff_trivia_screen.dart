import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'bluff_trivia_controller.dart';
import 'bluff_trivia_state.dart';

/// Bluff Trivia, end to end: submitting -> voting -> reveal, repeated for
/// several questions.
///
/// Every branch below reads a [BluffTriviaView] obtained from the
/// controller. The raw [BluffTriviaState] is not reachable from this file —
/// not by convention, but because the controller doesn't expose it.
class BluffTriviaScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const BluffTriviaScreen({super.key, required this.args});

  @override
  State<BluffTriviaScreen> createState() => _BluffTriviaScreenState();
}

class _BluffTriviaScreenState extends State<BluffTriviaScreen> {
  late BluffTriviaController _game;
  final _textController = TextEditingController();
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  BluffTriviaController _newGame(int seed) {
    final game = BluffTriviaController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    // Fold the match's points into the session exactly once, on the very
    // last question's reveal.
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final matchOver = _game.isComplete;

    return PopScope(
      // Backing out mid-match would strand the group, so make it deliberate.
      canPop: matchOver,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bluff Trivia'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: matchOver ? () => Navigator.pop(context) : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _buildPhase()),
      ),
    );
  }

  Widget _buildPhase() {
    if (_game.isComplete) return _buildMatchEnd();
    return switch (_game.phase) {
      BluffTriviaPhase.submitting => _buildSubmitting(),
      BluffTriviaPhase.voting => _buildVoting(),
      BluffTriviaPhase.reveal => _buildReveal(),
    };
  }

  // ------------------------------------------------------------ submitting

  Widget _buildSubmitting() {
    final nextId = _game.nextToSubmit;
    if (nextId == null) return const SizedBox.shrink();

    final player = _game.playerById(nextId);
    final view = _game.viewFor(nextId);

    return PlayerRelay(
      player: player,
      subtitle:
          '${view.submittedCount} of ${view.totalPlayers} have answered. '
          'Nobody sees your answer until everyone has voted.',
      builder: (context, player) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Question ${view.round + 1} of ${view.totalRounds}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  view.question,
                  style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nobody in this room is likely to actually know this. Write '
                'the most convincing fake answer you can — you score points '
                'for every player you fool.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _textController,
                autofocus: true,
                maxLines: 2,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Your fake answer',
                  border: OutlineInputBorder(),
                  helperText: 'Short and confident beats long and vague.',
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => _submitFake(nextId),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: const Text('Lock it in — pass on'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _submitFake(PlayerId playerId) {
    final ok = _game.submit(
      SubmitFakeAnswer(playerId: playerId, fakeAnswer: _textController.text),
    );
    if (ok) {
      _textController.clear();
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_game.lastRejection ?? 'Try again')),
      );
    }
  }

  // ---------------------------------------------------------------- voting

  Widget _buildVoting() {
    final voterId = _game.nextToVote;
    if (voterId == null) return const SizedBox.shrink();

    final voter = _game.playerById(voterId);
    final view = _game.viewFor(voterId);
    final ballot = view.ballot!;

    return PlayerRelay(
      player: voter,
      subtitle:
          '${view.votedCount} of ${view.totalPlayers} have voted. '
          'Votes stay secret until everyone is done.',
      builder: (context, voter) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                view.question,
                style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
              ),
              const SizedBox(height: 8),
              Text(
                'Which of these is the real answer?',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.separated(
                  itemCount: ballot.length,
                  separatorBuilder: (context, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final text = ballot[i];
                    // A voter's own fake is still on the ballot — it has to
                    // be, or its absence would give it away — but the engine
                    // rejects a vote for it, so the button is disabled here
                    // rather than let the tap round-trip into a rejection.
                    final isOwn = view.yourFakeAnswer == text;
                    return OutlinedButton(
                      onPressed: isOwn
                          ? null
                          : () => _game.submit(
                              CastVote(playerId: voter.id, chosenAnswer: text),
                            ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
                      child: Text(
                        isOwn ? '$text (yours)' : text,
                        textAlign: TextAlign.left,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --------------------------------------------------------------- reveal

  Widget _buildReveal() {
    // Everyone sees the same thing now, so any viewer will do.
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final authors = view.authors!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(Icons.quiz_outlined, size: 56, color: scheme.primary),
          const SizedBox(height: 12),
          Text(
            view.question,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'The real answer',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  view.realAnswer!,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Who wrote what', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final entry in authors.entries)
            _BallotResultRow(
              text: entry.key,
              authorName: entry.value == null
                  ? null
                  : _game.playerById(entry.value!).name,
              isReal: entry.key == view.realAnswer,
              voters: view.votes!.entries
                  .where((e) => e.value == entry.key)
                  .map((e) => _game.playerById(e.key).name)
                  .toList(),
            ),
          const SizedBox(height: 20),
          Text('Points this question', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.questionScores!,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 16),
          Text('Running total', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.totalScores!,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => _game.submit(const AdvanceQuestion()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              _game.round + 1 >= _game.totalRounds
                  ? 'See final scores'
                  : 'Next question',
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ match end

  Widget _buildMatchEnd() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(Icons.emoji_events_outlined, size: 64, color: scheme.primary),
          const SizedBox(height: 16),
          Text(
            'Final scores',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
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
        title: const Text('Abandon the match?'),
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

class _BallotResultRow extends StatelessWidget {
  final String text;
  final String? authorName;
  final bool isReal;
  final List<String> voters;

  const _BallotResultRow({
    required this.text,
    required this.authorName,
    required this.isReal,
    required this.voters,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isReal ? scheme.primaryContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: isReal ? scheme.onPrimaryContainer : null,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isReal ? 'The real answer' : 'Written by $authorName',
            style: theme.textTheme.labelMedium?.copyWith(
              color: isReal ? scheme.onPrimaryContainer : scheme.primary,
            ),
          ),
          if (voters.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Voted by: ${voters.join(', ')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: isReal
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
