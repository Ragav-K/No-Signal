import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/decoy_pairs.dart';
import 'package:no_signal/content/secret_words.dart';
import 'package:no_signal/content/spy_locations.dart';

/// Content tests.
///
/// Word banks are the one part of this app that gets edited casually — you add
/// six words between rounds because something was funny, and you don't run
/// anything before committing. That's exactly the situation where a duplicate,
/// a typo'd category or an accidentally-empty difficulty tier slips in and only
/// shows up mid-party as a repeated word or an unwinnable round.
///
/// So the bank has an invariant suite, same as the engines.
void main() {
  group('secret words', () {
    test('meets the 300-entry floor from the spec', () {
      expect(kSecretWords.length, greaterThanOrEqualTo(300));
    });

    test('covers exactly the ten categories the picker offers', () {
      expect(kSecretWords.map((w) => w.categoryId).toSet(), {
        'person',
        'place',
        'animal',
        'movie',
        'object',
        'job',
        'food',
        'cinema',
        'sport',
        'leader',
      });
    });

    test('every category has every difficulty populated', () {
      for (final category in kWordCategories) {
        for (final difficulty in Difficulty.values) {
          final matches = kSecretWords.where(
            (w) => w.categoryId == category && w.difficulty == difficulty,
          );
          expect(
            matches,
            isNotEmpty,
            reason:
                '$category/${difficulty.name} is empty — a group '
                'choosing it would silently get the fallback pool',
          );
        }
      }
    });

    test('no category is thin enough to repeat itself in an evening', () {
      // A group plays maybe fifteen rounds. Fewer than that in a bucket and
      // they will see the same word twice.
      for (final category in kWordCategories) {
        for (final difficulty in Difficulty.values) {
          final count = kSecretWords
              .where(
                (w) => w.categoryId == category && w.difficulty == difficulty,
              )
              .length;
          expect(
            count,
            greaterThanOrEqualTo(15),
            reason: '$category/${difficulty.name} has only $count words',
          );
        }
      }
    });

    test('no duplicate words anywhere in the bank', () {
      final seen = <String, String>{};
      final duplicates = <String>[];

      for (final w in kSecretWords) {
        final key = w.text.toLowerCase();
        if (seen.containsKey(key)) {
          duplicates.add('"${w.text}" in ${seen[key]} and ${w.categoryId}');
        }
        seen[key] = w.categoryId;
      }

      expect(duplicates, isEmpty, reason: duplicates.join('; '));
    });

    test('no blank or untrimmed entries', () {
      for (final w in kSecretWords) {
        expect(w.text.trim(), isNotEmpty);
        expect(w.text, w.text.trim(), reason: '"${w.text}" has stray spaces');
      }
    });

    test('nothing too long to render on a phone', () {
      for (final w in kSecretWords) {
        expect(
          w.text.length,
          lessThanOrEqualTo(30),
          reason: '"${w.text}" will overflow the reveal card',
        );
      }
    });
  });

  group('secretWordsFor filtering', () {
    test('filters by category', () {
      final pool = secretWordsFor(categoryId: 'animal');
      expect(pool, isNotEmpty);
      expect(pool.every((w) => w.categoryId == 'animal'), isTrue);
    });

    test('filters by difficulty', () {
      final pool = secretWordsFor(difficulty: Difficulty.hard);
      expect(pool.every((w) => w.difficulty == Difficulty.hard), isTrue);
    });

    test('combines both', () {
      final pool = secretWordsFor(
        categoryId: 'movie',
        difficulty: Difficulty.easy,
      );
      expect(pool, isNotEmpty);
      expect(
        pool.every(
          (w) => w.categoryId == 'movie' && w.difficulty == Difficulty.easy,
        ),
        isTrue,
      );
    });

    test('"any" and null mean the whole bank', () {
      expect(secretWordsFor(categoryId: 'any').length, kSecretWords.length);
      expect(secretWordsFor().length, kSecretWords.length);
    });

    test('an unknown category falls back rather than returning empty', () {
      expect(secretWordsFor(categoryId: 'nonsense'), isNotEmpty);
    });

    test('an impossible combination keeps the category, drops difficulty', () {
      // The category is what the group actually chose, so it survives.
      final pool = secretWordsFor(categoryId: 'animal', difficulty: null);
      expect(pool.every((w) => w.categoryId == 'animal'), isTrue);
    });
  });

  group('decoy pairs', () {
    test('there are enough pairs to last', () {
      expect(kDecoyPairs.length, greaterThanOrEqualTo(80));
    });

    test('covers every category at all three difficulties', () {
      for (final category in {
        'person',
        'place',
        'animal',
        'movie',
        'object',
        'job',
        'food',
        'cinema',
        'sport',
        'leader',
      }) {
        for (final difficulty in Difficulty.values) {
          expect(
            kDecoyPairs.where(
              (p) => p.categoryId == category && p.difficulty == difficulty,
            ),
            isNotEmpty,
            reason: 'no $category/${difficulty.name} pairs',
          );
        }
      }
    });

    test('the two halves of a pair are always different', () {
      // The entire game collapses if the imposter gets the same word.
      for (final p in kDecoyPairs) {
        expect(
          p.real.toLowerCase(),
          isNot(p.decoy.toLowerCase()),
          reason: 'pair $p has identical halves',
        );
      }
    });

    test('no pair is listed twice, in either direction', () {
      final seen = <String>{};
      final duplicates = <String>[];

      for (final p in kDecoyPairs) {
        // Order-insensitive key: Dog/Cat and Cat/Dog are the same pair, and
        // the engine flips them at random anyway.
        final key = ([
          p.real.toLowerCase(),
          p.decoy.toLowerCase(),
        ]..sort()).join('|');
        if (!seen.add(key)) duplicates.add(p.toString());
      }

      expect(duplicates, isEmpty, reason: duplicates.join('; '));
    });

    test('no blank or untrimmed halves', () {
      for (final p in kDecoyPairs) {
        for (final word in [p.real, p.decoy]) {
          expect(word.trim(), isNotEmpty);
          expect(word, word.trim());
          expect(word.length, lessThanOrEqualTo(30));
        }
      }
    });

    test('filtering behaves like the word bank', () {
      final animals = decoyPairsFor(categoryId: 'animal');
      expect(animals, isNotEmpty);
      expect(animals.every((p) => p.categoryId == 'animal'), isTrue);

      expect(decoyPairsFor(categoryId: 'any').length, kDecoyPairs.length);
      expect(decoyPairsFor(categoryId: 'nonsense'), isNotEmpty);

      final hardJobs = decoyPairsFor(
        categoryId: 'job',
        difficulty: Difficulty.hard,
      );
      expect(
        hardJobs.every(
          (p) => p.categoryId == 'job' && p.difficulty == Difficulty.hard,
        ),
        isTrue,
      );
    });
  });

  group('spy locations', () {
    test('there are plenty, and more than fit on one board', () {
      expect(kSpyLocations.length, greaterThanOrEqualTo(25));
      expect(kSpyLocations.length, greaterThan(kSpyBoardSize));
    });

    test('no duplicate location names', () {
      final names = kAllSpyLocationNames.map((n) => n.toLowerCase()).toList();
      expect(names.toSet().length, names.length);
    });

    test('every location has enough roles for a big group', () {
      for (final l in kSpyLocations) {
        expect(
          l.roles.length,
          greaterThanOrEqualTo(7),
          reason:
              '${l.name} has only ${l.roles.length} roles, so a group of '
              'eight would double up',
        );
      }
    });

    test('no location has a duplicate role', () {
      for (final l in kSpyLocations) {
        final lower = l.roles.map((r) => r.toLowerCase()).toList();
        expect(
          lower.toSet().length,
          lower.length,
          reason: '${l.name} repeats a role',
        );
      }
    });

    test('no blank, untrimmed or overlong names and roles', () {
      for (final l in kSpyLocations) {
        expect(l.name.trim(), isNotEmpty);
        expect(l.name, l.name.trim());
        expect(l.name.length, lessThanOrEqualTo(30));

        for (final r in l.roles) {
          expect(r.trim(), isNotEmpty);
          expect(r, r.trim());
          expect(
            r.length,
            lessThanOrEqualTo(40),
            reason: '"$r" at ${l.name} will not fit the reveal card',
          );
        }
      }
    });

    test('no role gives away its own location by naming it', () {
      // "Zoo keeper" at the Zoo would hand the spy the answer if overheard.
      for (final l in kSpyLocations) {
        final locationWord = l.name.toLowerCase().split(' ').first;
        for (final r in l.roles) {
          expect(
            r.toLowerCase().contains(locationWord),
            isFalse,
            reason: 'role "$r" names its own location (${l.name})',
          );
        }
      }
    });
  });
}
