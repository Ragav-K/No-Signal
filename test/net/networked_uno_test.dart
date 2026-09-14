import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/net/client_session.dart';
import 'package:no_signal/net/host_session.dart';
import 'package:no_signal/net/hosted_game.dart';
import 'package:no_signal/net/loopback_transport.dart';
import 'package:no_signal/games/uno/uno_controller.dart';
import 'package:no_signal/games/uno/uno_engine.dart';
import 'package:no_signal/games/uno/uno_state.dart';

/// Networked UNO, host plus three clients, over a real [Transport].
///
/// Imposter's secret was one word. UNO's secret is twenty-eight cards plus the
/// order of the deck, and the host is holding all of it in memory while
/// playing its own hand off the same object. If per-player filtering were
/// going to fail anywhere, it would fail here — which is why these tests spend
/// most of their time reading the raw bytes rather than the decoded views.
void main() {
  const engine = UnoEngine();

  late LoopbackNetwork net;
  late HostSession host;
  HostedGame<UnoState, UnoMove, UnoView>? hosted;
  late Map<String, ClientSession> clients;
  late Map<String, UnoView?> views;

  /// Exactly what came down the wire, before decoding.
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
      maxPlayers: 8,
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
      UnoController(
        setup: GameSetup(players: host.players, seed: seed),
      ),
      gameId: 'uno',
    );
    hosted!.start(seed: seed);
  }

  Future<void> clientMove(String name, UnoMove move) async {
    await clients[name]!.sendMove(gameId: 'uno', move: engine.moveToJson(move));
    await settle();
  }

  PlayerId idOf(String name) =>
      host.seats.firstWhere((s) => s.name == name).playerId;

  /// How many cards appear anywhere in a payload, however nested.
  int cardsIn(Map<String, Object?> payload) =>
      '"c":"'.allMatches(jsonEncode(payload)).length;

  tearDown(() {
    hosted?.dispose();
    hosted = null;
  });

  group('the deal', () {
    test(
      'everybody is dealt seven and told what everybody else holds',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        for (final name in ['Priya', 'Arun', 'Divya']) {
          final view = views[name]!;
          expect(view.yourHand.length, UnoEngine.kHandSize);
          // Counts are public. Contents are not.
          for (final id in view.playerOrder) {
            expect(view.handCounts[id], UnoEngine.kHandSize);
          }
        }
      },
    );

    test('a client gets its own hand and nothing else', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(
          views[name]!.yourHand,
          hosted!.viewFor(idOf(name)).yourHand,
          reason: '$name was dealt a different hand than the host thinks',
        );
      }
    });

    test(
      'the packet contains exactly eight cards — a hand and the top card',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        // The strongest statement available: count every card in the raw bytes.
        // Twenty-eight cards are dealt and seventy-two are in the deck; if any
        // of them were riding along in a client's packet, this number would not
        // be eight.
        for (final name in ['Priya', 'Arun', 'Divya']) {
          expect(
            cardsIn(rawPayloads[name]!.last),
            UnoEngine.kHandSize + 1,
            reason: '$name received more cards than their own hand',
          );
        }
      },
    );

    test('the deck is a count on the wire, never a list', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      for (final name in ['Priya', 'Arun', 'Divya']) {
        final raw = rawPayloads[name]!.last;
        expect(raw.containsKey('drawPile'), isFalse);
        expect(raw.containsKey('discardPile'), isFalse);
        expect(raw.containsKey('hands'), isFalse);
        expect(raw['drawPileCount'], isA<int>());
      }
    });

    test('the host hand is never transmitted', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      final hostHand = hosted!.hostView.yourHand;
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(views[name]!.yourHand, isNot(hostHand));
      }
    });
  });

  group('moves travel client to host', () {
    /// Walk the turn round to a named client so they can be made to move.
    Future<void> advanceTo(String name) async {
      final target = idOf(name);
      var guard = 0;
      while (hosted!.hostView.currentPlayer != target && guard++ < 30) {
        final who = hosted!.hostView.currentPlayer;
        final view = hosted!.viewFor(who);
        final playable = view.playableIndices;

        UnoMove move;
        if (playable.isNotEmpty) {
          final card = view.yourHand[playable.first];
          move = PlayCard(
            playerId: who,
            handIndex: playable.first,
            chosenColour: card.isWild ? UnoColour.red : null,
          );
        } else if (!view.hasDrawn) {
          move = DrawCard(who);
        } else {
          move = PassTurn(who);
        }

        if (who == hosted!.hostPlayerId) {
          hosted!.submitLocal(move);
        } else {
          final seat = host.seats.firstWhere((s) => s.playerId == who);
          await clientMove(seat.name, move);
        }
        await settle();
      }
    }

    test('a client playing a card moves the whole table on', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 5);
      await settle();

      await advanceTo('Priya');
      expect(hosted!.hostView.currentPlayer, idOf('Priya'));

      final before = views['Priya']!.yourHand.length;
      final playable = views['Priya']!.playableIndices;

      if (playable.isNotEmpty) {
        final card = views['Priya']!.yourHand[playable.first];
        await clientMove(
          'Priya',
          PlayCard(
            playerId: idOf('Priya'),
            handIndex: playable.first,
            chosenColour: card.isWild ? UnoColour.blue : null,
          ),
        );

        expect(views['Priya']!.yourHand.length, before - 1);
        // And everybody else was told the count changed, without being told
        // which card left the hand.
        expect(views['Arun']!.handCounts[idOf('Priya')], before - 1);
        expect(cardsIn(rawPayloads['Arun']!.last), 7 + 1);
      }
    });

    test(
      'a client drawing keeps the turn and grows only their own hand',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal(seed: 11);
        await settle();

        await advanceTo('Arun');
        final before = views['Arun']!.yourHand.length;

        await clientMove('Arun', DrawCard(idOf('Arun')));

        expect(views['Arun']!.yourHand.length, before + 1);
        expect(views['Arun']!.hasDrawn, isTrue);
        expect(hosted!.hostView.currentPlayer, idOf('Arun'));
        // The drawn card is in Arun's packet and in nobody else's.
        expect(cardsIn(rawPayloads['Arun']!.last), before + 1 + 1);
        expect(cardsIn(rawPayloads['Divya']!.last), 7 + 1);
      },
    );
  });

  group('the host does not take a client\'s word for who they are', () {
    test('a client cannot play a card out of somebody else\'s hand', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 5);
      await settle();

      // The host is on turn, so a forged move signed as the host is legal in
      // every respect except who sent it. This is the whole reason
      // `authorityOf` exists — in Imposter the same forgery wasted a vote;
      // here it plays a card the sender cannot even see.
      final hostHandBefore = hosted!.hostView.yourHand.length;
      final playable = hosted!.hostView.playableIndices;
      expect(playable, isNotEmpty, reason: 'seed gave the host no legal play');

      await clientMove(
        'Priya',
        PlayCard(playerId: hosted!.hostPlayerId, handIndex: playable.first),
      );

      expect(hosted!.hostView.yourHand.length, hostHandBefore);
      expect(hosted!.hostView.currentPlayer, hosted!.hostPlayerId);
      expect(notices['Priya']!.last, contains('not yours'));
    });

    test('a client cannot draw into another player\'s hand', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      final before = views['Arun']!.yourHand.length;
      await clientMove('Priya', DrawCard(idOf('Arun')));

      expect(views['Arun']!.yourHand.length, before);
      expect(notices['Priya']!.last, contains('not yours'));
    });

    test(
      'a client cannot catch somebody on another player\'s behalf',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        await clientMove(
          'Priya',
          CatchUno(callerId: idOf('Arun'), targetId: idOf('Divya')),
        );

        expect(notices['Priya']!.last, contains('not yours'));
      },
    );

    test(
      'playing out of turn is refused on the rules, not the signature',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        // Honestly signed, but it is the host's turn. Two different checks, two
        // different messages — worth keeping distinct so a real bug does not
        // hide behind a cheating message.
        await clientMove(
          'Divya',
          PlayCard(playerId: idOf('Divya'), handIndex: 0),
        );

        expect(notices['Divya']!.last, contains('Not your turn'));
      },
    );

    test('a garbled move does not take the room down', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clients['Priya']!.sendMove(
        gameId: 'uno',
        move: {'type': 'stealTheDeck'},
      );
      await settle();

      expect(notices['Priya']!.last, contains('not understood'));

      // The round is untouched and still playable.
      expect(hosted!.hostView.currentPlayer, hosted!.hostPlayerId);
      final playable = hosted!.hostView.playableIndices;
      if (playable.isNotEmpty) {
        expect(
          hosted!.submitLocal(
            PlayCard(
              playerId: hosted!.hostPlayerId,
              handIndex: playable.first,
              chosenColour: UnoColour.red,
            ),
          ),
          isTrue,
        );
      }
    });
  });

  group('a whole round over the wire', () {
    test(
      'four devices play to a winner and nobody sees a card they should not',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal(seed: 3);
        await settle();

        var turns = 0;
        while (!hosted!.isComplete && turns < 500) {
          turns++;
          final who = hosted!.hostView.currentPlayer;
          final view = hosted!.viewFor(who);
          final playable = view.playableIndices;

          UnoMove move;
          if (playable.isNotEmpty) {
            final card = view.yourHand[playable.first];
            move = PlayCard(
              playerId: who,
              handIndex: playable.first,
              chosenColour: card.isWild ? UnoColour.green : null,
              callUno: view.yourHand.length == 2,
            );
          } else if (!view.hasDrawn) {
            move = DrawCard(who);
          } else {
            move = PassTurn(who);
          }

          if (who == hosted!.hostPlayerId) {
            hosted!.submitLocal(move);
          } else {
            final seat = host.seats.firstWhere((s) => s.playerId == who);
            await clientMove(seat.name, move);
          }
          await settle();

          // The invariant, checked on every single turn of a real networked
          // round: a client's packet never carries more cards than that client
          // is holding, plus the one card face up on the table.
          for (final name in ['Priya', 'Arun', 'Divya']) {
            final raw = rawPayloads[name]!.last;
            expect(
              cardsIn(raw),
              // The hand, plus the one card face up that everybody can see.
              ((raw['handCounts']! as Map)[idOf(name)]! as int) + 1,
              reason: '$name saw cards that are not theirs on turn $turns',
            );
          }
        }

        expect(hosted!.isComplete, isTrue);

        final winner = hosted!.hostView.winnerId;
        expect(winner, isNotNull);

        // Everybody agrees on who won.
        for (final name in ['Priya', 'Arun', 'Divya']) {
          expect(views[name]!.phase, UnoPhase.finished);
          expect(views[name]!.winnerId, winner);
        }

        // And the winner scored, once.
        final scores = hosted!.roundScores;
        expect(
          scores[winner]! > 0 || scores.values.every((v) => v == 0),
          isTrue,
        );
      },
    );
  });

  group('somebody\'s phone gives up', () {
    test(
      'a rejoining player gets their own hand back, not a fresh one',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        final before = views['Priya']!.yourHand;
        expect(before, isNotEmpty);

        net.node('peer-Priya')!.simulateDrop();
        await settle();

        // Same name, new endpoint — exactly what Nearby does after a reconnect.
        final again = ClientSession(
          net.createNode('peer-Priya-again'),
          playerName: 'Priya',
        );
        UnoView? rejoined;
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

        // Caught up without having to make a move, holding the same cards.
        expect(rejoined, isNotNull);
        expect(rejoined!.yourHand, before);
        // And still only their own.
        expect(cardsIn(rejoinedRaw!), before.length + 1);
      },
    );
  });
}
