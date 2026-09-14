import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'two_truths_and_a_lie_controller.dart';
import 'two_truths_and_a_lie_state.dart';

/// Two Truths and a Lie, one turn at a time: authoring -> voting -> reveal,
/// repeated once per player, then final scores.
///
/// Voting design choice: rather than a shared "everyone taps at once" screen
/// (which a passed phone can't verify — anyone could tap for anyone), voting
/// reuses the same [PlayerRelay] handover as authoring. Each remaining
/// player is handed the phone in turn, sees the three statements, taps their
/// guess privately, and passes it on. This is what lets the engine track
/// individual per-voter correctness and award points precisely.
class TwoTruthsAndALieScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const TwoTruthsAndALieScreen({super.key, required this.args});

  @override
  State<TwoTruthsAndALieScreen> createState() =>
      _TwoTruthsAndALieScreenState();
}

class _TwoTruthsAndALieScreenState extends State<TwoTruthsAndALieScreen> {
  late TwoTruthsAndALieController _game;
  bool _scoresApplied = false;

  final _statementControllers = List.generate(
    3,
    (_) => TextEditingController(),
  );
  int? _lieChoice;

  @override
  void initState() {
    super.initState();
    _game = TwoTruthsAndALieController(
      setup: GameSetup(players: widget.args.players, seed: widget.args.seed),
    );
    _game.addListener(_onGameChanged);
  }

  @override
  void dispose() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    for (final c in _statementControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _onGameChanged() {
    if (!mounted) return;

    // Fold the running total into the session exactly once, when the last
    // turn's reveal lands.
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Backing out mid-game would strand the group, so make it deliberate.
      canPop: _game.isComplete,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Two Truths and a Lie'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isComplete
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _buildPhase()),
      ),
    );
  }

  Widget _buildPhase() => switch (_game.phase) {
    TwoTruthsPhase.authoring => _buildAuthoring(),
    TwoTruthsPhase.voting => _buildVoting(),
    TwoTruthsPhase.reveal => _buildReveal(),
  };

  // ------------------------------------------------------------- authoring

  Widget _buildAuthoring() {
    final author = _game.playerById(_game.authorId);

    return PlayerRelay(
      player: author,
      subtitle: 'Write two true statements about yourself and one lie.',
      builder: (context, author) {
        final theme = Theme.of(context);
        final canSubmit =
            _lieChoice != null &&
            _statementControllers.every((c) => c.text.trim().isNotEmpty);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Nobody else should see this screen.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              for (var i = 0; i < 3; i++) ...[
                TextField(
                  controller: _statementControllers[i],
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Statement ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              Text('Which one is the lie?', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              for (var i = 0; i < 3; i++) ...[
                _LieChoiceTile(
                  label: 'Statement ${i + 1} is the lie',
                  selected: _lieChoice == i,
                  onTap: () => setState(() => _lieChoice = i),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: canSubmit ? _submitStatements : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: const Text('Done — show the group'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _submitStatements() {
    final ok = _game.submit(
      SubmitStatements(
        playerId: _game.authorId,
        threeStatements: [
          for (final c in _statementControllers) c.text,
        ],
        lieIndex: _lieChoice!,
      ),
    );
    if (ok) {
      for (final c in _statementControllers) {
        c.clear();
      }
      setState(() => _lieChoice = null);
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
    final author = _game.playerById(_game.authorId);
    final view = _game.viewFor(voterId);
    final statements = view.statements!;

    return PlayerRelay(
      player: voter,
      subtitle:
          '${view.votesCast} of ${view.totalVoters} have guessed. '
          'Guesses stay secret until everyone is done.',
      builder: (context, voter) {
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${author.name} says...',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Which one is the lie?',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.separated(
                  itemCount: statements.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _StatementTile(
                    text: statements[i],
                    onTap: () => _game.submit(
                      CastVote(playerId: voter.id, guessedLieIndex: i),
                    ),
                  ),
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
    final view = _game.viewFor(_game.authorId);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final author = _game.playerById(_game.authorId);
    final statements = view.statements!;
    final lieIndex = view.lieIndex!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(Icons.theater_comedy_outlined, size: 64, color: scheme.primary),
          const SizedBox(height: 16),
          Text(
            '${author.name}\'s lie',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < statements.length; i++) ...[
            _RevealTile(text: statements[i], isLie: i == lieIndex),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 16),
          Text(
            '${view.correctCount} guessed right, '
            '${view.foolCount} got fooled.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text('Total scores', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.totalScores!,
            nameOf: (id) => _game.playerById(id).name,
            emptyLabel: 'Nobody has scored yet.',
          ),
          const SizedBox(height: 28),
          if (view.gameOver!) ...[
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Done'),
            ),
          ] else ...[
            FilledButton(
              onPressed: () => _game.submit(const AdvanceTurn()),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Next player'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abandon the game?'),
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

class _LieChoiceTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LieChoiceTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatementTile extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _StatementTile({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
    );
  }
}

class _RevealTile extends StatelessWidget {
  final String text;
  final bool isLie;

  const _RevealTile({required this.text, required this.isLie});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isLie ? scheme.errorContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            isLie ? Icons.close : Icons.check,
            color: isLie ? scheme.error : scheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: isLie ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
