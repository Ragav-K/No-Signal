import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/shell/game_module.dart';
import 'package:no_signal/shell/game_registry.dart';

GameModule _module({required String id, int minPlayers = 2, int? maxPlayers}) =>
    GameModule(
      id: id,
      title: id,
      tagline: '',
      icon: Icons.games,
      color: Colors.grey,
      minPlayers: minPlayers,
      maxPlayers: maxPlayers,
      build: (_, _) => const SizedBox.shrink(),
    );

void main() {
  group('player count gating', () {
    test('blocks below the minimum and says how many are missing', () {
      final m = _module(id: 'imposter', minPlayers: 4);

      expect(m.blockedReason(2), contains('4+'));
      expect(m.blockedReason(2), contains('2 more'));
      expect(m.blockedReason(3), contains('1 more'));
    });

    test('allows exactly the minimum', () {
      final m = _module(id: 'imposter', minPlayers: 4);
      expect(m.blockedReason(4), isNull);
      expect(m.blockedReason(9), isNull);
    });

    test('blocks above the maximum when one is declared', () {
      final m = _module(id: 'duel', minPlayers: 2, maxPlayers: 4);
      expect(m.blockedReason(4), isNull);
      expect(m.blockedReason(5), contains('max 4'));
    });

    test('no maximum means no upper limit', () {
      final m = _module(id: 'chain', minPlayers: 2);
      expect(m.blockedReason(50), isNull);
    });
  });

  group('registry', () {
    final registry = GameRegistry([
      _module(id: 'twoPlayer', minPlayers: 2),
      _module(id: 'fourPlayer', minPlayers: 4),
      _module(id: 'sevenPlayer', minPlayers: 7),
    ]);

    test('playableWith filters by the current roster size', () {
      expect(registry.playableWith(1).map((m) => m.id), isEmpty);
      expect(registry.playableWith(2).map((m) => m.id), ['twoPlayer']);
      expect(registry.playableWith(4).map((m) => m.id), [
        'twoPlayer',
        'fourPlayer',
      ]);
      expect(registry.playableWith(7).map((m) => m.id), [
        'twoPlayer',
        'fourPlayer',
        'sevenPlayer',
      ]);
    });

    test('byId finds a module, or returns null for an unknown id', () {
      expect(registry.byId('fourPlayer')?.id, 'fourPlayer');
      expect(registry.byId('nope'), isNull);
    });

    test('the registry list cannot be mutated from outside', () {
      expect(
        () => registry.all.add(_module(id: 'sneaky')),
        throwsUnsupportedError,
      );
    });
  });
}
