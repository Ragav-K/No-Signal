import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/net/room_code.dart';

void main() {
  group('the alphabet', () {
    test('excludes every character that gets misheard', () {
      // The whole reason this alphabet exists. O/0 and I/1 are indistinguishable
      // shouted across a room and near-identical in most fonts.
      for (final banned in ['O', '0', 'I', '1']) {
        expect(
          RoomCode.alphabet,
          isNot(contains(banned)),
          reason: '"$banned" must never appear in a code',
        );
      }
    });

    test('has no duplicates', () {
      expect(
        RoomCode.alphabet.split('').toSet().length,
        RoomCode.alphabet.length,
      );
    });

    test('is big enough that collisions do not matter', () {
      // 32^4 is about a million. Two rooms only clash if they are within
      // Bluetooth range at the same moment.
      expect(RoomCode.alphabet.length, 32);
      expect(pow(RoomCode.alphabet.length, RoomCode.length), 1048576);
    });
  });

  group('generate', () {
    test('produces four characters, always from the alphabet', () {
      final rng = Random(7);
      for (var i = 0; i < 500; i++) {
        final code = RoomCode.generate(rng);
        expect(code.length, RoomCode.length);
        for (final ch in code.split('')) {
          expect(RoomCode.alphabet, contains(ch));
        }
      }
    });

    test('never emits an ambiguous character, over many draws', () {
      final rng = Random(11);
      final seen = <String>{};
      for (var i = 0; i < 2000; i++) {
        seen.addAll(RoomCode.generate(rng).split(''));
      }
      expect(seen.intersection({'O', '0', 'I', '1'}), isEmpty);
    });

    test('is deterministic when given a seeded Random', () {
      expect(RoomCode.generate(Random(3)), RoomCode.generate(Random(3)));
    });

    test('actually varies', () {
      final rng = Random(5);
      final codes = {for (var i = 0; i < 200; i++) RoomCode.generate(rng)};
      expect(codes.length, greaterThan(190));
    });
  });

  group('normalise', () {
    test('trims, upper-cases and drops punctuation', () {
      expect(RoomCode.normalise('  k7np '), 'K7NP');
      expect(RoomCode.normalise('K7-NP'), 'K7NP');
      expect(RoomCode.normalise('k 7 n p'), 'K7NP');
    });

    test('does NOT rewrite ambiguous characters into valid ones', () {
      // Guessing what somebody meant risks dropping them into the wrong room.
      // A clear "no such room" is the better failure.
      expect(RoomCode.normalise('O123'), 'O123');
      expect(RoomCode.isWellFormed('O123'), isFalse);
    });
  });

  group('isWellFormed', () {
    test('accepts a real code in any casing or spacing', () {
      final code = RoomCode.generate(Random(2));
      expect(RoomCode.isWellFormed(code), isTrue);
      expect(RoomCode.isWellFormed(code.toLowerCase()), isTrue);
      expect(RoomCode.isWellFormed(' $code '), isTrue);
    });

    test('rejects the wrong length', () {
      expect(RoomCode.isWellFormed('K7N'), isFalse);
      expect(RoomCode.isWellFormed('K7NPQ'), isFalse);
      expect(RoomCode.isWellFormed(''), isFalse);
    });

    test('rejects codes containing excluded characters', () {
      expect(RoomCode.isWellFormed('K0NP'), isFalse);
      expect(RoomCode.isWellFormed('KINP'), isFalse);
      expect(RoomCode.isWellFormed('K1NP'), isFalse);
      expect(RoomCode.isWellFormed('KONP'), isFalse);
    });
  });
}
