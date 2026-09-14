import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../net/ui/multiplayer_screen.dart';
import '../../session/session_controller.dart';
import '../../theme.dart';
import '../game_module.dart';
import '../game_registry.dart';
import 'category_picker_screen.dart';
import 'scoreboard_screen.dart';
import 'solo_mode_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final registry = context.read<GameRegistry>();
    final count = session.playerCount;

    final ready = <GameModule>[];
    for (final module in registry.all) {
      if (module.blockedReason(count) == null) ready.add(module);
    }
    final modes = _HomeMode.build(registry.all);

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _ConfettiPainter())),
              ListView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
                children: [
                  _HeroHeader(
                    onScores: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ScoreboardScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _ResumeRoomCard(
                    count: count,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const MultiplayerScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionHeader(
                    title: 'Choose a mode',
                    action: 'See all',
                    onAction: () =>
                        _showAllGames(context, registry, count, session),
                  ),
                  const SizedBox(height: 12),
                  _ModeGrid(
                    modes: modes,
                    count: count,
                    session: session,
                    quickPlay: ready,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _showAllGames(
    BuildContext context,
    GameRegistry registry,
    int count,
    SessionController session,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.panel,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: _TileGrid(
            modules: registry.all,
            blocked: false,
            count: count,
            session: session,
          ),
        ),
      ),
    );
  }
}

class _HomeMode {
  final String title;
  final String subtitle;
  final String asset;
  final Color color;
  final List<GameModule> modules;
  final bool opensSolo;
  final bool quickPlay;

  const _HomeMode({
    required this.title,
    required this.subtitle,
    required this.asset,
    required this.color,
    required this.modules,
    this.opensSolo = false,
    this.quickPlay = false,
  });

  static const _classicBoardIds = {
    'ludo',
    'snakes',
    'tambola',
    'carrom',
    'checkers',
    'connect_four',
    'dots_and_boxes',
    'tic_tac_toe',
    'battleship',
    'yahtzee',
  };

  static const _collegeFunIds = {
    'bomb_pass',
    'charades',
    'story_chain',
    'truth_or_dare',
    'never_have_i_ever',
    'twenty_questions',
    'categories',
    'wavelength',
    'pictionary',
    'most_likely_to',
    'would_you_rather',
    'scattergories',
    'bluff_trivia',
    'taboo',
    'imposter',
    'spyfall',
    'werewolf',
    'who_am_i',
    'two_truths_and_a_lie',
  };

  static List<GameModule> _pick(List<GameModule> all, Set<String> ids) =>
      all.where((m) => ids.contains(m.id)).toList();

  static List<_HomeMode> build(List<GameModule> all) {
    final twoPlayer = all
        .where((m) => m.minPlayers <= 2 && (m.maxPlayers == null || m.maxPlayers! >= 2))
        .toList();
    final group = all.where((m) => m.minPlayers >= 3).toList();

    return [
      _HomeMode(
        title: 'Quick Play',
        subtitle: 'Start fast',
        asset: 'assets/images/home_modes/quick_play.png',
        color: AppTheme.ctaFill,
        modules: all,
        quickPlay: true,
      ),
      const _HomeMode(
        title: 'Solo Games',
        subtitle: 'Play alone',
        asset: 'assets/images/home_modes/solo_games.png',
        color: AppTheme.cyan,
        modules: [],
        opensSolo: true,
      ),
      _HomeMode(
        title: '2 Player Games',
        subtitle: 'Head to head',
        asset: 'assets/images/home_modes/two_player_games.png',
        color: AppTheme.hueBoard,
        modules: twoPlayer,
      ),
      _HomeMode(
        title: 'Group Games',
        subtitle: '3+ players',
        asset: 'assets/images/home_modes/group_games.png',
        color: AppTheme.lime,
        modules: group,
      ),
      _HomeMode(
        title: 'Classic Board',
        subtitle: 'Ludo, Snakes',
        asset: 'assets/images/home_modes/classic_board.png',
        color: AppTheme.hueClassic,
        modules: _pick(all, _classicBoardIds),
      ),
      _HomeMode(
        title: 'College Fun',
        subtitle: 'Prompts & chaos',
        asset: 'assets/images/home_modes/college_fun.png',
        color: AppTheme.hueSecrets,
        modules: _pick(all, _collegeFunIds),
      ),
    ];
  }
}

