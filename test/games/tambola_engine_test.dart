import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/tambola/tambola_engine.dart';
import 'package:no_signal/games/tambola/tambola_state.dart';
import 'package:no_signal/games/tambola/tambola_ticket.dart';

const engine = TambolaEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

TambolaState _apply(TambolaState state, TambolaMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(TambolaState state, TambolaMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Call exactly these numbers, in this order, whatever the bag says.
///
/// Tambola is about which numbers have come up, so a test that has to keep
/// drawing until the right ones appear is testing the shuffle.
TambolaState _havingCalled(TambolaState state, List<int> numbers) =>
    state.copyWith(
      called: numbers,
      bag: [
        for (var n = 1; n <= kMaxNumber; n++)
          if (!numbers.contains(n)) n,
      ],
    );

void main() {
  group('a ticket', () {
    test('is three rows of nine with fifteen numbers', () {
      final rng = Random(1);
      for (var i = 0; i < 300; i++) {
        final ticket = buildTicket(rng);
        expect(ticket, hasLength(kTicketRows));
        for (final row in ticket) {
          expect(row, hasLength(kTicketCols));
        }
        expect(numbersOn(ticket), hasLength(kTicketNumbers));
      }
    });

    test('always has exactly five to a row', () {
      final rng = Random(2);
      for (var i = 0; i < 300; i++) {
        final ticket = buildTicket(rng);
        for (var r = 0; r < kTicketRows; r++) {
          expect(
            rowNumbers(ticket, r),
            hasLength(kNumbersPerRow),
            reason: 'row $r of ticket $i',
          );
        }
      }
    });

    test('never leaves a column empty and never puts four in one', () {
      final rng = Random(3);
      for (var i = 0; i < 300; i++) {
        final ticket = buildTicket(rng);
        for (var c = 0; c < kTicketCols; c++) {
          final inColumn = [
            for (var r = 0; r < kTicketRows; r++)
              if (ticket[r][c] != null) ticket[r][c]!,
          ];
          expect(inColumn.length, inInclusiveRange(1, 3), reason: 'column $c');
        }
      }
    });

    test('keeps every number in its own column', () {
      final rng = Random(4);
      for (var i = 0; i < 300; i++) {
        final ticket = buildTicket(rng);
        for (var c = 0; c < kTicketCols; c++) {
          final range = columnRange(c);
          for (var r = 0; r < kTicketRows; r++) {
            final n = ticket[r][c];
            if (n == null) continue;
            expect(n, inInclusiveRange(range.low, range.high));
            expect(columnOf(n), c, reason: '$n is not a column $c number');
          }
        }
      }
    });

    test('runs downwards in order within a column', () {
      final rng = Random(5);
      for (var i = 0; i < 300; i++) {
        final ticket = buildTicket(rng);
        for (var c = 0; c < kTicketCols; c++) {
          final inColumn = [
            for (var r = 0; r < kTicketRows; r++)
              if (ticket[r][c] != null) ticket[r][c]!,
          ];
          final sorted = [...inColumn]..sort();
          expect(inColumn, sorted, reason: 'column $c is out of order');
        }
      }
    });

    test('never repeats a number', () {
      final rng = Random(6);
      for (var i = 0; i < 300; i++) {
        final numbers = numbersOn(buildTicket(rng));
        expect(numbers.toSet(), hasLength(kTicketNumbers));
      }
    });

    test('covers the whole range from one to ninety across many tickets', () {
      final rng = Random(7);
      final seen = <int>{};
      for (var i = 0; i < 400; i++) {
        seen.addAll(numbersOn(buildTicket(rng)));
      }
      expect(seen, hasLength(kMaxNumber), reason: 'some number never appears');
    });

    test(
      'the corners are the outermost numbers of the top and bottom rows',
      () {
        final rng = Random(8);
        for (var i = 0; i < 100; i++) {
          final ticket = buildTicket(rng);
          final corners = cornerNumbers(ticket);
          expect(corners, hasLength(4));
          expect(corners[0], rowNumbers(ticket, 0).first);
          expect(corners[1], rowNumbers(ticket, 0).last);
          expect(corners[2], rowNumbers(ticket, 2).first);
          expect(corners[3], rowNumbers(ticket, 2).last);
        }
      },
    );
  });

  group('setting up', () {
    test('everybody gets a ticket, and no two are the same', () {
      final state = engine.createInitialState(_setup(players: 8));
      expect(state.tickets, hasLength(8));

      final fingerprints = {
        for (final id in state.playerOrder)
          numbersOn(state.ticketOf(id)).join(','),
      };
      expect(fingerprints, hasLength(8));
    });

    test('the bag holds all ninety numbers, once each', () {
      final state = engine.createInitialState(_setup());
      expect(state.bag, hasLength(kMaxNumber));
      expect(state.bag.toSet(), hasLength(kMaxNumber));
      expect(state.called, isEmpty);
    });

    test('the first seat is the caller', () {
      final state = engine.createInitialState(_setup());
      expect(state.callerId, 'p0');
    });

    test('the same seed deals the same tickets', () {
      final a = engine.createInitialState(_setup(seed: 77));
      final b = engine.createInitialState(_setup(seed: 77));
      expect(a.ticketOf('p1'), b.ticketOf('p1'));
      expect(a.bag, b.bag);
    });

    test('refuses a table that is too small or too large', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 13)),
        throwsArgumentError,
      );
    });
  });

  group('calling', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('a call moves one number from the bag to the board', () {
      final state = _apply(base, const CallNumber('p0'));
      expect(state.called, hasLength(1));
      expect(state.bag, hasLength(kMaxNumber - 1));
      expect(state.bag.contains(state.called.single), isFalse);
    });

    test('only the caller may call', () {
      expect(
        _rejection(base, const CallNumber('p2')),
        contains('Only the caller'),
      );
    });

    test('ninety calls empty the bag and no more', () {
      var state = base;
      for (var i = 0; i < kMaxNumber; i++) {
        state = _apply(state, const CallNumber('p0'));
      }
      expect(state.called, hasLength(kMaxNumber));
      expect(state.called.toSet(), hasLength(kMaxNumber));
      expect(
        _rejection(state, const CallNumber('p0')),
        contains('Every number has been called'),
      );
      expect(state.isFinished, isTrue);
    });

    test('a number is never called twice', () {
      var state = base;
      for (var i = 0; i < 50; i++) {
        state = _apply(state, const CallNumber('p0'));
      }
      expect(state.called.toSet(), hasLength(50));
    });
  });

  group('marking', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('you can cross off a number of yours that has been called', () {
      final mine = numbersOn(base.ticketOf('p1'));
      var state = _havingCalled(base, [mine.first]);

      state = _apply(state, ToggleMark(playerId: 'p1', number: mine.first));
      expect(state.marks['p1'], contains(mine.first));

      // And take it back off again.
      state = _apply(state, ToggleMark(playerId: 'p1', number: mine.first));
      expect(state.marks['p1'], isEmpty);
    });

    test('you cannot mark a number that is not on your ticket', () {
      final mine = numbersOn(base.ticketOf('p1')).toSet();
      final notMine = [
        for (var n = 1; n <= kMaxNumber; n++)
          if (!mine.contains(n)) n,
      ].first;

      final state = _havingCalled(base, [notMine]);
      expect(
        _rejection(state, ToggleMark(playerId: 'p1', number: notMine)),
        contains('not on your ticket'),
      );
    });

    test('you cannot mark a number nobody has called', () {
      final mine = numbersOn(base.ticketOf('p1'));
      expect(
        _rejection(base, ToggleMark(playerId: 'p1', number: mine.first)),
        contains('has not been called'),
      );
    });

    test('marking is your own business and nobody else\'s', () {
      final mine = numbersOn(base.ticketOf('p1'));
      var state = _havingCalled(base, [mine.first]);
      state = _apply(state, ToggleMark(playerId: 'p1', number: mine.first));

      expect(state.marks['p0'], isEmpty);
      expect(state.marks['p2'], isEmpty);
    });
  });

  group('claiming', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('a top line comes good once all five are called', () {
      final top = rowNumbers(base.ticketOf('p1'), 0);

      // Four of the five is not enough, and it says how many.
      var state = _havingCalled(base, top.take(4).toList());
      expect(
        _rejection(
          state,
          const ClaimPrize(playerId: 'p1', prize: TambolaPrize.topLine),
        ),
        contains('Only 4 of those 5'),
      );

      state = _havingCalled(base, top);
      state = _apply(
        state,
        const ClaimPrize(playerId: 'p1', prize: TambolaPrize.topLine),
      );
      expect(state.claimed[TambolaPrize.topLine], 'p1');
    });

    test('early five is any five of yours', () {
      final mine = numbersOn(base.ticketOf('p2'));
      var state = _havingCalled(base, mine.take(4).toList());
      expect(
        _rejection(
          state,
          const ClaimPrize(playerId: 'p2', prize: TambolaPrize.earlyFive),
        ),
        contains('Only 4 of your numbers'),
      );

      state = _havingCalled(base, mine.take(5).toList());
      state = _apply(
        state,
        const ClaimPrize(playerId: 'p2', prize: TambolaPrize.earlyFive),
      );
      expect(state.claimed[TambolaPrize.earlyFive], 'p2');
    });

    test('four corners needs the four corners', () {
      final corners = cornerNumbers(base.ticketOf('p3'));
      final state = _havingCalled(base, corners);
      final after = _apply(
        state,
        const ClaimPrize(playerId: 'p3', prize: TambolaPrize.corners),
      );
      expect(after.claimed[TambolaPrize.corners], 'p3');
    });

    test('the full house needs all fifteen and ends the game', () {
      final mine = numbersOn(base.ticketOf('p1'));

      var state = _havingCalled(base, mine.take(14).toList());
      expect(
        _rejection(
          state,
          const ClaimPrize(playerId: 'p1', prize: TambolaPrize.fullHouse),
        ),
        contains('Only 14 of those 15'),
      );

      state = _havingCalled(base, mine);
      state = _apply(
        state,
        const ClaimPrize(playerId: 'p1', prize: TambolaPrize.fullHouse),
      );

      expect(state.winnerId, 'p1');
      expect(engine.isComplete(state), isTrue);
      expect(
        _rejection(state, const CallNumber('p0')),
        contains('game is over'),
      );
    });

    test('a prize can only be won once', () {
      final top1 = rowNumbers(base.ticketOf('p1'), 0);
      final top2 = rowNumbers(base.ticketOf('p2'), 0);

      var state = _havingCalled(base, [...top1, ...top2]);
      state = _apply(
        state,
        const ClaimPrize(playerId: 'p1', prize: TambolaPrize.topLine),
      );

      expect(
        _rejection(
          state,
          const ClaimPrize(playerId: 'p2', prize: TambolaPrize.topLine),
        ),
        contains('already gone'),
      );
    });

    test('a wrong claim costs nothing and can be made again later', () {
      final top = rowNumbers(base.ticketOf('p1'), 0);

      var state = _havingCalled(base, top.take(2).toList());
      engine.applyMove(
        state,
        const ClaimPrize(playerId: 'p1', prize: TambolaPrize.topLine),
      );
      expect(state.claimed, isEmpty, reason: 'nothing changed');

      // The same player, the same prize, once the numbers are there.
      state = _havingCalled(base, top);
      state = _apply(
        state,
        const ClaimPrize(playerId: 'p1', prize: TambolaPrize.topLine),
      );
      expect(state.claimed[TambolaPrize.topLine], 'p1');
    });

    test('forgetting to cross a number off does not cost you the prize', () {
      // The claim is checked against what was called, not against the marks.
      final top = rowNumbers(base.ticketOf('p1'), 0);
      final state = _havingCalled(base, top);

      expect(state.marks['p1'], isEmpty, reason: 'nothing marked at all');
      final after = _apply(
        state,
        const ClaimPrize(playerId: 'p1', prize: TambolaPrize.topLine),
      );
      expect(after.claimed[TambolaPrize.topLine], 'p1');
    });
  });

  group('scoring', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('every prize pays whoever took it', () {
      var state = base.copyWith(
        claimed: const {
          TambolaPrize.earlyFive: 'p2',
          TambolaPrize.topLine: 'p1',
          TambolaPrize.corners: 'p1',
          TambolaPrize.fullHouse: 'p3',
        },
      );

      final scores = engine.roundScores(state);
      expect(
        scores['p1'],
        TambolaPrize.topLine.points + TambolaPrize.corners.points,
      );
      expect(scores['p2'], TambolaPrize.earlyFive.points);
      expect(scores['p3'], TambolaPrize.fullHouse.points);
      expect(scores['p0'], 0);

      state = state;
    });

    test('the full house is worth the most', () {
      for (final prize in TambolaPrize.values) {
        if (prize == TambolaPrize.fullHouse) continue;
        expect(
          TambolaPrize.fullHouse.points,
          greaterThan(prize.points),
          reason: '${prize.label} should not beat the full house',
        );
      }
    });

    test('a game with nothing claimed scores nobody anything', () {
      expect(engine.roundScores(base).values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #3 — the view', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup(players: 6)));

    test('you get your own ticket', () {
      expect(engine.viewFor(base, 'p3').yourTicket, base.ticketOf('p3'));
    });

    test('nobody else\'s ticket is anywhere in the serialised view', () {
      // Substring-searching the JSON is useless here — looking for 7 finds it
      // inside 37 and 70, and inside "numbersLeft": 90. So walk the payload
      // and account for every single integer in it instead.
      final json = engine.viewToJson(engine.viewFor(base, 'p0'));

      final found = <int>[];
      void collect(Object? node) {
        switch (node) {
          case int n:
            found.add(n);
          case List l:
            l.forEach(collect);
          case Map m:
            m.values.forEach(collect);
        }
      }

      collect(json);

      // Every number in the payload has to have a reason to be there: it is
      // on p0's own ticket, it has been called out loud, or it is the count
      // of what is left in the bag.
      final allowed = {
        ...numbersOn(base.ticketOf('p0')),
        ...base.called,
        base.bag.length,
      };
      for (final n in found) {
        expect(
          allowed.contains(n),
          isTrue,
          reason: '$n is in p0\'s payload with no business being there',
        );
      }

      // And p0's fifteen really did travel, so the check above was not
      // quietly passing over an empty payload.
      expect(
        found.toSet().intersection(numbersOn(base.ticketOf('p0')).toSet()),
        hasLength(kTicketNumbers),
      );
    });

    test('the payload carries fifteen numbers, not ninety', () {
      final json = engine.viewToJson(engine.viewFor(base, 'p0'));
      final ticket = json['yourTicket']! as List;
      final count = ticket
          .expand((row) => row as List)
          .where((cell) => cell != null)
          .length;
      expect(count, kTicketNumbers);
      expect(json.containsKey('tickets'), isFalse);
    });

    test('the bag is a count, never a list', () {
      final json = engine.viewToJson(engine.viewFor(base, 'p0'));
      expect(json.containsKey('bag'), isFalse);
      expect(json['numbersLeft'], kMaxNumber);
    });

    test('the order of the bag never leaks, so nobody can read ahead', () {
      // The whole rest of the game is sitting in that list.
      final view = engine.viewFor(base, 'p1');
      final json = engine.viewToJson(view).toString();
      expect(json.contains(base.bag.take(5).join(',')), isFalse);
    });

    test('your marks are yours, and nobody else sees them', () {
      final mine = numbersOn(base.ticketOf('p1'));
      var state = _havingCalled(base, [mine.first]);
      state = _apply(state, ToggleMark(playerId: 'p1', number: mine.first));

      expect(engine.viewFor(state, 'p1').yourMarks, contains(mine.first));
      expect(engine.viewFor(state, 'p2').yourMarks, isEmpty);
    });

    test('called numbers and won prizes are public', () {
      var state = _havingCalled(base, [7, 21, 44]);
      state = state.copyWith(claimed: const {TambolaPrize.earlyFive: 'p2'});

      for (final id in base.playerOrder) {
        final view = engine.viewFor(state, id);
        expect(view.called, [7, 21, 44]);
        expect(view.claimed[TambolaPrize.earlyFive], 'p2');
        expect(view.open, isNot(contains(TambolaPrize.earlyFive)));
      }
    });

    test('only the caller is told they are the caller', () {
      expect(engine.viewFor(base, 'p0').youAreCaller, isTrue);
      expect(engine.viewFor(base, 'p1').youAreCaller, isFalse);
    });
  });

  group('rule #4 — who may send what', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('calling belongs to the caller, whatever the move claims', () {
      // The authority comes from the state, not from the name inside the
      // move — otherwise anybody could name themselves caller and empty the
      // bag while the room was still looking at the last number.
      expect(
        engine.authorityOf(base, const CallNumber('p3')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p0'),
      );
    });

    test('marking and claiming belong to the person named', () {
      expect(
        engine.authorityOf(base, const ToggleMark(playerId: 'p2', number: 5)),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p2'),
      );
      expect(
        engine.authorityOf(
          base,
          const ClaimPrize(playerId: 'p3', prize: TambolaPrize.topLine),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p3'),
      );
    });
  });

  group('the wire format', () {
    late TambolaState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('every move survives a round trip', () {
      final moves = <TambolaMove>[
        const CallNumber('p0'),
        const ToggleMark(playerId: 'p1', number: 37),
        const ClaimPrize(playerId: 'p2', prize: TambolaPrize.bottomLine),
      ];
      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'peekInTheBag'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip, blanks and all', () {
      var state = _havingCalled(base, [3, 19, 55]);
      state = state.copyWith(claimed: const {TambolaPrize.topLine: 'p2'});

      final view = engine.viewFor(state, 'p1');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.yourTicket, view.yourTicket);
      expect(numbersOn(back.yourTicket), hasLength(kTicketNumbers));
      expect(back.called, view.called);
      expect(back.claimed, view.claimed);
      expect(back.open, view.open);
      expect(back.numbersLeft, view.numbersLeft);
    });
  });

  group('a whole game plays out', () {
    test('calling to the end always produces a full house', () {
      // Ninety numbers called means every ticket is complete, so somebody can
      // always claim. If that were ever not true, a ticket would be holding a
      // number that is not in the bag.
      var state = engine.createInitialState(_setup(players: 6, seed: 12));

      for (var i = 0; i < kMaxNumber; i++) {
        state = _apply(state, const CallNumber('p0'));
      }

      for (final id in state.playerOrder) {
        final ticket = state.ticketOf(id);
        expect(
          state.calledCount(numbersOn(ticket)),
          kTicketNumbers,
          reason: '$id has a number that was never in the bag',
        );
      }
    });

    test('the prizes come out in a sensible order over a real game', () {
      var state = engine.createInitialState(_setup(players: 4, seed: 30));
      final order = <TambolaPrize>[];

      for (var i = 0; i < kMaxNumber && state.winnerId == null; i++) {
        state = _apply(state, const CallNumber('p0'));

        // Everybody shouts for anything they can.
        for (final id in state.playerOrder) {
          for (final prize in TambolaPrize.values) {
            if (state.claimed.containsKey(prize)) continue;
            final outcome = engine.applyMove(
              state,
              ClaimPrize(playerId: id, prize: prize),
            );
            if (outcome case MoveAccepted(state: final next)) {
              state = next;
              order.add(prize);
            }
          }
        }
      }

      expect(state.winnerId, isNotNull, reason: 'nobody ever filled a ticket');
      expect(order.first, TambolaPrize.earlyFive);
      expect(order.last, TambolaPrize.fullHouse);
      // Every prize found an owner along the way.
      expect(order.toSet(), TambolaPrize.values.toSet());
    });
  });
}
