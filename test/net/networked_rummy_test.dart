import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/rummy/rummy_cards.dart';
import 'package:no_signal/games/rummy/rummy_controller.dart';
import 'package:no_signal/games/rummy/rummy_engine.dart';
import 'package:no_signal/games/rummy/rummy_state.dart';
import 'package:no_signal/net/client_session.dart';
import 'package:no_signal/net/host_session.dart';
import 'package:no_signal/net/hosted_game.dart';
import 'package:no_signal/net/loopback_transport.dart';

/// Networked rummy, host plus three clients, over a real [Transport].
///
/// Rummy is the worst case for per-player filtering in the whole app: six
/// hands of thirteen, and knowing what somebody is collecting is worth more
/// here than in any other game — it tells you precisely which card never to
/// throw. So these tests count cards in the raw bytes rather than trusting the
/// decoded view.
///
/// One thing is deliberately **not** tested here: a winning declaration. A
/// dealt hand is never a finished hand, and manufacturing one would mean
/// reaching past [HostedGame] into the controller's private state, which is
/// the very thing rule #3 exists to prevent. The win is covered exhaustively
/// in the engine tests; what matters over the wire is that the arrangement
/// arrives intact and that the *host* is the one who judges it.
void main() {
  const engine = RummyEngine();

  late LoopbackNetwork net;
  late HostSession host;
  HostedGame<RummyState, RummyMove, RummyView>? hosted;
  late Map<String, ClientSession> clients;
  late Map<String, RummyView?> views;
  late Map<String, List<Map<String, Object?>>> rawPayloads;
  late Map<String, List<String>> notices;

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<void> openRoom(List<String> names) async {
    net = LoopbackNetwork();
    clients = {};
    views = {};
    rawPayloads = {};
    notices = {};

    host = HostSession(
      net.createNode('host'),
      hostName: 'Ragav',
      maxPlayers: 6,
      roomCode: 'K7NP',
    );
    await host.start();

    for (final name in names) {
      final session = ClientSession(
        net.createNode('peer-$name'),
        playerName: name,
      );
      clients[name] = session;
      views[name] = null;
      rawPayloads[name] = [];
      notices[name] = [];

      session.viewUpdates.listen((update) {
        rawPayloads[name]!.add(update.view);
        views[name] = engine.viewFromJson(update.view);
      });
      session.notices.listen(notices[name]!.add);

      await session.startSearching();
      await settle();
      await session.joinByCode('K7NP');
      await settle();
      await settle();
    }
  }

  void deal({int seed = 42}) {
    hosted = HostedGame(
      host,
      RummyController(
        setup: GameSetup(players: host.players, seed: seed),
      ),
      gameId: 'rummy',
    );
    hosted!.start(seed: seed);
  }

  Future<void> clientMove(String name, RummyMove move) async {
    await clients[name]!.sendMove(
      gameId: 'rummy',
      move: engine.moveToJson(move),
    );
    await settle();
  }

  PlayerId idOf(String name) =>
      host.seats.firstWhere((s) => s.name == name).playerId;

  /// Every card anywhere in a payload — suited ones and printed jokers alike.
  int cardsIn(Map<String, Object?> payload) {
    final text = jsonEncode(payload);
    return '"s":'.allMatches(text).length + '"j":true'.allMatches(text).length;
  }

  /// Walk play round to a named seat.
  Future<void> advanceTo(String name) async {
    final target = idOf(name);
    var guard = 0;
    while (hosted!.hostView.currentPlayer != target && guard++ < 20) {
      final who = hosted!.hostView.currentPlayer;
      final draw = DrawFromDeck(who);
      final discard = Discard(playerId: who, handIndex: 0);

      if (who == hosted!.hostPlayerId) {
        hosted!.submitLocal(draw);
        hosted!.submitLocal(discard);
      } else {
        final seat = host.seats.firstWhere((s) => s.playerId == who);
        await clientMove(seat.name, draw);
        await clientMove(seat.name, discard);
      }
      await settle();
    }
  }

  tearDown(() {
    hosted?.dispose();
    hosted = null;
  });

  group('the deal', () {
    test('everybody gets thirteen and knows everybody has thirteen', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      for (final name in ['Priya', 'Arun', 'Divya']) {
        final view = views[name]!;
        expect(view.yourHand.length, RummyEngine.kHandSize);
        for (final id in view.playerOrder) {
          expect(view.handCounts[id], RummyEngine.kHandSize);
        }
      }
    });

    test('a client gets its own hand and nothing else', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(views[name]!.yourHand, hosted!.viewFor(idOf(name)).yourHand);
      }
    });

    test(
      'the packet holds fifteen cards — a hand, the joker, the open card',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        // Fifty-two cards are dealt out and fifty-odd are still in the deck. If
        // any of them travelled, this number would not be fifteen.
        for (final name in ['Priya', 'Arun', 'Divya']) {
          expect(
            cardsIn(rawPayloads[name]!.last),
            RummyEngine.kHandSize + 2,
            reason: '$name received more than their own hand',
          );
        }
      },
    );

    test('the piles are counts on the wire, never lists', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      for (final name in ['Priya', 'Arun', 'Divya']) {
        final raw = rawPayloads[name]!.last;
        expect(raw.containsKey('drawPile'), isFalse);
        expect(raw.containsKey('openPile'), isFalse);
        expect(raw.containsKey('hands'), isFalse);
        expect(raw['drawPileCount'], isA<int>());
      }
    });

    test('everybody is told the same wild card', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      final wild = hosted!.hostView.wildCard;
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(views[name]!.wildCard, wild);
        expect(views[name]!.wildRank, hosted!.hostView.wildRank);
      }
    });
  });

  group('a turn over the wire', () {
    test('drawing from the deck grows only the drawer\'s hand', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await advanceTo('Priya');

      await clientMove('Priya', DrawFromDeck(idOf('Priya')));

      expect(views['Priya']!.yourHand.length, 14);
      expect(views['Priya']!.hasDrawn, isTrue);
      // The new card is in Priya's packet, and in nobody else's.
      expect(cardsIn(rawPayloads['Priya']!.last), 14 + 2);
      expect(cardsIn(rawPayloads['Arun']!.last), 13 + 2);
      expect(views['Arun']!.hasDrawn, isFalse);
    });

    test('the open pile is public, so taking from it is public', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await advanceTo('Priya');
      final taken = views['Priya']!.openTop;
      expect(taken, isNotNull);

      await clientMove('Priya', DrawFromOpen(idOf('Priya')));

      expect(views['Priya']!.yourHand.last, taken);
      // Everybody watched it go, which is the whole point of the open pile —
      // the card left the top and they all saw which one it was.
      expect(views['Arun']!.openTop, isNot(taken));
    });

    test('only the taker is told which card they cannot throw back', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await advanceTo('Priya');
      await clientMove('Priya', DrawFromOpen(idOf('Priya')));

      expect(views['Priya']!.justTakenIndex, 13);
      // Telling Arun would be telling him where a card sits in a hand that is
      // not his.
      expect(views['Arun']!.justTakenIndex, isNull);
      expect(rawPayloads['Arun']!.last['justTakenIndex'], isNull);
    });

    test('discarding passes the turn and everybody sees the card', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await advanceTo('Priya');
      await clientMove('Priya', DrawFromDeck(idOf('Priya')));

      final thrown = views['Priya']!.yourHand[0];
      await clientMove('Priya', Discard(playerId: idOf('Priya'), handIndex: 0));

      expect(views['Arun']!.openTop, thrown);
      expect(views['Arun']!.currentPlayer, idOf('Arun'));
      expect(views['Priya']!.yourHand.length, 13);
    });
  });

  group('the host does not take a client\'s word for who they are', () {
    test('a client cannot discard out of somebody else\'s hand', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // It is the host's turn, so this move is legal in every way except who
      // is sending it.
      hosted!.submitLocal(DrawFromDeck(hosted!.hostPlayerId));
      await settle();
      final hostHand = hosted!.hostView.yourHand.length;

      await clientMove(
        'Priya',
        Discard(playerId: hosted!.hostPlayerId, handIndex: 0),
      );

      expect(hosted!.hostView.yourHand.length, hostHand);
      expect(hosted!.hostView.currentPlayer, hosted!.hostPlayerId);
      expect(notices['Priya']!.last, contains('not yours'));
    });

    test('a client cannot declare on somebody else\'s behalf', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // The worst forgery available in this game: it would end the round and
      // hand the points to a player who never asked for them.
      await clientMove(
        'Priya',
        Declare(
          playerId: idOf('Arun'),
          discardIndex: 0,
          groups: const [
            [1, 2, 3],
          ],
        ),
      );

      expect(hosted!.isComplete, isFalse);
      expect(notices['Priya']!.last, contains('not yours'));
    });

    test('a client cannot draw into another hand', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clientMove('Priya', DrawFromDeck(idOf('Divya')));

      expect(views['Divya']!.yourHand.length, 13);
      expect(notices['Priya']!.last, contains('not yours'));
    });

    test('moving out of turn is refused on the rules', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Honestly signed — it is simply not their turn. A different check and
      // a different message from the forgery above, deliberately.
      await clientMove('Divya', DrawFromDeck(idOf('Divya')));
      expect(notices['Divya']!.last, contains('Not your turn'));
    });
  });

  group('the host judges the declaration, not the client', () {
    test(
      'an arrangement that does not add up comes back with the reason',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        await advanceTo('Priya');
        await clientMove('Priya', DrawFromDeck(idOf('Priya')));

        // A complete, well-formed declaration covering all thirteen cards in
        // groups of three and four. A dealt hand is never a winning hand, so
        // the host has to work out *why* not and say so.
        await clientMove(
          'Priya',
          Declare(
            playerId: idOf('Priya'),
            discardIndex: 13,
            groups: const [
              [0, 1, 2],
              [3, 4, 5],
              [6, 7, 8],
              [9, 10, 11, 12],
            ],
          ),
        );

        expect(hosted!.isComplete, isFalse);
        expect(views['Priya']!.yourHand.length, 14);

        final complaint = notices['Priya']!.last;
        // Whatever is wrong with it, the client is told in words — and the
        // groups clearly survived the wire, because the host is talking about
        // one of them by number.
        expect(
          complaint.contains('Group') ||
              complaint.contains('run') ||
              complaint.contains('joker'),
          isTrue,
          reason: 'unhelpful refusal: $complaint',
        );
      },
    );

    test('a declaration missing a card is refused', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await advanceTo('Priya');
      await clientMove('Priya', DrawFromDeck(idOf('Priya')));

      await clientMove(
        'Priya',
        Declare(
          playerId: idOf('Priya'),
          discardIndex: 13,
          groups: const [
            [0, 1, 2],
          ],
        ),
      );

      expect(notices['Priya']!.last, contains('have to be in a group'));
      expect(hosted!.isComplete, isFalse);
    });

    test(
      'a declaration naming a card the player does not hold is refused',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        await advanceTo('Priya');
        await clientMove('Priya', DrawFromDeck(idOf('Priya')));

        await clientMove(
          'Priya',
          Declare(
            playerId: idOf('Priya'),
            discardIndex: 13,
            groups: const [
              [0, 1, 500],
            ],
          ),
        );

        expect(notices['Priya']!.last, contains('No card at position 500'));
        expect(hosted!.isComplete, isFalse);
      },
    );

    test('a garbled move does not take the room down', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clients['Priya']!.sendMove(
        gameId: 'rummy',
        move: {'type': 'lookAtTheDeck'},
      );
      await settle();

      expect(notices['Priya']!.last, contains('not understood'));
      // The round carries on.
      expect(hosted!.submitLocal(DrawFromDeck(hosted!.hostPlayerId)), isTrue);
    });
  });

  group('a long round holds together', () {
    test('twenty turns across four devices and no card goes astray', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 3);
      await settle();

      for (var turn = 0; turn < 20; turn++) {
        final who = hosted!.hostView.currentPlayer;
        final draw = turn.isEven
            ? DrawFromDeck(who)
            : (hosted!.hostView.openTop != null
                  ? DrawFromOpen(who)
                  : DrawFromDeck(who));

        if (who == hosted!.hostPlayerId) {
          hosted!.submitLocal(draw);
          // Never throw back what was just taken off the open pile.
          hosted!.submitLocal(Discard(playerId: who, handIndex: 0));
        } else {
          final seat = host.seats.firstWhere((s) => s.playerId == who);
          await clientMove(seat.name, draw);
          await clientMove(seat.name, Discard(playerId: who, handIndex: 0));
        }
        await settle();

        for (final name in ['Priya', 'Arun', 'Divya']) {
          final raw = rawPayloads[name]!.last;
          final held = (raw['handCounts']! as Map)[idOf(name)]! as int;
          final openCards = raw['openTop'] == null ? 0 : 1;
          expect(
            cardsIn(raw),
            held + 1 + openCards,
            reason: '$name saw cards that are not theirs on turn $turn',
          );
        }
      }

      // Everybody still holds thirteen and still agrees whose turn it is.
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(views[name]!.yourHand.length, 13);
        expect(views[name]!.currentPlayer, hosted!.hostView.currentPlayer);
      }
    });
  });

  group('somebody\'s phone gives up', () {
    test('a rejoining player gets their own thirteen back', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      final before = views['Priya']!.yourHand;
      expect(before, hasLength(13));

      net.node('peer-Priya')!.simulateDrop();
      await settle();

      final again = ClientSession(
        net.createNode('peer-Priya-again'),
        playerName: 'Priya',
      );
      RummyView? rejoined;
      Map<String, Object?>? rejoinedRaw;
      again.viewUpdates.listen((u) {
        rejoinedRaw = u.view;
        rejoined = engine.viewFromJson(u.view);
      });

      await again.startSearching();
      await settle();
      await again.joinByCode('K7NP');
      await settle();
      await settle();

      expect(rejoined, isNotNull);
      expect(rejoined!.yourHand, before);
      expect(cardsIn(rejoinedRaw!), 13 + 2);
    });
  });

  group('the wire carries jokers correctly', () {
    test('a printed joker in a hand survives the trip', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);

      // Find a deal where somebody is holding one of the two printed jokers.
      // With four cards in a hundred and six, it happens often enough.
      var seed = 0;
      var found = false;
      for (; seed < 200 && !found; seed++) {
        final probe = engine.createInitialState(
          GameSetup(players: host.players, seed: seed),
        );
        found = probe.playerOrder.any(
          (id) => probe.handOf(id).contains(const PrintedJoker()),
        );
      }
      expect(found, isTrue, reason: 'no seed dealt a printed joker');

      deal(seed: seed - 1);
      await settle();

      // Whoever has it, the card that arrived is a real PrintedJoker and not
      // some half-decoded stand-in.
      final holders = [
        for (final name in ['Priya', 'Arun', 'Divya'])
          if (views[name]!.yourHand.contains(const PrintedJoker())) name,
      ];
      if (holders.isNotEmpty) {
        final hand = views[holders.first]!.yourHand;
        expect(hand.whereType<PrintedJoker>(), isNotEmpty);
        expect(hand, hosted!.viewFor(idOf(holders.first)).yourHand);
      }
    });
  });
}