class _ModeGrid extends StatelessWidget {
  final List<_HomeMode> modes;
  final int count;
  final SessionController session;
  final List<GameModule> quickPlay;

  const _ModeGrid({
    required this.modes,
    required this.count,
    required this.session,
    required this.quickPlay,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: modes.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.08,
      ),
      itemBuilder: (context, index) {
        final mode = modes[index];
        return _ModeCard(
          mode: mode,
          onTap: () => _openMode(context, mode),
        );
      },
    );
  }

  void _openMode(BuildContext context, _HomeMode mode) {
    if (mode.opensSolo) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SoloModeScreen()),
      );
      return;
    }

    if (mode.quickPlay) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _ModeGamesScreen(
            title: mode.title,
            subtitle: mode.subtitle,
            modules: quickPlay,
            count: count,
            session: session,
          ),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ModeGamesScreen(
          title: mode.title,
          subtitle: mode.subtitle,
          modules: mode.modules,
          count: count,
          session: session,
        ),
      ),
    );
  }
}

class _ModeGamesScreen extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<GameModule> modules;
  final int count;
  final SessionController session;

  const _ModeGamesScreen({
    required this.title,
    required this.subtitle,
    required this.modules,
    required this.count,
    required this.session,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title.toUpperCase(),
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(
                            fontSize: 34,
                            height: 0.9,
                            shadows: const [
                              Shadow(
                                color: AppTheme.wordmarkShadow,
                                offset: Offset(3, 4),
                              ),
                            ],
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppTheme.ink.withOpacity(0.78),
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 20),
              if (modules.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: AppTheme.dashedPanel(fill: AppTheme.panelLight),
                  child: Text(
                    'No games are ready for this mode yet.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                )
              else
                _TileGrid(
                  modules: modules,
                  blocked: false,
                  count: count,
                  session: session,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final _HomeMode mode;
  final VoidCallback onTap;

  const _ModeCard({required this.mode, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AppTheme.stickerBox(
        fill: AppTheme.panelLight,
        borderColor: AppTheme.ink.withOpacity(0.22),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    mode.asset,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppTheme.night.withOpacity(0.06),
                          AppTheme.night.withOpacity(0.30),
                          AppTheme.night.withOpacity(0.88),
                        ],
                        stops: const [0, 0.46, 1],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        mode.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppTheme.ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          height: 0.9,
                          shadows: const [
                            Shadow(color: Colors.black, offset: Offset(2, 3)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        mode.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppTheme.ink.withOpacity(0.76),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 14,
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.ink.withOpacity(0.92),
                    size: 30,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  final VoidCallback onScores;
  const _HeroHeader({required this.onScores});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            'NO\nSIGNAL',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontSize: 44,
              height: 0.86,
              shadows: const [
                Shadow(color: AppTheme.wordmarkShadow, offset: Offset(3, 4)),
              ],
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton.filled(
              tooltip: 'Scores',
              onPressed: onScores,
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.panelLight,
                foregroundColor: AppTheme.ink,
              ),
              icon: const Icon(Icons.emoji_events_outlined),
            ),
          ],
        ),
      ],
    );
  }
}

class _ResumeRoomCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _ResumeRoomCard({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.dashedPanel(),
        child: Row(
          children: [
            SizedBox(
              width: 74,
              child: Stack(
                children: const [
                  _AvatarBubble(label: 'A', color: AppTheme.ctaFill),
                  Positioned(
                    left: 28,
                    child: _AvatarBubble(label: 'M', color: AppTheme.cyan),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Continue playing',
                    style: TextStyle(
                      color: AppTheme.ctaFill,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    count == 0 ? 'Add players' : '$count players ready',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 34),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const _SectionHeader({required this.title, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontSize: 24,
              shadows: const [
                Shadow(color: Colors.black, offset: Offset(2, 2)),
              ],
            ),
          ),
        ),
        if (action != null)
          TextButton.icon(
            onPressed: onAction,
            label: Text(action!),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
      ],
    );
  }
}

class _TileGrid extends StatelessWidget {
  final List<GameModule> modules;
  final bool blocked;
  final int count;
  final SessionController session;

  const _TileGrid({
    required this.modules,
    required this.blocked,
    required this.count,
    required this.session,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: modules.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.52,
      ),
      itemBuilder: (context, i) {
        final module = modules[i];
        return _GameTile(
          module: module,
          blockedReason: module.blockedReason(count),
          onLaunch: () => launch(context, module, session),
        );
      },
    );
  }

  static Future<void> launch(
    BuildContext context,
    GameModule module,
    SessionController session,
  ) async {
    String? categoryId;
    String? difficulty;

    if (module.usesCategories) {
      final picked = await Navigator.push<PickedContent>(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryPickerScreen(
            gameTitle: module.title,
            showDifficulty: module.usesDifficulty,
          ),
        ),
      );
      if (picked == null) return;
      categoryId = picked.categoryId;
      difficulty = picked.difficulty;
    }

    if (!context.mounted) return;

    final args = GameLaunchArgs(
      players: session.players,
      categoryId: categoryId,
      difficulty: difficulty,
      seed: Random().nextInt(1 << 32),
    );

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (ctx) => module.build(ctx, args)),
    );
  }
}

class _GameTile extends StatelessWidget {
  final GameModule module;
  final String? blockedReason;
  final VoidCallback onLaunch;

  const _GameTile({
    required this.module,
    required this.blockedReason,
    required this.onLaunch,
  });

  @override
  Widget build(BuildContext context) {
    final blocked = blockedReason != null;
    final textColor = blocked ? AppTheme.offInk : AppTheme.ink;
    final image = _gameImageFor(module.id);

    return DecoratedBox(
      decoration: AppTheme.stickerBox(
        fill: blocked ? AppTheme.offGround : AppTheme.night,
        borderColor: blocked ? AppTheme.offInk : AppTheme.ink.withOpacity(.8),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
          onTap: blocked ? null : onLaunch,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: _GameArt(image: image, blocked: blocked),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withOpacity(0.02),
                        Colors.black.withOpacity(0.10),
                        Colors.black.withOpacity(0.78),
                      ],
                      stops: const [0, .48, 1],
                    ),
                  ),
                ),
                if (blocked)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.36),
                    ),
                  ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(
                    blocked ? Icons.lock_outline_rounded : Icons.favorite,
                    color: textColor.withOpacity(0.92),
                    size: 20,
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        module.title,
                        textAlign: TextAlign.start,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppTheme.ink,
                          fontWeight: FontWeight.w900,
                          fontSize: 23,
                          height: 0.86,
                          shadows: const [
                            Shadow(
                              color: Colors.black,
                              offset: Offset(2, 3),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        blockedReason ?? module.tagline,
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink.withOpacity(0.84),
                          shadows: const [
                            Shadow(
                              color: Colors.black,
                              offset: Offset(0, 1),
                              blurRadius: 3,
                            ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _gameImageFor(String id) => 'assets/images/games/$id.png';

class _GameArt extends StatelessWidget {
  final String image;
  final bool blocked;

  const _GameArt({required this.image, required this.blocked});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      image,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      color: blocked ? Colors.black.withOpacity(0.25) : null,
      colorBlendMode: blocked ? BlendMode.darken : null,
      errorBuilder: (context, error, stackTrace) {
        return Image.asset(
          'assets/images/games/party_game.png',
          fit: BoxFit.cover,
          alignment: Alignment.center,
          color: blocked ? Colors.black.withOpacity(0.25) : null,
          colorBlendMode: blocked ? BlendMode.darken : null,
        );
      },
    );
  }
}

class _AvatarBubble extends StatelessWidget {
  final String label;
  final Color color;
  const _AvatarBubble({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 23,
      backgroundColor: AppTheme.ink,
      child: CircleAvatar(
        radius: 20,
        backgroundColor: color,
        child: Text(
          label,
          style: const TextStyle(
            color: AppTheme.night,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final marks = <({Offset p, Color c, double r})>[
      (p: Offset(size.width * .08, 88), c: AppTheme.ctaFill, r: .4),
      (p: Offset(size.width * .9, 146), c: AppTheme.cyan, r: -.5),
      (p: Offset(size.width * .12, size.height * .68), c: AppTheme.lime, r: .7),
      (
        p: Offset(size.width * .88, size.height * .78),
        c: AppTheme.ctaFill,
        r: -.8,
      ),
    ];
    for (final mark in marks) {
      paint.color = mark.c;
      canvas.save();
      canvas.translate(mark.p.dx, mark.p.dy);
      canvas.rotate(mark.r);
      canvas.drawLine(const Offset(-7, 0), const Offset(7, 0), paint);
      canvas.drawLine(const Offset(0, -7), const Offset(0, 7), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
