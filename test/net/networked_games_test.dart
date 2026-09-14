import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/net/networked_games.dart';

/// The lobby is now driven by a list rather than a hand-written button per
/// game, so the list is the thing worth checking.
void main() {
  test('every game has its own id', () {
    final ids = kNetworkedGames.map((g) => g.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('the ids match the ones the wire uses', () {
    // `gameId` on the host screen and the switch in the join screen both key
    // off these strings. A typo here is a client staring at a blank screen.
    expect(
      kNetworkedGames.map((g) => g.id),
      containsAll(<String>[
        'imposter',
        'uno',
        'rummy',
        'ludo',
        'snakes',
        'tambola',
      ]),
    );
  });

  test('the limits make sense', () {
    for (final game in kNetworkedGames) {
      expect(game.minPlayers, greaterThanOrEqualTo(2), reason: game.id);
      if (game.maxPlayers != null) {
        expect(
          game.maxPlayers,
          greaterThanOrEqualTo(game.minPlayers),
          reason: game.id,
        );
      }
      expect(game.title, isNotEmpty);
    }
  });

  test('a game blocks below its minimum and says how many short', () {
    for (final game in kNetworkedGames) {
      final reason = game.blockedReason(game.minPlayers - 1);
      expect(reason, isNotNull, reason: game.id);
      expect(reason, contains('1 more'));
    }
  });

  test('a game is happy at exactly its minimum', () {
    for (final game in kNetworkedGames) {
      expect(game.blockedReason(game.minPlayers), isNull, reason: game.id);
    }
  });

  test('a game blocks above its maximum and says the number', () {
    for (final game in kNetworkedGames) {
      final max = game.maxPlayers;
      if (max == null) continue;
      expect(game.blockedReason(max), isNull, reason: game.id);
      expect(
        game.blockedReason(max + 1),
        contains('at most $max'),
        reason: game.id,
      );
    }
  });

  test('only Imposter asks for a category', () {
    // The card and board games have no word bank, so the picker would be an
    // empty screen in the way.
    for (final game in kNetworkedGames) {
      expect(
        game.usesCategories,
        game.id == 'imposter',
        reason: '${game.id} disagrees about the content picker',
      );
      if (!game.usesCategories) {
        expect(game.usesDifficulty, isFalse, reason: game.id);
      }
    }
  });
}
