import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/decoy_pairs.dart';
import 'package:no_signal/content/secret_words.dart';
import 'package:no_signal/shell/screens/category_picker_screen.dart';

/// The picker and the word bank are two lists in two files that have to say
/// the same thing.
///
/// Adding a category means editing both, and forgetting the picker is silent:
/// the words are there and nobody can ever choose them. Forgetting the bank is
/// worse — the category appears, somebody picks it, and the round quietly
/// falls back to the whole bank instead.
void main() {
  test('every category in the picker has words behind it', () {
    for (final category in kCategories) {
      expect(
        kWordCategories,
        contains(category.id),
        reason:
            '"${category.label}" is offered by the picker but has no words. '
            'Picking it would silently deal from the whole bank.',
      );
    }
  });

  test('every category in the bank is reachable from the picker', () {
    for (final id in kWordCategories) {
      expect(
        kCategories.map((c) => c.id),
        contains(id),
        reason: '"$id" has words that nobody can ever choose',
      );
    }
  });

  test('the picker has no duplicate ids and no blank labels', () {
    final ids = kCategories.map((c) => c.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    for (final category in kCategories) {
      expect(category.label.trim(), isNotEmpty);
    }
  });

  test('every picker category can also deal an Imposter round', () {
    // Imposter needs a *pair*, not a word, so a category with words but no
    // decoy pairs would deal from the wrong pool the moment anybody chose it.
    final pairCategories = kDecoyPairs.map((p) => p.categoryId).toSet();
    for (final category in kCategories) {
      expect(
        pairCategories,
        contains(category.id),
        reason: '"${category.label}" has no decoy pairs',
      );
    }
  });

  group('the three name categories', () {
    const nameCategories = ['cinema', 'sport', 'leader'];

    test('are all in the picker', () {
      for (final id in nameCategories) {
        expect(kCategories.map((c) => c.id), contains(id));
      }
    });

    test('hold real names, not roles', () {
      // The whole point of adding them. A name starts with a capital and is
      // not a job description — "Rajinikanth", never "Actor".
      const roleWords = [
        'actor',
        'actress',
        'player',
        'cricketer',
        'minister',
        'politician',
        'singer',
        'director',
      ];

      for (final id in nameCategories) {
        final words = secretWordsFor(categoryId: id);
        expect(words, isNotEmpty, reason: id);

        for (final w in words) {
          expect(
            w.text[0],
            w.text[0].toUpperCase(),
            reason: '"${w.text}" does not read like a name',
          );
          expect(
            roleWords.any((role) => w.text.toLowerCase() == role),
            isFalse,
            reason: '"${w.text}" is a role, not a person',
          );
        }
      }
    });

    test('are big enough to last an evening', () {
      for (final id in nameCategories) {
        expect(
          secretWordsFor(categoryId: id).length,
          greaterThanOrEqualTo(45),
          reason: '$id is thin',
        );
      }
    });
  });
}
