import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'battleship_controller.dart';
import 'battleship_state.dart';

/// Battleship: placing (each player privately) -> firing (turn by turn,
/// phone passed each time) -> finished.
///
/// Every phase that shows ship positions is gated behind [PlayerRelay], which
/// is the whole point of this game existing in this codebase: it is the
/// worked example of the pass-and-look-away pattern applied to a game that
/// actually has something to hide from the person holding the phone next.
class BattleshipScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const BattleshipScreen({super.key, required this.args});

  @override
  State<BattleshipScreen> createState() => _BattleshipScreenState();
}

class _BattleshipScreenState extends State<BattleshipScreen> {
  late BattleshipController _game;
  bool _scoresApplied = false;

  // Placement scratch state, reset whenever the phone changes hands (see
  // PlayerRelay's didUpdateWidget note on why that reset matters).
  Cell? _selectedStart;
  ShipOrientation _orientation = ShipOrientation.horizontal;
  String? _placementError;

  // Firing UI: toggle between the two boards.
  bool _viewingYourFleet = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  BattleshipController _newGame(int seed) {
    final game = BattleshipController(
      setup: GameSetup(players: widget.args.players, seed: seed),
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
    final finished = _game.phase == BattleshipPhase.finished;

    return PopScope(
      canPop: finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Battleship'),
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
    BattleshipPhase.placing => _buildPlacing(),
    BattleshipPhase.firing => _buildFiring(),
    BattleshipPhase.finished => _buildResult(),
  };

  // -------------------------------------------------------------- placing

  Widget _buildPlacing() {
    final playerId = _game.nextToPlace;
    if (playerId == null) return const SizedBox.shrink();

    final player = _game.playerById(playerId);
    final view = _game.viewFor(playerId);
    final shipIndex = _game.nextShipToPlace(playerId);

    return PlayerRelay(
      player: player,
      subtitle: 'Place your fleet where no one else can see.',
      builder: (context, player) {
        if (shipIndex == null) return const SizedBox.shrink();
        return _PlacementView(
          key: ValueKey(playerId),
          playerName: player.name,
          shipIndex: shipIndex,
          placedShips: view.yourShips,
          selectedStart: _selectedStart,
          orientation: _orientation,
          error: _placementError,
          onSelectCell: (cell) => setState(() {
            _selectedStart = cell;
            _placementError = null;
          }),
          onToggleOrientation: () => setState(() {
            _orientation = _orientation == ShipOrientation.horizontal
                ? ShipOrientation.vertical
                : ShipOrientation.horizontal;
          }),
          onConfirm: _selectedStart == null
              ? null
              : () {
                  final ok = _game.submit(
                    PlaceShip(
                      playerId: playerId,
                      shipIndex: shipIndex,
                      start: _selectedStart!,
                      orientation: _orientation,
                    ),
                  );
                  setState(() {
                    if (ok) {
                      _selectedStart = null;
                      _placementError = null;
                    } else {
                      _placementError = _game.lastRejection;
                    }
                  });
                },
        );
      },
    );
  }

  // --------------------------------------------------------------- firing

  Widget _buildFiring() {
    final playerId = _game.currentTurn;
    final player = _game.playerById(playerId);
    final view = _game.viewFor(playerId);
    final opponent = _game.players.firstWhere((p) => p.id != playerId);

    return PlayerRelay(
      player: player,
      subtitle: 'Take your shot, then pass the phone back.',
      builder: (context, player) {
        return _FiringView(
          key: ValueKey(playerId),
          playerName: player.name,
          opponentName: opponent.name,
          view: view,
          viewingYourFleet: _viewingYourFleet,
          onToggleView: () =>
              setState(() => _viewingYourFleet = !_viewingYourFleet),
          onFire: (cell) => setState(() {
            _game.submit(Fire(playerId: playerId, cell: cell));
            _viewingYourFleet = false;
          }),
        );
      },
    );
  }

  // -------------------------------------------------------------- result

  Widget _buildResult() {
    final winnerId = _game.viewFor(_game.players.first.id).winner!;
    final winner = _game.playerById(winnerId);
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
            '${winner.name} wins!',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Every ship in the enemy fleet is sunk.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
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
      _selectedStart = null;
      _placementError = null;
      _viewingYourFleet = false;
      _orientation = ShipOrientation.horizontal;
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

// ---------------------------------------------------------------- placing UI

class _PlacementView extends StatelessWidget {
  final String playerName;
  final int shipIndex;
  final List<PlacedShip> placedShips;
  final Cell? selectedStart;
  final ShipOrientation orientation;
  final String? error;
  final void Function(Cell) onSelectCell;
  final VoidCallback onToggleOrientation;
  final VoidCallback? onConfirm;

  const _PlacementView({
    super.key,
    required this.playerName,
    required this.shipIndex,
    required this.placedShips,
    required this.selectedStart,
    required this.orientation,
    required this.error,
    required this.onSelectCell,
    required this.onToggleOrientation,
    required this.onConfirm,
  });

  PlacedShip? get _preview => selectedStart == null
      ? null
      : PlacedShip(
          shipIndex: shipIndex,
          start: selectedStart!,
          orientation: orientation,
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shipName = kBattleshipFleetNames[shipIndex];
    final length = kBattleshipFleetLengths[shipIndex];
    final preview = _preview;
    final previewValid =
        preview != null &&
        preview.inBounds &&
        !placedShips.any((s) => s.overlaps(preview));

    final occupied = {for (final s in placedShips) ...s.cells};
    final previewCells = (preview != null && preview.inBounds)
        ? preview.cells.toSet()
        : <Cell>{};

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Place your fleet, $playerName',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a starting cell for the $shipName ($length cells), '
            'choose a direction, then confirm.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: _BoardGrid(
                onTapCell: onSelectCell,
                cellBuilder: (cell) {
                  final isPlaced = occupied.contains(cell);
                  final isPreview = previewCells.contains(cell);
                  Color? color;
                  if (isPlaced) {
                    color = scheme.primary;
                  } else if (isPreview) {
                    color = previewValid
                        ? scheme.primary.withValues(alpha: 0.4)
                        : scheme.error.withValues(alpha: 0.4);
                  }
                  return _Cell(color: color);
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.error,
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onToggleOrientation,
                  icon: const Icon(Icons.rotate_right),
                  label: Text(
                    orientation == ShipOrientation.horizontal
                        ? 'Horizontal'
                        : 'Vertical',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: previewValid ? onConfirm : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Confirm'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${placedShips.length} of ${kBattleshipFleetLengths.length} ships placed',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- firing UI

class _FiringView extends StatelessWidget {
  final String playerName;
  final String opponentName;
  final BattleshipView view;
  final bool viewingYourFleet;
  final VoidCallback onToggleView;
  final void Function(Cell) onFire;

  const _FiringView({
    super.key,
    required this.playerName,
    required this.opponentName,
    required this.view,
    required this.viewingYourFleet,
    required this.onToggleView,
    required this.onFire,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$playerName vs $opponentName', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (view.lastShotHit != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                view.lastShotSunkShipName != null
                    ? 'You sunk their ${view.lastShotSunkShipName}!'
                    : (view.lastShotHit! ? 'Hit!' : 'Miss.'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: view.lastShotHit! ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Your shots')),
              ButtonSegment(value: true, label: Text('Your fleet')),
            ],
            selected: {viewingYourFleet},
            onSelectionChanged: (_) => onToggleView(),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: viewingYourFleet
                  ? _YourFleetGrid(view: view)
                  : _TrackingGrid(view: view, onFire: onFire),
            ),
          ),
        ],
      ),
    );
  }
}

class _YourFleetGrid extends StatelessWidget {
  final BattleshipView view;
  const _YourFleetGrid({required this.view});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final occupied = {for (final s in view.yourShips) ...s.cells};

    return _BoardGrid(
      cellBuilder: (cell) {
        final isShip = occupied.contains(cell);
        final wasShotAt = view.shotsAgainstYou.contains(cell);
        Color? color;
        if (isShip && wasShotAt) {
          color = scheme.error;
        } else if (isShip) {
          color = scheme.primary;
        } else if (wasShotAt) {
          color = scheme.surfaceContainerHighest;
        }
        return _Cell(color: color, dot: !isShip && wasShotAt);
      },
    );
  }
}

class _TrackingGrid extends StatelessWidget {
  final BattleshipView view;
  final void Function(Cell) onFire;
  const _TrackingGrid({required this.view, required this.onFire});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return _BoardGrid(
      onTapCell: view.isYourTurn
          ? (cell) {
              if (!view.shotsYouMade.containsKey(cell)) onFire(cell);
            }
          : null,
      cellBuilder: (cell) {
        final result = view.shotsYouMade[cell] ?? ShotResult.unknown;
        return switch (result) {
          ShotResult.unknown => const _Cell(),
          ShotResult.miss => _Cell(color: scheme.surfaceContainerHighest, dot: true),
          ShotResult.hit => _Cell(color: scheme.error),
          ShotResult.sunk => _Cell(color: scheme.error, icon: Icons.close),
        };
      },
    );
  }
}

// ----------------------------------------------------------------- grid

/// A plain 10x10 grid of square cells. No CustomPainter — just a
/// GridView.builder over styled Containers, matching how other games in this
/// codebase keep their board widgets simple.
class _BoardGrid extends StatelessWidget {
  final Widget Function(Cell) cellBuilder;
  final void Function(Cell)? onTapCell;

  const _BoardGrid({required this.cellBuilder, this.onTapCell});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: kBattleshipBoardSize * kBattleshipBoardSize,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: kBattleshipBoardSize,
        ),
        itemBuilder: (context, index) {
          final cell = Cell(
            index ~/ kBattleshipBoardSize,
            index % kBattleshipBoardSize,
          );
          final child = cellBuilder(cell);
          return GestureDetector(
            onTap: onTapCell == null ? null : () => onTapCell!(cell),
            child: child,
          );
        },
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final Color? color;
  final bool dot;
  final IconData? icon;

  const _Cell({this.color, this.dot = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(1.2),
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainer,
        border: Border.all(color: scheme.outlineVariant, width: 0.5),
        borderRadius: BorderRadius.circular(3),
      ),
      child: icon != null
          ? Icon(icon, size: 10, color: scheme.onError)
          : dot
          ? Center(
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}
