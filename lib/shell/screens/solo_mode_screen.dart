import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../solo/solo_game_screen.dart';

class SoloModeScreen extends StatefulWidget {
  const SoloModeScreen({super.key});

  @override
  State<SoloModeScreen> createState() => _SoloModeScreenState();
}

class _SoloModeScreenState extends State<SoloModeScreen> {
  final _searchController = TextEditingController();
  String? _selectedSection;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_SoloSectionData> get _visibleSections {
    final query = _searchController.text.trim().toLowerCase();
    return [
      for (final section in _soloSections)
        if (_selectedSection == null || _selectedSection == section.title)
          _SoloSectionData(
            title: section.title,
            icon: section.icon,
            color: section.color,
            games: [
              for (final game in section.games)
                if (query.isEmpty ||
                    game.title.toLowerCase().contains(query) ||
                    game.note.toLowerCase().contains(query))
                  game,
            ],
          ),
    ].where((section) => section.games.isNotEmpty).toList();
  }

  int get _visibleGameCount => _visibleSections.fold(
    0,
    (total, section) => total + section.games.length,
  );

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
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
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
                        'Offline challenges made for one player. Pick a game and beat your best.',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(height: 1.15),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search solo games',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _FilterChip(
                      label: 'All',
                      icon: Icons.apps_rounded,
                      selected: _selectedSection == null,
                      color: AppTheme.ctaFill,
                      onTap: () => setState(() => _selectedSection = null),
                    ),
                    for (final section in _soloSections)
                      _FilterChip(
                        label: section.title,
                        icon: section.icon,
                        selected: _selectedSection == section.title,
                        color: section.color,
                        onTap: () =>
                            setState(() => _selectedSection = section.title),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    _selectedSection?.toUpperCase() ?? 'ALL GAMES',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  Text(
                    '$_visibleGameCount available',
                    style: TextStyle(
                      color: AppTheme.ink.withValues(alpha: 0.68),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_visibleSections.isEmpty)
                _EmptySearch(
                  onClear: () {
                    _searchController.clear();
                    setState(() => _selectedSection = null);
                  },
                )
              else
                for (final section in _visibleSections) ...[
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

class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      selected: selected,
      onSelected: (_) => onTap(),
      avatar: Icon(icon, size: 18, color: selected ? AppTheme.night : color),
      label: Text(label),
      selectedColor: color,
      backgroundColor: AppTheme.panelLight,
      side: BorderSide(color: selected ? AppTheme.ink : color, width: 2),
      labelStyle: TextStyle(
        color: selected ? AppTheme.night : AppTheme.ink,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class _EmptySearch extends StatelessWidget {
  final VoidCallback onClear;

  const _EmptySearch({required this.onClear});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(28),
    decoration: AppTheme.dashedPanel(fill: AppTheme.panelLight),
    child: Column(
      children: [
        const Icon(Icons.search_off_rounded, size: 58, color: AppTheme.cyan),
        const SizedBox(height: 12),
        Text(
          'No games found',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        Text(
          'Try another name or browse every category.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.7)),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onClear,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('SHOW ALL GAMES'),
        ),
      ],
    ),
  );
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
  final String id;
  final String title;
  final String note;
  final IconData icon;

  const _SoloGameData(this.id, this.title, this.note, this.icon);

  String get coverAsset => 'assets/images/solo_games/covers/$id.png';
}

const _soloSections = [
  _SoloSectionData(
    title: 'Puzzle / Logic',
    icon: Icons.extension_rounded,
    color: AppTheme.lime,
    games: [
      _SoloGameData(
        'sudoku',
        'Sudoku',
        'Complete the number grid',
        Icons.grid_on,
      ),
      _SoloGameData(
        '2048',
        '2048',
        'Slide and merge tiles',
        Icons.view_comfy_rounded,
      ),
      _SoloGameData(
        'minesweeper',
        'Minesweeper',
        'Clear the hidden minefield',
        Icons.blur_on_rounded,
      ),
      _SoloGameData(
        'nonogram',
        'Nonograms',
        'Reveal the pixel picture',
        Icons.apps_rounded,
      ),
      _SoloGameData(
        'fifteen',
        '15-Puzzle',
        'Put every tile in order',
        Icons.crop_square,
      ),
      _SoloGameData(
        'lights',
        'Lights Out',
        'Toggle all lights off',
        Icons.lightbulb,
      ),
      _SoloGameData(
        'flow',
        'Flow',
        'Connect matching colors',
        Icons.account_tree_rounded,
      ),
      _SoloGameData(
        'memory',
        'Memory',
        'Flip and match symbols',
        Icons.copy_all_rounded,
      ),
    ],
  ),
  _SoloSectionData(
    title: 'Word',
    icon: Icons.text_fields_rounded,
    color: AppTheme.cyan,
    games: [
      _SoloGameData(
        'wordle',
        'Wordle',
        'Find the five-letter word',
        Icons.edit_rounded,
      ),
      _SoloGameData(
        'anagram',
        'Anagram',
        'Unscramble each word',
        Icons.shuffle_rounded,
      ),
      _SoloGameData(
        'hangman',
        'Hangman',
        'Guess before time runs out',
        Icons.gesture,
      ),
      _SoloGameData(
        'crossword',
        'Crossword',
        'Solve intersecting clues',
        Icons.dashboard,
      ),
    ],
  ),
  _SoloSectionData(
    title: 'Arcade / Reflex',
    icon: Icons.bolt_rounded,
    color: AppTheme.ctaFill,
    games: [
      _SoloGameData(
        'snake',
        'Snake',
        'Classic grid chase',
        Icons.timeline_rounded,
      ),
      _SoloGameData(
        'tetris',
        'Tetris',
        'Clear falling block lines',
        Icons.view_module_rounded,
      ),
      _SoloGameData(
        'tapper',
        'Tapper',
        'Stay in the air',
        Icons.touch_app_rounded,
      ),
      _SoloGameData(
        'breakout',
        'Breakout',
        'Break every brick',
        Icons.sports_esports,
      ),
      _SoloGameData(
        'dino',
        'Dino Run',
        'Jump the obstacles',
        Icons.directions_run,
      ),
      _SoloGameData('pong', 'Pong', 'Play against the AI', Icons.sports_tennis),
      _SoloGameData(
        'whack',
        'Whack',
        'Hit fast targets',
        Icons.ads_click_rounded,
      ),
      _SoloGameData(
        'simon',
        'Simon',
        'Repeat the color sequence',
        Icons.palette_rounded,
      ),
    ],
  ),
  _SoloSectionData(
    title: 'Board / Strategy',
    icon: Icons.grid_4x4_rounded,
    color: AppTheme.hueBoard,
    games: [
      _SoloGameData(
        'tic_tac_toe',
        'Tic-tac-toe',
        'Play against smart AI',
        Icons.tag_rounded,
      ),
      _SoloGameData(
        'connect_four',
        'Connect Four',
        'Drop four before the AI',
        Icons.grid_3x3_rounded,
      ),
      _SoloGameData(
        'checkers',
        'Checkers',
        'Capture the AI pieces',
        Icons.radio_button_checked,
      ),
      _SoloGameData(
        'chess',
        'Chess',
        'Quick chess against AI',
        Icons.castle_rounded,
      ),
      _SoloGameData(
        'reversi',
        'Reversi',
        'Control the board',
        Icons.circle_outlined,
      ),
      _SoloGameData(
        'dots',
        'Dots and Boxes',
        'Claim more boxes than AI',
        Icons.more_horiz,
      ),
    ],
  ),
  _SoloSectionData(
    title: 'Dice',
    icon: Icons.casino_rounded,
    color: AppTheme.hueClassic,
    games: [
      _SoloGameData(
        'yahtzee',
        'Yahtzee',
        'Thirteen-round score chase',
        Icons.casino,
      ),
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
            childAspectRatio: 1.52,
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
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              SoloGameScreen(gameId: game.id, title: game.title, accent: color),
        ),
      ),
      child: Container(
        decoration: AppTheme.stickerBox(
          fill: AppTheme.night,
          borderColor: AppTheme.ink.withValues(alpha: 0.8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                game.coverAsset,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                filterQuality: FilterQuality.medium,
                semanticLabel: '${game.title} cover art',
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.48, 1],
                    colors: [
                      Colors.black.withValues(alpha: 0.02),
                      Colors.black.withValues(alpha: 0.10),
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: Icon(
                  Icons.favorite,
                  color: AppTheme.ink.withValues(alpha: 0.92),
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
                      game.title,
                      textAlign: TextAlign.start,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
                    ),
                    const SizedBox(height: 4),
                    Text(
                      game.note,
                      textAlign: TextAlign.start,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink.withValues(alpha: 0.84),
                        shadows: const [
                          Shadow(
                            color: Colors.black,
                            offset: Offset(0, 1),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
            color: Colors.black.withValues(alpha: 0.55),
            offset: const Offset(3, 4),
          ),
        ],
      ),
      child: const Icon(Icons.signal_cellular_off, color: AppTheme.ink),
    );
  }
}
