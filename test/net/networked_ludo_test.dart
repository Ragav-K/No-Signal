import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/ludo/ludo_controller.dart';
import 'package:no_signal/games/ludo/ludo_engine.dart';
import 'package:no_signal/games/ludo/ludo_state.dart';
import 'package:no_signal/net/client_session.dart';
import 'package:no_signal/net/host_session.dart';
import 'package:no_signal/net/hosted_game.dart';
import 'package:no_signal/net/loopback_transport.dart';

/// Networked Ludo, host plus three clients, over a real [Transport].
///
/// The other networked games hide cards. Ludo hides nothing on the board — and
/// hides one thing completely: the dice. `seed` and `rollCount` between them
/// determine every roll for the rest of the round, so they are the only two
/// numbers in this game that must never cross the wire, and a client asking to
/// roll must not be able to say what came up.
void main() {
  const engine = LudoEngine();

  late LoopbackNetwork net;
  late HostSession host;
  HostedGame<LudoState, LudoMove, LudoView>? hosted;
  late Map<String, ClientSession> clients;
  late Map<String, LudoView?> views;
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
      maxPlayers: 4,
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
      LudoController(
        setup: GameSetup(players: host.players, seed: seed),
      ),
      gameId: 'ludo',
    );
    hosted!.start(seed: seed);
  }

  Future<void> clientMove(String name, LudoMove move) async {
    await clients[name]!.sendMove(
      gameId: 'ludo',
      move: engine.moveToJson(move),
    );
    await settle();
  }

  PlayerId idOf(String name) =>
      host.seats.firstWhere((s) => s.name == name).playerId;

  String nameOf(PlayerId id) =>
      host.seats.firstWhere((s) => s.playerId == id).name;

  /// Play one whole turn for whoever is on it, host or client.
  Future<void> playTurn() async {
    final who = hosted!.hostView.currentPlayer;

    Future<void> send(LudoMove move) async {
      if (who == hosted!.hostPlayerId) {
        hosted!.submitLocal(move);
      } else {
        await clientMove(nameOf(who), move);
      }
      await settle();
    }

    await send(RollDice(who));

    // The roll may have died on the spot — no legal move, turn passed on.
    final after = hosted!.viewFor(who);
    if (after.pendingRoll != null && after.yourLegalMoves.isNotEmpty) {
      await send(
        MoveToken(playerId: who, tokenIndex: after.yourLegalMoves.first),
      );
    }
  }

  tearDown(() {
    hosted?.dispose();
    hosted = null;
  });

  group('setting up', () {
    test('everybody gets a colour and sees the same four', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      final colours = hosted!.hostView.colours;
      expect(colours.values.toSet(), hasLength(4));

      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(views[name]!.colours, colours);
        // And each is told which one is theirs.
        expect(views[name]!.yourColour, colours[idOf(name)]);
      }
    });

    test(
      'all sixteen tokens start in their yards, and everybody sees it',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        for (final name in ['Priya', 'Arun', 'Divya']) {
          final view = views[name]!;
          for (final id in view.playerOrder) {
            expect(view.tokens[id], [kInYard, kInYard, kInYard, kInYard]);
          }
        }
      },
    );
  });

  group('the dice never leaves the host', () {
    test('the seed and the roll counter are not on the wire', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 1234567);
      await settle();

      // Both together are the whole future of the round. Either one alone is
      // no use; the pair is everything.
      for (final name in ['Priya', 'Arun', 'Divya']) {
        final raw = rawPayloads[name]!.last;
        expect(raw.containsKey('seed'), isFalse);
        expect(raw.containsKey('rollCount'), isFalse);
        expect(jsonEncode(raw).contains('1234567'), isFalse);
      }
    });

    test('it stays off the wire after a dozen turns', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 998877);
      await settle();

      for (var i = 0; i < 12; i++) {
        await playTurn();
      }

      for (final name in ['Priya', 'Arun', 'Divya']) {
        for (final raw in rawPayloads[name]!) {
          expect(jsonEncode(raw).contains('998877'), isFalse);
          expect(raw.containsKey('rollCount'), isFalse);
        }
      }
    });

    test('a roll request carries no number for anybody to choose', () async {
      // The whole argument, on the wire rather than in the engine.
      final json = engine.moveToJson(const RollDice('anybody'));
      expect(json.keys.toSet(), {'type', 'playerId'});
      expect(jsonEncode(json).contains('6'), isFalse);
    });

    test('only the player on turn is told what they rolled', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Walk to a client's turn and stop after the roll.
      var guard = 0;
      while (hosted!.hostView.currentPlayer == hosted!.hostPlayerId &&
          guard++ < 20) {
        await playTurn();
      }
      final who = hosted!.hostView.currentPlayer;
      if (who == hosted!.hostPlayerId) return; // never got off the host

      await clientMove(nameOf(who), RollDice(who));

      final roller = views[nameOf(who)]!;
      if (roller.pendingRoll == null) return; // the roll was a dead one

      for (final name in ['Priya', 'Arun', 'Divya']) {
        if (name == nameOf(who)) continue;
        expect(
          views[name]!.pendingRoll,
          isNull,
          reason: '$name was told somebody else\'s roll',
        );
        expect(views[name]!.yourLegalMoves, isEmpty);
      }
    });
  });

  group('the host does not take a client\'s word for who they are', () {
    test('a client cannot roll on somebody else\'s turn', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // It is the host's turn. A forged roll signed as the host would burn
      // their throw — the roll counter only goes one way.
      final before = hosted!.hostView;
      await clientMove('Priya', RollDice(hosted!.hostPlayerId));

      expect(notices['Priya']!.last, contains('not yours'));
      expect(hosted!.hostView.pendingRoll, before.pendingRoll);
      expect(hosted!.hostView.currentPlayer, hosted!.hostPlayerId);
    });

    test('a client cannot move another player\'s token', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clientMove(
        'Priya',
        MoveToken(playerId: idOf('Arun'), tokenIndex: 0),
      );

      expect(notices['Priya']!.last, contains('not yours'));
      expect(views['Arun']!.tokens[idOf('Arun')], [
        kInYard,
        kInYard,
        kInYard,
        kInYard,
      ]);
    });

    test('rolling out of turn is refused on the rules', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Honestly signed, simply not their turn.
      await clientMove('Divya', RollDice(idOf('Divya')));
      expect(notices['Divya']!.last, contains('Not your turn'));
    });

    test('a garbled move does not take the room down', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clients['Priya']!.sendMove(
        gameId: 'ludo',
        move: {'type': 'rollASeven', 'dice': 7},
      );
      await settle();

      expect(notices['Priya']!.last, contains('not understood'));
      expect(hosted!.submitLocal(RollDice(hosted!.hostPlayerId)), isTrue);
    });
  });

  group('a long game holds together', () {
    test('forty turns across four devices, everybody in step', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 17);
      await settle();

      for (var i = 0; i < 40 && !hosted!.isComplete; i++) {
        await playTurn();

        // Sixteen tokens, and every device agrees where all of them are.
        for (final name in ['Priya', 'Arun', 'Divya']) {
          final view = views[name]!;
          expect(view.currentPlayer, hosted!.hostView.currentPlayer);
          for (final id in view.playerOrder) {
            expect(
              view.tokens[id],
              hosted!.viewFor(idOf(name)).tokens[id],
              reason: '$name disagrees about ${nameOf(id)} on turn $i',
            );
          }
        }
      }

      // Something actually happened — tokens came out of yards.
      final out = hosted!.hostView.tokens.values
          .expand((t) => t)
          .where((p) => p != kInYard)
          .length;
      expect(out, greaterThan(0), reason: 'nobody ever rolled a six');
    });
  });

  group('somebody\'s phone gives up', () {
    test(
      'a rejoining player finds the board exactly as they left it',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        for (var i = 0; i < 6; i++) {
          await playTurn();
        }
        final before = hosted!.hostView.tokens;

        net.node('peer-Priya')!.simulateDrop();
        await settle();

        final again = ClientSession(
          net.createNode('peer-Priya-again'),
          playerName: 'Priya',
        );
        LudoView? rejoined;
        again.viewUpdates.listen((u) => rejoined = engine.viewFromJson(u.view));

        await again.startSearching();
        await settle();
        await again.joinByCode('K7NP');
        await settle();
        await settle();

        expect(rejoined, isNotNull);
        for (final id in rejoined!.playerOrder) {
          expect(rejoined!.tokens[id], before[id]);
        }
        // Same seat, same colour.
        expect(rejoined!.yourColour, hosted!.viewFor(idOf('Priya')).yourColour);
      },
    );
  });
}
