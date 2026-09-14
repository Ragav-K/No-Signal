import 'package:flutter/material.dart';

import '../../theme.dart';

class SoloModeScreen extends StatelessWidget {
  const SoloModeScreen({super.key});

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
                      'SOLO\nMODE',
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(
                            fontSize: 42,
                            height: 0.86,
                            shadows: const [
                              Shadow(
                                color: AppTheme.wordmarkShadow,
                                offset: Offset(3, 4),
                              ),
                            ],
                          ),
                    ),
                  ),
                  const _SignalBadge(),
                ],
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: AppTheme.dashedPanel(fill: AppTheme.panelLight),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: const BoxDecoration(
                        color: AppTheme.lime,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.offline_bolt_rounded,
                        color: AppTheme.night,
                        size: 31,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Offline games for one player. These are the next solo pages to build.',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(height: 1.15),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              for (final section in _soloSections) ...[
                _SoloSection(section: section),
                const SizedBox(height: 24),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SoloSectionData {
  final String title;
  final IconData icon;
  final Color color;
  final List<_SoloGameData> games;

  const _SoloSectionData({
    required this.title,
    required this.icon,
    required this.color,
    required this.games,
  });
}

class _SoloGameData {
  final String title;
  final String note;
  final IconData icon;

  const _SoloGameData(this.title, this.note, this.icon);
}

const _soloSections = [
  _SoloSectionData(
    title: 'Puzzle / Logic',
    icon: Icons.extension_rounded,
    color: AppTheme.lime,
    games: [
      _SoloGameData('Sudoku', 'Generator, solver, difficulty', Icons.grid_on),
      _SoloGameData('2048', 'Slide and merge tiles', Icons.view_comfy_rounded),
      _SoloGameData('Minesweeper', 'Classic mine grid', Icons.blur_on_rounded),
      _SoloGameData('Nonograms', 'Picture logic puzzles', Icons.apps_rounded),
      _SoloGameData('15-Puzzle', 'Sliding image board', Icons.crop_square),
      _SoloGameData('Lights Out', 'Toggle all lights off', Icons.lightbulb),
      _SoloGameData('Flow', 'Connect pipes', Icons.account_tree_rounded),
      _SoloGameData('Solitaire', 'Klondike, FreeCell, Spider', Icons.style),
      _SoloGameData('Mahjong', 'Tile matching', Icons.grid_view_rounded),
      _SoloGameData('Memory', 'Flip and match cards', Icons.copy_all_rounded),
    ],
  ),
  _SoloSectionData(
    title: 'Word',
    icon: Icons.text_fields_rounded,
    color: AppTheme.cyan,
    games: [
      _SoloGameData('Wordle', 'Daily or endless words', Icons.edit_rounded),
      _SoloGameData('Anagram', 'Word scramble', Icons.shuffle_rounded),
      _SoloGameData('Hangman', 'Guess before the drawing', Icons.gesture),
      _SoloGameData('Crossword', 'Puzzle bank needed', Icons.dashboard),
    ],
  ),
  _SoloSectionData(
    title: 'Arcade / Reflex',
    icon: Icons.bolt_rounded,
    color: AppTheme.ctaFill,
    games: [
      _SoloGameData('Snake', 'Classic grid chase', Icons.timeline_rounded),
      _SoloGameData('Tetris', 'Falling blocks', Icons.view_module_rounded),
      _SoloGameData('Tapper', 'Flappy-style timing', Icons.touch_app_rounded),
      _SoloGameData('Breakout', 'Brick breaker', Icons.sports_esports),
      _SoloGameData('Dino Run', 'No Signal runner', Icons.directions_run),
      _SoloGameData('Pong', 'Play vs AI', Icons.sports_tennis),
      _SoloGameData('Whack', 'Fast target taps', Icons.ads_click_rounded),
      _SoloGameData('Simon', 'Color sequence memory', Icons.palette_rounded),
    ],
  ),
  _SoloSectionData(
    title: 'Board / Strategy',
    icon: Icons.grid_4x4_rounded,
    color: AppTheme.hueBoard,
    games: [
      _SoloGameData('Tic-tac-toe', 'Minimax AI', Icons.tag_rounded),
      _SoloGameData('Connect Four', 'Play vs AI', Icons.grid_3x3_rounded),
      _SoloGameData('Checkers', 'AI opponent', Icons.radio_button_checked),
      _SoloGameData('Chess', 'Light engine', Icons.castle_rounded),
      _SoloGameData('Reversi', 'Othello strategy', Icons.circle_outlined),
      _SoloGameData('Dots and Boxes', 'AI boxes', Icons.more_horiz),
    ],
  ),
  _SoloSectionData(
    title: 'Dice / Cards',
    icon: Icons.casino_rounded,
    color: AppTheme.hueClassic,
    games: [
      _SoloGameData('Yahtzee', 'Solo score chase', Icons.casino),
      _SoloGameData('Blackjack', 'Against dealer', Icons.style_rounded),
      _SoloGameData('Video Poker', 'Draw and hold', Icons.local_atm_rounded),
    ],
  ),
];

class _SoloSection extends StatelessWidget {
  final _SoloSectionData section;

  const _SoloSection({required this.section});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: section.color,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.ink, width: 2),
              ),
              child: Icon(section.icon, color: AppTheme.night, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                section.title.toUpperCase(),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: 24,
                  shadows: const [
                    Shadow(color: Colors.black, offset: Offset(2, 2)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: section.games.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.28,
          ),
          itemBuilder: (context, index) {
            final game = section.games[index];
            return _SoloGameCard(game: game, color: section.color);
          },
        ),
      ],
    );
  }
}

class _SoloGameCard extends StatelessWidget {
  final _SoloGameData game;
  final Color color;

  const _SoloGameCard({required this.game, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AppTheme.stickerBox(
        fill: AppTheme.panelLight,
        borderColor: color,
      ),
      child: Stack(
        children: [
          Positioned(
            right: -6,
            top: -8,
            child: Icon(game.icon, color: color.withOpacity(0.28), size: 56),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(game.icon, color: AppTheme.night, size: 20),
              ),
              const Spacer(),
              Text(
                game.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  height: 0.92,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                game.note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppTheme.ink.withOpacity(0.74),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                ),
              ),
            ],
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.night.withOpacity(0.7),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: AppTheme.ink.withOpacity(0.22)),
              ),
              child: const Text(
                'SOLO',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.lime,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignalBadge extends StatelessWidget {
  const _SignalBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: AppTheme.ctaFill,
        shape: BoxShape.circle,
        border: Border.all(color: AppTheme.ink, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.55),
            offset: const Offset(3, 4),
          ),
        ],
      ),
      child: const Icon(Icons.signal_cellular_off, color: AppTheme.ink),
    );
  }
}
