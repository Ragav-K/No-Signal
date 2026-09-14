import 'package:flutter/material.dart';

import '../../theme.dart';

class GameCategory {
  final String id;
  final String label;
  final IconData icon;

  const GameCategory({
    required this.id,
    required this.label,
    required this.icon,
  });
}

const kCategories = <GameCategory>[
  GameCategory(id: 'person', label: 'Person', icon: Icons.face_outlined),
  GameCategory(id: 'place', label: 'Place', icon: Icons.place_outlined),
  GameCategory(id: 'animal', label: 'Animal', icon: Icons.pets_outlined),
  GameCategory(id: 'movie', label: 'Movie', icon: Icons.movie_outlined),
  GameCategory(id: 'object', label: 'Object', icon: Icons.category_outlined),
  GameCategory(id: 'job', label: 'Job', icon: Icons.work_outline),
  GameCategory(id: 'food', label: 'Food', icon: Icons.restaurant_outlined),
  GameCategory(id: 'cinema', label: 'Cinema', icon: Icons.theaters_outlined),
  GameCategory(id: 'sport', label: 'Sport', icon: Icons.sports_cricket_outlined),
  GameCategory(id: 'leader', label: 'Leader', icon: Icons.account_balance_outlined),
];

typedef PickedContent = ({String categoryId, String? difficulty});

class CategoryPickerScreen extends StatefulWidget {
  final String gameTitle;
  final bool showDifficulty;

  const CategoryPickerScreen({
    super.key,
    required this.gameTitle,
    this.showDifficulty = false,
  });

  @override
  State<CategoryPickerScreen> createState() => _CategoryPickerScreenState();
}

class _CategoryPickerScreenState extends State<CategoryPickerScreen> {
  String? _difficulty;

  void _pick(String categoryId) => Navigator.pop<PickedContent>(context, (
    categoryId: categoryId,
    difficulty: _difficulty,
  ));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        'Choose\nCategory',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          height: 0.92,
                          shadows: const [
                            Shadow(color: Colors.black, offset: Offset(2, 3)),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.help_outline),
                      onPressed: () {},
                    ),
                  ],
                ),
                Text(
                  widget.gameTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.cyan,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
                if (widget.showDifficulty) ...[
                  const SizedBox(height: 22),
                  const Text('Difficulty', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  SegmentedButton<String?>(
                    segments: const [
                      ButtonSegment(value: null, label: Text('Any')),
                      ButtonSegment(value: 'easy', label: Text('Easy')),
                      ButtonSegment(value: 'medium', label: Text('Medium')),
                      ButtonSegment(value: 'hard', label: Text('Hard')),
                    ],
                    selected: {_difficulty},
                    style: SegmentedButton.styleFrom(
                      backgroundColor: AppTheme.panel,
                      foregroundColor: AppTheme.ink,
                      selectedBackgroundColor: AppTheme.cyan,
                      selectedForegroundColor: AppTheme.night,
                      side: BorderSide(color: AppTheme.ink.withOpacity(0.24)),
                    ),
                    onSelectionChanged: (s) => setState(() => _difficulty = s.first),
                  ),
                ],
                const SizedBox(height: 22),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.42,
                    children: [
                      for (var i = 0; i < kCategories.length; i++)
                        _CategoryTile(
                          category: kCategories[i],
                          color: _tileColor(i),
                          onTap: () => _pick(kCategories[i].id),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _pick('any'),
                  icon: const Icon(Icons.celebration_outlined),
                  label: const Text('Surprise us - any category'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _tileColor(int index) {
    const colors = [
      AppTheme.ctaFill,
      AppTheme.cyan,
      AppTheme.hueClassic,
      AppTheme.hueSecrets,
      AppTheme.hueBoard,
    ];
    return colors[index % colors.length];
  }
}

class _CategoryTile extends StatelessWidget {
  final GameCategory category;
  final Color color;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AppTheme.stickerBox(fill: color, borderColor: Colors.black),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(category.icon, size: 32, color: AppTheme.ink),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    category.label,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w900,
                    ),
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
