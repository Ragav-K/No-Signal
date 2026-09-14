import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_timer.dart';
import '../../shell/widgets/turn_order_list.dart';
import '../../shell/widgets/vote_panel.dart';
import 'spyfall_controller.dart';
import 'spyfall_state.dart';

/// Spyfall: reveal -> question -> vote -> (spy's guess) -> result.
class SpyfallScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const SpyfallScreen({super.key, required this.args});

  @override
  State<SpyfallScreen> createState() => _SpyfallScreenState();
}

class _SpyfallScreenState extends State<SpyfallScreen> {
  late SpyfallController _game;
  bool _hasPeeked = false;
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  SpyfallController _newGame(int seed) {
    final game = SpyfallController(
      setup: GameSetup(
        players: widget.args.players,
        seed: seed,
        categoryId: widget.args.categoryId,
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
    final finished = _game.phase == SpyfallPhase.result;

    return PopScope(
      canPop: finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Spyfall'),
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
    SpyfallPhase.reveal => _buildReveal(),
    SpyfallPhase.question => _buildQuestion(),
    SpyfallPhase.vote => _buildVote(),
    SpyfallPhase.spyGuess => _buildSpyGuess(),
    SpyfallPhase.result => _buildResult(),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal() {
    final nextId = _game.nextToReveal;
    if (nextId == null) return const SizedBox.shrink();

    final player = _game.playerById(nextId);
    final view = _game.viewFor(nextId);

    return PlayerRelay(
      player: player,
      subtitle:
          '${view.revealedCount} of ${view.totalPlayers} have seen their card.',
      builder: (context, player) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: HoldToReveal(
                  hideFrom: HideFrom.everyoneElse,
                  viewerName: player.name,
                  onRevealed: () => setState(() => _hasPeeked = true),
                  builder: (context) => _RevealCard(view: view),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _hasPeeked
                  ? () {
                      setState(() => _hasPeeked = false);
                      _game.submit(MarkRevealed(player.id));
                    }
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: Text(
                _hasPeeked ? 'Got it — pass on' : 'Hold above to see',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------- question

  Widget _buildQuestion() {
    final view = _game.viewFor(_game.players.first.id);
    final names = view.questionOrder
        .map((id) => _game.playerById(id).name)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Question each other',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Ask anyone about the place. Do not say its name. Whoever you ask, asks next.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          TurnOrderList(names: names, activeIndex: 0, leadLabel: 'Asks first'),
          const SizedBox(height: 20),
          Center(
            child: RoundTimer(
              duration: const Duration(minutes: 6),
              autoStart: true,
            ),
          ),
          const SizedBox(height: 20),
          _LocationBoard(locations: view.locationBoard),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => _game.submit(const StartVoting()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Accuse someone'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ vote

  Widget _buildVote() {
    final voterId = _game.nextToVote;
    if (voterId == null) return const SizedBox.shrink();

    final voter = _game.playerById(voterId);
    final view = _game.viewFor(voterId);

    return PlayerRelay(
      player: voter,
      subtitle:
          '${view.votesCast} of ${view.totalPlayers} have voted. '
          'Votes stay secret until everyone is done.',
      builder: (context, voter) => Padding(
        padding: const EdgeInsets.all(20),
        child: VotePanel(
          candidates: _game.players,
          excluding: voter.id,
          title: 'Who is the spy?',
          onSubmit: (accusedId) =>
              _game.submit(CastVote(voterId: voter.id, accusedId: accusedId)),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- spyGuess

  Widget _buildSpyGuess() {
    final spy = _game.playerById(_game.caughtSpyId);
    final view = _game.viewFor(spy.id);

    // No secrecy needed here — the table just voted this person out, so
    // everyone already knows who they are. The tension is public.
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(
            'Caught!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            '${spy.name} was the spy. One guess at the location to steal it '
            'back.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              children: [
                for (final location in view.locationBoard)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: () => _game.submit(SubmitSpyGuess(location)),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: Text(location),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final spy = _game.playerById(view.spyId!);
    final spyWon = view.spyWins!;
    final votedOut = view.votedOut == null
        ? null
        : _game.playerById(view.votedOut!);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(
            spyWon ? Icons.visibility_off_outlined : Icons.groups_outlined,
            size: 64,
            color: spyWon ? scheme.error : scheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            spyWon ? 'The spy wins' : 'The table wins',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _resultBlurb(view, spy.name, votedOut?.name),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          _ResultCard(
            children: [
              _ResultRow(label: 'The spy was', value: spy.name),
              _ResultRow(
                label: 'The location was',
                value: view.actualLocation!,
              ),
              if (view.spyGuess != null)
                _ResultRow(label: 'The spy guessed', value: view.spyGuess!),
            ],
          ),
          const SizedBox(height: 16),
          Text('Votes', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _Tally(
            tally: view.voteTally!,
            nameOf: (id) => _game.playerById(id).name,
            highlightId: view.spyId!,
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

  String _resultBlurb(SpyfallView view, String spyName, String? votedOutName) {
    if (!view.spyWasVotedOut!) {
      return votedOutName == null
          ? 'The vote was tied, so nobody was thrown out.'
          : '$votedOutName was thrown out, but $spyName was the spy.';
    }
    return view.spyGuess == view.actualLocation
        ? '$spyName was caught, then named the location anyway.'
        : '$spyName was caught and guessed wrong.';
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

/// What a player sees behind the hold-to-reveal panel.
///
/// The spy branch shows nothing to memorise — that emptiness is the game.
class _RevealCard extends StatelessWidget {
  final SpyfallView view;
  const _RevealCard({required this.view});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (view.youAreTheSpy) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.visibility_off, size: 40, color: scheme.error),
          const SizedBox(height: 12),
          Text(
            'YOU ARE THE SPY',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: scheme.error,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'You do not know the place. Ask questions like you belong there, and find out where it is.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Location', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Text(
          view.yourLocation!,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 20),
        Text('Your role', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Text(
          view.yourRole!,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(color: scheme.primary),
        ),
      ],
    );
  }
}

/// The list of possible locations, visible to the whole table all round.
class _LocationBoard extends StatelessWidget {
  final List<String> locations;
  const _LocationBoard({required this.locations});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Possible locations', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Everyone can see this list, spy included.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final l in locations)
                Chip(
                  label: Text(l),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: scheme.outlineVariant),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final List<Widget> children;
  const _ResultCard({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(children: children),
  );
}

class _ResultRow extends StatelessWidget {
  final String label;
  final String value;
  const _ResultRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tally extends StatelessWidget {
  final Map<PlayerId, int> tally;
  final String Function(PlayerId) nameOf;
  final PlayerId highlightId;

  const _Tally({
    required this.tally,
    required this.nameOf,
    required this.highlightId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = tally.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      children: [
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                if (e.key == highlightId)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: theme.colorScheme.error,
                    ),
                  ),
                Expanded(
                  child: Text(
                    nameOf(e.key),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: e.key == highlightId
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
                Text('${e.value}', style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
      ],
    );
  }
}
