import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/vote_panel.dart';
import 'werewolf_controller.dart';
import 'werewolf_state.dart';

/// Werewolf: reveal -> night (wolves, seer, doctor) -> day -> repeat.
///
/// The phone is the narrator. It knows every role, wakes each night power in
/// turn, and announces the morning — which is the job a human moderator would
/// otherwise do badly while also wanting to play.
class WerewolfScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const WerewolfScreen({super.key, required this.args});

  @override
  State<WerewolfScreen> createState() => _WerewolfScreenState();
}

class _WerewolfScreenState extends State<WerewolfScreen> {
  late WerewolfController _game;
  bool _hasPeeked = false;
  bool _scoresApplied = false;

  /// Whether the seer has looked at the answer they just uncovered. UI-only.
  PlayerId? _seerJustInspected;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  WerewolfController _newGame(int seed) {
    final game = WerewolfController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final over = _game.phase == WerewolfPhase.gameOver;

    return PopScope(
      canPop: over,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(over ? 'Werewolf' : 'Night ${_game.nightNumber}'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: over ? () => Navigator.pop(context) : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _buildPhase()),
      ),
    );
  }

  Widget _buildPhase() => switch (_game.phase) {
    WerewolfPhase.reveal => _buildReveal(),
    WerewolfPhase.nightWolves => _buildWolves(),
    WerewolfPhase.nightSeer => _buildSeer(),
    WerewolfPhase.nightDoctor => _buildDoctor(),
    WerewolfPhase.dayAnnounce => _buildAnnounce(),
    WerewolfPhase.dayVote => _buildVote(),
    WerewolfPhase.dayResult => _buildLynchResult(),
    WerewolfPhase.gameOver => _buildGameOver(),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal() {
    final nextId = _game.nextToReveal;
    if (nextId == null) return const SizedBox.shrink();

    final player = _game.playerById(nextId);
    final view = _game.viewFor(nextId);

    return PlayerRelay(
      player: player,
      subtitle: '${view.wolfCount} wolves among ${view.totalPlayers}.',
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
                  builder: (context) => _RoleCard(
                    view: view,
                    nameOf: (id) => _game.playerById(id).name,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _hasPeeked
                  ? () {
                      setState(() => _hasPeeked = false);
                      _game.submit(MarkRoleSeen(player.id));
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

  // ----------------------------------------------------------- night wolves

  Widget _buildWolves() {
    final wolfId = _game.nextWolfToChoose;
    if (wolfId == null) return const SizedBox.shrink();

    final wolf = _game.playerById(wolfId);

    return PlayerRelay(
      player: wolf,
      subtitle: 'Wolves only. Everyone else, eyes shut.',
      builder: (context, wolf) => Padding(
        padding: const EdgeInsets.all(20),
        child: VotePanel(
          // Wolves can't be eaten, so they aren't on the menu at all.
          candidates: _game.livingPrey,
          title: 'Who do the wolves take?',
          confirmLabel: 'Take them',
          onSubmit: (targetId) =>
              _game.submit(WolfNominate(wolfId: wolf.id, targetId: targetId)),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- night seer

  Widget _buildSeer() {
    final seer = _game.playerById(_game.seerId!);
    final view = _game.viewFor(seer.id);

    return PlayerRelay(
      player: seer,
      subtitle: 'The seer wakes.',
      builder: (context, seer) {
        // Once they've inspected, show the answer behind a hold — the phone is
        // still in a room full of people.
        if (_seerJustInspected != null) {
          final target = _game.playerById(_seerJustInspected!);
          final isWolf = view.yourFindings![target.id]!;

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: HoldToReveal(
                      hideFrom: HideFrom.everyoneElse,
                      viewerName: seer.name,
                      builder: (context) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            target.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isWolf ? 'IS A WEREWOLF' : 'is not a werewolf',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: isWolf
                                      ? Theme.of(context).colorScheme.error
                                      : Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() => _seerJustInspected = null),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: const Text('Done — pass on'),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.all(20),
          child: VotePanel(
            candidates: _game.livingPlayers,
            excluding: seer.id,
            title: 'Who do you look at?',
            confirmLabel: 'Look',
            onSubmit: (targetId) {
              setState(() => _seerJustInspected = targetId);
              _game.submit(SeerInspect(targetId));
            },
          ),
        );
      },
    );
  }

  // ----------------------------------------------------------- night doctor

  Widget _buildDoctor() {
    final doctor = _game.playerById(_game.doctorId!);
    final blocked = _game.lastProtected;

    return PlayerRelay(
      player: doctor,
      subtitle: 'The doctor wakes.',
      builder: (context, doctor) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            if (blocked != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'You cannot protect ${_game.playerById(blocked).name} '
                  'again tonight.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Expanded(
              child: VotePanel(
                candidates: _game.livingPlayers
                    .where((p) => p.id != blocked)
                    .toList(),
                title: 'Who do you protect?',
                confirmLabel: 'Protect them',
                onSubmit: (targetId) => _game.submit(DoctorProtect(targetId)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------- announce

  Widget _buildAnnounce() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final died = view.lastNightDeaths
        .map((id) => _game.playerById(id).name)
        .toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Spacer(),
          Icon(
            died.isEmpty ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
            size: 64,
            color: died.isEmpty
                ? theme.colorScheme.primary
                : theme.colorScheme.error,
          ),
          const SizedBox(height: 24),
          Text(
            'Everybody wake up',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            died.isEmpty
                ? 'Nobody died last night.'
                : '${died.join(' and ')} did not survive the night.',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (died.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              // Roles of the eaten stay secret — only lynched players are
              // revealed. That asymmetry is what makes lynching worth doing.
              'Nobody finds out their role.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 24),
          _AliveStrip(
            living: view.livingPlayers,
            dead: view.deadPlayers,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => _game.submit(const AcknowledgeDay()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Start the argument'),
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
          '${view.votesCast} of ${view.livingPlayers.length} have voted. '
          'Votes stay secret until everyone is done.',
      builder: (context, voter) => Padding(
        padding: const EdgeInsets.all(20),
        child: VotePanel(
          candidates: _game.livingPlayers,
          excluding: voter.id,
          title: 'Who does the village hang?',
          confirmLabel: 'Lock in vote',
          onSubmit: (accusedId) =>
              _game.submit(LynchVote(voterId: voter.id, accusedId: accusedId)),
        ),
      ),
    );
  }

  // ---------------------------------------------------------- lynch result

  Widget _buildLynchResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final lynched = view.lastLynched;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          if (lynched == null) ...[
            Icon(
              Icons.balance,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'The village could not agree',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Nobody hangs today.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            Icon(
              view.lastLynchedRole == WerewolfRole.werewolf
                  ? Icons.verified_outlined
                  : Icons.sentiment_dissatisfied_outlined,
              size: 56,
              color: view.lastLynchedRole == WerewolfRole.werewolf
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              _game.playerById(lynched).name,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'was ${_roleLabel(view.lastLynchedRole!)}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: view.lastLynchedRole == WerewolfRole.werewolf
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text('Votes', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final e
              in (view.dayTally!.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value))))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text(_game.playerById(e.key).name)),
                  Text('${e.value}'),
                ],
              ),
            ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => _game.submit(const AcknowledgeLynch()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Night falls'),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- game over

  Widget _buildGameOver() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final wolvesWon = view.winner == WerewolfWinner.wolves;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Icon(
            wolvesWon ? Icons.dark_mode : Icons.groups,
            size: 64,
            color: wolvesWon
                ? theme.colorScheme.error
                : theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            wolvesWon ? 'The wolves win' : 'The village wins',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 24),
          Text('Everyone\'s role', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final p in _game.players)
            ListTile(
              dense: true,
              leading: Icon(
                view.allRoles![p.id] == WerewolfRole.werewolf
                    ? Icons.dark_mode_outlined
                    : Icons.person_outline,
                color: view.allRoles![p.id] == WerewolfRole.werewolf
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
              title: Text(p.name),
              subtitle: Text(_roleLabel(view.allRoles![p.id]!)),
              trailing: view.deadPlayers.contains(p.id)
                  ? Text(
                      'dead',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  : null,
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
        ],
      ),
    );
  }

  static String _roleLabel(WerewolfRole role) => switch (role) {
    WerewolfRole.werewolf => 'a werewolf',
    WerewolfRole.seer => 'the seer',
    WerewolfRole.doctor => 'the doctor',
    WerewolfRole.villager => 'a villager',
  };

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abandon the village?'),
        content: const Text('The game ends. Nobody gets points.'),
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

/// What a player sees behind the hold-to-reveal at the start.
class _RoleCard extends StatelessWidget {
  final WerewolfView view;
  final String Function(PlayerId) nameOf;

  const _RoleCard({required this.view, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isWolf = view.yourRole == WerewolfRole.werewolf;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          switch (view.yourRole) {
            WerewolfRole.werewolf => Icons.dark_mode,
            WerewolfRole.seer => Icons.visibility,
            WerewolfRole.doctor => Icons.medical_services_outlined,
            WerewolfRole.villager => Icons.person,
          },
          size: 40,
          color: isWolf ? scheme.error : scheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          switch (view.yourRole) {
            WerewolfRole.werewolf => 'WEREWOLF',
            WerewolfRole.seer => 'SEER',
            WerewolfRole.doctor => 'DOCTOR',
            WerewolfRole.villager => 'VILLAGER',
          },
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
            color: isWolf ? scheme.error : scheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          switch (view.yourRole) {
            WerewolfRole.werewolf =>
              'Each night you and the pack take one villager.',
            WerewolfRole.seer =>
              'Each night you learn whether one player is a wolf.',
            WerewolfRole.doctor =>
              'Each night you protect one player from the wolves.',
            WerewolfRole.villager => 'No powers. Just listen and vote.',
          },
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        // The pack list only exists on a wolf's view.
        if (view.fellowWolves != null) ...[
          const SizedBox(height: 16),
          Text(
            view.fellowWolves!.isEmpty
                ? 'You hunt alone.'
                : 'With you: ${view.fellowWolves!.map(nameOf).join(', ')}',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(color: scheme.error),
          ),
        ],
      ],
    );
  }
}

/// Who is still in, at a glance.
class _AliveStrip extends StatelessWidget {
  final List<PlayerId> living;
  final List<PlayerId> dead;
  final String Function(PlayerId) nameOf;

  const _AliveStrip({
    required this.living,
    required this.dead,
    required this.nameOf,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in living)
          Chip(label: Text(nameOf(id)), visualDensity: VisualDensity.compact),
        for (final id in dead)
          Chip(
            label: Text(
              nameOf(id),
              style: TextStyle(
                decoration: TextDecoration.lineThrough,
                color: scheme.onSurfaceVariant,
              ),
            ),
            visualDensity: VisualDensity.compact,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
      ],
    );
  }
}
