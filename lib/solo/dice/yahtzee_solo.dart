import 'dart:math';

import 'package:flutter/material.dart';

import '../../games/yahtzee/yahtzee_state.dart';
import '../../shell/widgets/rolling_die.dart';
import '../../theme.dart';
import '../solo_widgets.dart';

/// Solo Yahtzee: thirteen turns to fill your own scorecard, scored by the
/// same rules as the party game.
class YahtzeeSoloGame extends StatefulWidget {
  final Color accent;
  const YahtzeeSoloGame({super.key, required this.accent});

  @override
  State<YahtzeeSoloGame> createState() => _YahtzeeSoloGameState();
}

class _YahtzeeSoloGameState extends State<YahtzeeSoloGame> {
  final _random = Random();
  YahtzeeScorecard _card = YahtzeeScorecard.empty();
  List<int> _dice = List.filled(kDiceCount, 1);
  final Set<int> _held = {};
  int _rolls = 0;
  int _throws = 0;

  void _roll() {
    if (_rolls >= kMaxRolls || _card.isComplete) return;
    setState(() {
      _dice = [
        for (var i = 0; i < kDiceCount; i++)
          _held.contains(i) ? _dice[i] : _random.nextInt(6) + 1,
      ];
      _rolls++;
      _throws++;
    });
  }

  void _score(YahtzeeCategory category) {
    if (_rolls == 0 || _card.isFilled(category)) return;
    setState(() {
      _card = _card.withScore(category, YahtzeeState.scoreFor(category, _dice));
      _rolls = 0;
      _held.clear();
    });
  }

  void _restart() => setState(() {
    _card = YahtzeeScorecard.empty();
    _held.clear();
    _rolls = 0;
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(
        message: _card.isComplete
            ? 'Scorecard complete!'
            : _rolls == 0
            ? 'Roll the dice'
            : 'Hold dice, or pick a box to score',
        score: '${_card.total}',
        onRestart: _restart,
      ),
      Expanded(
        child: ListView(
          children: [
            for (final category in YahtzeeCategory.values) _box(category),
            ListTile(
              dense: true,
              title: Text(
                'Upper bonus (${_card.upperTotal}/$kUpperBonusThreshold)',
              ),
              trailing: Text(
                _card.earnsUpperBonus ? '$kUpperBonusPoints' : '0',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < kDiceCount; i++)
            GestureDetector(
              onTap: _rolls == 0
                  ? null
                  : () => setState(
                      () => _held.contains(i) ? _held.remove(i) : _held.add(i),
                    ),
              child: RollingDie(
                value: _dice[i],
                // Held dice keep their old signature, so they do not spin.
                rollSignature: _held.contains(i) ? 'held' : _throws,
                faceColor: _held.contains(i)
                    ? widget.accent
                    : AppTheme.panelLight,
                pipColor: _held.contains(i) ? AppTheme.night : AppTheme.ink,
                borderColor: widget.accent,
                borderWidth: 2,
                size: 52,
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _rolls < kMaxRolls && !_card.isComplete ? _roll : null,
        child: Text('ROLL  ${kMaxRolls - _rolls} LEFT'),
      ),
    ],
  );

  Widget _box(YahtzeeCategory category) {
    final filled = _card.scoreOf(category);
    final preview = filled == null && _rolls > 0
        ? YahtzeeState.scoreFor(category, _dice)
        : null;
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      enabled: preview != null,
      onTap: () => _score(category),
      title: Text(category.label),
      trailing: Text(
        '${filled ?? preview ?? "—"}',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w900,
          color: filled != null ? AppTheme.ink : widget.accent,
        ),
      ),
    );
  }
}
