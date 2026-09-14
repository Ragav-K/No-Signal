import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/arcade_game_chrome.dart';
import '../../shell/widgets/rolling_die.dart';
import '../../shell/widgets/round_scores.dart';
import 'yahtzee_controller.dart';
import 'yahtzee_state.dart';

/// Yahtzee on one phone.
///
/// No handover gate — a scorecard is face up on the table for everyone to
/// see, that's the whole appeal of the game. The phone sits in the middle
/// and whoever's turn it is reaches for it, same as Ludo.
class YahtzeeScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const YahtzeeScreen({super.key, required this.args});

  @override
  State<YahtzeeScreen> createState() => _YahtzeeScreenState();
}

class _YahtzeeScreenState extends State<YahtzeeScreen> {
  late YahtzeeController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = YahtzeeController(
      setup: GameSetup(players: widget.args.players, seed: widget.args.seed),
    );
    _game.addListener(_onGameChanged);
  }

  @override
  void dispose() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    super.dispose();
  }

  void _onGameChanged() {
    if (!mounted) return;
    if (_game.isFinished && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _submit(YahtzeeMove move) {
    final ok = _game.submit(move);
    _notice = ok ? null : _game.lastRejection;
    if (!ok) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final current = _game.currentPlayer;
    final view = _game.viewFor(current);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: ArcadeGameScaffold(
        title: 'Yahtzee',
        onClose: _game.isFinished ? () => Navigator.pop(context) : _confirmQuit,
        child: _game.isFinished
            ? _ResultsView(
                scores: _game.roundScores,
                nameOf: (id) => _game.playerById(id).name,
                onDone: () => Navigator.pop(context),
              )
            : _TurnView(
                view: view,
                currentPlayer: current,
                nameOf: (id) => _game.playerById(id).name,
                notice: _notice,
                onRoll: (held) => _submit(YahtzeeRollDice(current, held)),
                onChoose: (category) =>
                    _submit(YahtzeeChooseCategory(current, category)),
              ),
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the game?'),
        content: const Text('The scorecard is lost and nobody scores.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }
}

/// One player's turn: the dice, the roll button, and their scorecard.
class _TurnView extends StatefulWidget {
  final YahtzeeView view;
  final PlayerId currentPlayer;
  final String Function(PlayerId) nameOf;
  final String? notice;
  final void Function(Set<int> held) onRoll;
  final void Function(YahtzeeCategory category) onChoose;

  const _TurnView({
    required this.view,
    required this.currentPlayer,
    required this.nameOf,
    required this.notice,
    required this.onRoll,
    required this.onChoose,
  });

  @override
  State<_TurnView> createState() => _TurnViewState();
}

class _TurnViewState extends State<_TurnView> {
  /// Dice the player has tapped to keep, ahead of the next roll.
  final Set<int> _pendingHold = {};

  /// Which dice were held *for the roll that just happened* — captured the
  /// instant [onRoll] fires, before the engine's answer comes back. A held
  /// die's value never changes, so without this a coincidental reroll onto
  /// the same face would look identical to a kept die — and worse, a held
  /// die must never spin at all, even if the tumble would have landed on
  /// its own already-showing number.
  Set<int> _heldForLastRoll = {};

  @override
  void didUpdateWidget(_TurnView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A fresh turn (rollsUsed reset to 0) starts with nothing pre-held.
    if (widget.view.rollsUsed == 0 && oldWidget.view.rollsUsed != 0) {
      _pendingHold.clear();
      _heldForLastRoll.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final view = widget.view;
    final hasRolled = view.rollsUsed > 0;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  "${widget.nameOf(widget.currentPlayer)}'s turn",
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text(
                'Roll ${view.rollsUsed}/$kMaxRolls',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (widget.notice != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              widget.notice!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < kDiceCount; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _Die(
                    value: view.dice[i],
                    held: hasRolled && _pendingHold.contains(i),
                    enabled: hasRolled && view.yourTurn,
                    // A die held going into this roll keeps a fixed
                    // signature ('held-i') that never changes, so it never
                    // spins — it wasn't rerolled, the engine just carried
                    // its value forward. Everything else gets a signature
                    // keyed on rollsUsed, which is new every real roll.
                    rollSignature: _heldForLastRoll.contains(i)
                        ? 'held-$i'
                        : 'r${view.rollsUsed}-$i',
                    onTap: () {
                      setState(() {
                        if (_pendingHold.contains(i)) {
                          _pendingHold.remove(i);
                        } else {
                          _pendingHold.add(i);
                        }
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: FilledButton(
            onPressed: view.yourTurn && _canRoll(view)
                ? () {
                    final held = hasRolled ? _pendingHold : <int>{};
                    _heldForLastRoll = Set.of(held);
                    widget.onRoll(held);
                  }
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(hasRolled ? 'Roll unheld dice' : 'Roll'),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _Scorecard(
            view: view,
            currentPlayer: widget.currentPlayer,
            nameOf: widget.nameOf,
            canChoose: view.yourTurn && hasRolled,
            onChoose: widget.onChoose,
          ),
        ),
      ],
    );
  }

  bool _canRoll(YahtzeeView view) {
    if (view.rollsUsed >= kMaxRolls) return false;
    // Once you've rolled, holding all five leaves nothing to re-roll.
    if (view.rollsUsed > 0 && _pendingHold.length == kDiceCount) return false;
    return true;
  }
}

class _Die extends StatelessWidget {
  final int value;
  final bool held;
  final bool enabled;
  final Object? rollSignature;
  final VoidCallback onTap;

  const _Die({
    required this.value,
    required this.held,
    required this.enabled,
    required this.rollSignature,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: RollingDie(
        value: value,
        rollSignature: rollSignature,
        faceColor: held
            ? theme.colorScheme.primary
            : theme.colorScheme.surfaceContainerHigh,
        pipColor: held
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface,
        borderColor: held
            ? theme.colorScheme.primary
            : theme.colorScheme.outlineVariant,
        borderWidth: 2,
      ),
    );
  }
}

/// Every player's scorecard, the current player's expanded with tap targets.
class _Scorecard extends StatelessWidget {
  final YahtzeeView view;
  final PlayerId currentPlayer;
  final String Function(PlayerId) nameOf;
  final bool canChoose;
  final void Function(YahtzeeCategory) onChoose;

  const _Scorecard({
    required this.view,
    required this.currentPlayer,
    required this.nameOf,
    required this.canChoose,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = view.scorecards[currentPlayer]!;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      children: [
        for (final category in YahtzeeCategory.values)
          _CategoryRow(
            category: category,
            score: card.scoreOf(category),
            preview: canChoose && !card.isFilled(category)
                ? YahtzeeState.scoreFor(category, view.dice)
                : null,
            onTap: canChoose && !card.isFilled(category)
                ? () => onChoose(category)
                : null,
          ),
        const Divider(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('Totals', style: theme.textTheme.titleMedium),
        ),
        for (final id in view.playerOrder)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    nameOf(id),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: id == currentPlayer
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                ),
                Text(
                  '${view.scorecards[id]!.total}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final YahtzeeCategory category;
  final int? score;
  final int? preview;
  final VoidCallback? onTap;

  const _CategoryRow({
    required this.category,
    required this.score,
    required this.preview,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filled = score != null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                category.label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: filled
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            Text(
              filled
                  ? '$score'
                  : preview != null
                  ? '$preview'
                  : '—',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: filled ? FontWeight.w600 : FontWeight.normal,
                color: filled
                    ? theme.colorScheme.onSurfaceVariant
                    : (preview != null
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outline),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultsView extends StatelessWidget {
  final Map<PlayerId, int> scores;
  final String Function(PlayerId) nameOf;
  final VoidCallback onDone;

  const _ResultsView({
    required this.scores,
    required this.nameOf,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Final scores', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            RoundScores(scores: scores, nameOf: nameOf),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onDone,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
