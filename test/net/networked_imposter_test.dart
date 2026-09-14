import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/imposter/imposter_controller.dart';
import 'package:no_signal/games/imposter/imposter_engine.dart';
import 'package:no_signal/games/imposter/imposter_state.dart';
import 'package:no_signal/net/client_session.dart';
import 'package:no_signal/net/host_session.dart';
import 'package:no_signal/net/hosted_game.dart';
import 'package:no_signal/net/loopback_transport.dart';

/// A complete networked Imposter round, host plus three clients, played end to
/// end over a real [Transport] implementation.
///
/// This is the Step 9 pipeline test the plan asked for, and the reason it can
/// exist at all is architecture rule #2: `LoopbackTransport` satisfies the same
/// interface as `NearbyTransport`, so everything above the radio — the
/// protocol, the roster, `HostedGame`, the engine, the per-player filtering —
/// is exercised for real on a laptop with no phones.
///
/// What it cannot prove is whether Bluetooth discovery works. That needs two
/// devices and is the only thing left.
void main() {
  const engine = ImposterEngine();

  late LoopbackNetwork net;
  late HostSession host;
  HostedGame<ImposterState, ImposterMove, ImposterView>? hosted;
  late Map<String, ClientSession> clients;
  late Map<String, ImposterView?> latestViews;
  late Map<String, List<String>> notices;

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// Stand up a host and [names.length] clients, all joined and seated.
  Future<void> openRoom(List<String> names) async {
    net = LoopbackNetwork();
    clients = {};
    latestViews = {};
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
      latestViews[name] = null;
      notices[name] = [];

      // Decode exactly the way ImposterClientScreen does.
      session.viewUpdates.listen((update) {
        latestViews[name] = engine.viewFromJson(update.view);
      });
      session.notices.listen(notices[name]!.add);

      await session.startSearching();
      await settle();
      await session.joinByCode('K7NP');
      await settle();
      await settle();
    }
  }

  /// Deal a round. [seed] picks who the imposter is.
  void deal({int seed = 42}) {
    hosted = HostedGame(
      host,
      ImposterController(
        setup: GameSetup(players: host.players, seed: seed),
      ),
      gameId: 'imposter',
    );
    hosted!.start(seed: seed);
  }

  /// A client asks the host to apply a move, exactly as its screen would.
  Future<void> clientMove(String name, ImposterMove move) async {
    await clients[name]!.sendMove(
      gameId: 'imposter',
      move: engine.moveToJson(move),
    );
    await settle();
  }

  PlayerId idOf(String name) =>
      host.seats.firstWhere((s) => s.name == name).playerId;

  tearDown(() {
    hosted?.dispose();
    hosted = null;
  });

  group('dealing over the wire', () {
    test('every client is handed a word, and only their own', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Everyone got something.
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(latestViews[name], isNotNull, reason: '$name got no view');
        expect(latestViews[name]!.yourWord, isNotEmpty);
      }

      // And it matches what the host thinks they should have.
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(
          latestViews[name]!.yourWord,
          hosted!.viewFor(idOf(name)).yourWord,
        );
      }
    });

    test('nobody is told who the imposter is', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      for (final name in ['Priya', 'Arun', 'Divya']) {
        final view = latestViews[name]!;
        expect(view.imposterId, isNull);
        expect(view.realWord, isNull);
        expect(view.decoyWord, isNull);
        expect(view.imposterCaught, isNull);
      }
    });

    test('the imposter is not told they are the imposter', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Find whichever client happens to hold the odd word.
      final words = {
        for (final name in ['Priya', 'Arun', 'Divya'])
          name: latestViews[name]!.yourWord,
      };
      final counts = <String, int>{};
      for (final w in [...words.values, hosted!.hostView.yourWord]) {
        counts[w] = (counts[w] ?? 0) + 1;
      }
      final oddWord = counts.entries.firstWhere((e) => e.value == 1).key;

      // Whoever has it, their view is shaped exactly like everyone else's.
      final odd = words.entries.where((e) => e.value == oddWord);
      if (odd.isNotEmpty) {
        final view = latestViews[odd.first.key]!;
        expect(view.imposterId, isNull);
        expect(view.phase, ImposterPhase.reveal);
      }
    });

    test('the host word is never sent to anybody', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);

      // Find a deal where the *host* is the imposter, so the host's word is
      // the one nobody else should ever hold. If the host's view were being
      // transmitted, a client would end up with the decoy.
      var seed = 0;
      for (; seed < 1000; seed++) {
        final probe = engine.createInitialState(
          GameSetup(players: host.players, seed: seed),
        );
        if (probe.imposterId == host.hostPlayerId) break;
      }

      deal(seed: seed);
      await settle();

      final hostWord = hosted!.hostView.yourWord;

      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(
          latestViews[name]!.yourWord,
          isNot(hostWord),
          reason: '$name received the host decoy word',
        );
      }
    });
  });

  group('moves travel client to host', () {
    test('a client reveal advances the shared state', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      expect(hosted!.hostView.revealedCount, 0);

      await clientMove('Priya', MarkRevealed(idOf('Priya')));

      expect(hosted!.hostView.revealedCount, 1);
      // And everybody was told.
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(latestViews[name]!.revealedCount, 1);
      }
      expect(latestViews['Priya']!.youHaveRevealed, isTrue);
      expect(latestViews['Arun']!.youHaveRevealed, isFalse);
    });

    test('the host move and a client move take the same path', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Host reveals locally.
      hosted!.submitLocal(MarkRevealed(hosted!.hostPlayerId));
      await settle();
      expect(hosted!.hostView.revealedCount, 1);

      // Clients reveal over the radio. Same counter, same engine.
      await clientMove('Priya', MarkRevealed(idOf('Priya')));
      await clientMove('Arun', MarkRevealed(idOf('Arun')));
      await clientMove('Divya', MarkRevealed(idOf('Divya')));

      expect(hosted!.hostView.revealedCount, 4);
      expect(hosted!.hostView.phase, ImposterPhase.describe);
      for (final name in ['Priya', 'Arun', 'Divya']) {
        expect(latestViews[name]!.phase, ImposterPhase.describe);
      }
    });

    test('an illegal client move is refused and explained', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clientMove('Priya', MarkRevealed(idOf('Priya')));
      // Same player, again.
      await clientMove('Priya', MarkRevealed(idOf('Priya')));

      expect(hosted!.hostView.revealedCount, 1, reason: 'not double counted');
      expect(notices['Priya'], isNotEmpty);
      expect(notices['Priya']!.last, contains('already seen'));
    });

    test('a client cannot skip a phase the host has not reached', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Voting before anyone has even looked at their word.
      await clientMove(
        'Priya',
        CastVote(voterId: idOf('Priya'), accusedId: idOf('Arun')),
      );

      expect(hosted!.hostView.phase, ImposterPhase.reveal);
      expect(notices['Priya'], isNotEmpty);
    });

    test('a client cannot vote as somebody else', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      hosted!.submitLocal(MarkRevealed(hosted!.hostPlayerId));
      for (final n in ['Priya', 'Arun', 'Divya']) {
        await clientMove(n, MarkRevealed(idOf(n)));
      }
      hosted!.submitLocal(const StartDiscussion());
      hosted!.submitLocal(const StartVoting());
      await settle();

      // Priya sends a vote signed as Arun. The move is well formed and legal
      // for this phase — the only thing wrong with it is who sent it, which
      // the host learns by comparing the connection's seat against
      // `engine.authorityOf`.
      await clientMove(
        'Priya',
        CastVote(voterId: idOf('Arun'), accusedId: idOf('Divya')),
      );

      expect(hosted!.hostView.votesCast, 0);
      expect(notices['Priya']!.last, contains('not yours'));

      // The honest version of the same move still works, so the check refuses
      // the forgery rather than the player.
      await clientMove(
        'Priya',
        CastVote(voterId: idOf('Priya'), accusedId: idOf('Divya')),
      );
      expect(hosted!.hostView.votesCast, 1);
    });

    test(
      'a client cannot mark somebody else as having seen their word',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        // Marking other people revealed would let one impatient player skip
        // the whole reveal phase before anybody had looked at their word.
        await clientMove('Priya', MarkRevealed(idOf('Arun')));

        expect(hosted!.hostView.revealedCount, 0);
        expect(notices['Priya']!.last, contains('not yours'));
      },
    );

    test('a client cannot drive the phase controls', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      hosted!.submitLocal(MarkRevealed(hosted!.hostPlayerId));
      for (final n in ['Priya', 'Arun', 'Divya']) {
        await clientMove(n, MarkRevealed(idOf(n)));
      }
      expect(hosted!.hostView.phase, ImposterPhase.describe);

      // An imposter whose clue landed badly would love to be able to do this:
      // cut the argument short and get straight to a rushed vote.
      await clientMove('Priya', const StartDiscussion());

      expect(hosted!.hostView.phase, ImposterPhase.describe);
      expect(notices['Priya']!.last, contains('Only the host'));

      // The host, sending the identical move, is obeyed.
      hosted!.submitLocal(const StartDiscussion());
      expect(hosted!.hostView.phase, ImposterPhase.discuss);
    });

    test('a refused move leaves the sender with a correct view', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await clientMove('Priya', MarkRevealed(idOf('Arun')));
      await settle();

      // Refusing is not enough — the client that tried is also the client most
      // likely to be confused, so it gets the truth pushed back at it.
      expect(latestViews['Priya']!.phase, ImposterPhase.reveal);
      expect(latestViews['Priya']!.revealedCount, 0);
      expect(latestViews['Priya']!.youHaveRevealed, isFalse);
    });
  });

  group('a full round, four players', () {
    test('plays from deal to result with everyone in step', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal(seed: 7);
      await settle();

      // Reveal: everyone looks.
      hosted!.submitLocal(MarkRevealed(hosted!.hostPlayerId));
      for (final n in ['Priya', 'Arun', 'Divya']) {
        await clientMove(n, MarkRevealed(idOf(n)));
      }
      expect(hosted!.hostView.phase, ImposterPhase.describe);

      // Clues, then discussion — host-only controls.
      hosted!.submitLocal(const StartDiscussion());
      await settle();
      expect(latestViews['Arun']!.phase, ImposterPhase.discuss);

      hosted!.submitLocal(const StartVoting());
      await settle();
      expect(latestViews['Divya']!.phase, ImposterPhase.vote);

      // Everybody votes for Arun from their own device.
      final arun = idOf('Arun');
      hosted!.submitLocal(
        CastVote(voterId: hosted!.hostPlayerId, accusedId: arun),
      );
      await clientMove(
        'Priya',
        CastVote(voterId: idOf('Priya'), accusedId: arun),
      );
      await clientMove(
        'Divya',
        CastVote(voterId: idOf('Divya'), accusedId: arun),
      );
      await clientMove(
        'Arun',
        CastVote(voterId: arun, accusedId: idOf('Priya')),
      );

      // Round over, on every device.
      expect(hosted!.isComplete, isTrue);
      expect(hosted!.hostView.phase, ImposterPhase.result);

      for (final name in ['Priya', 'Arun', 'Divya']) {
        final view = latestViews[name]!;
        expect(view.phase, ImposterPhase.result);
        // Now — and only now — everybody learns the answer.
        expect(view.imposterId, isNotNull);
        expect(view.realWord, isNotNull);
        expect(view.decoyWord, isNotNull);
        expect(view.votedOut, arun);
      }

      // And everyone was told the same story.
      final answers = {
        for (final name in ['Priya', 'Arun', 'Divya'])
          latestViews[name]!.imposterId,
      };
      expect(answers, hasLength(1));
      expect(answers.single, hosted!.hostView.imposterId);

      expect(hosted!.roundScores, isNotEmpty);
    });
  });

  group('dropping out mid-round', () {
    test(
      'a disconnected player stops receiving views, and the rest carry on',
      () async {
        await openRoom(['Priya', 'Arun', 'Divya']);
        deal();
        await settle();

        net.node('peer-Priya')!.simulateDrop();
        await settle();

        final priyaBefore = latestViews['Priya'];

        hosted!.submitLocal(MarkRevealed(hosted!.hostPlayerId));
        await settle();

        // Priya's screen is frozen where it was; nobody crashed.
        expect(latestViews['Priya'], same(priyaBefore));
        expect(latestViews['Arun']!.revealedCount, 1);
        expect(hosted!.hostView.revealedCount, 1);
      },
    );

    test('a rejoining player is caught up immediately', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Get the round moving, then drop Priya.
      hosted!.submitLocal(MarkRevealed(hosted!.hostPlayerId));
      await clientMove('Arun', MarkRevealed(idOf('Arun')));
      await settle();

      net.node('peer-Priya')!.simulateDrop();
      await settle();

      // Same name, new device — the roster hands back the same seat.
      final back = ClientSession(
        net.createNode('peer-Priya-2'),
        playerName: 'Priya',
      );
      ImposterView? rejoinedView;
      back.viewUpdates.listen((u) {
        rejoinedView = engine.viewFromJson(u.view);
      });

      await back.startSearching();
      await settle();
      await back.joinByCode('K7NP');
      await settle();
      await settle();

      expect(back.myPlayerId, idOf('Priya'), reason: 'same seat');
      // The lobby change alone pushes the current view — no move needed.
      expect(rejoinedView, isNotNull);
      expect(rejoinedView!.revealedCount, 2);
      expect(rejoinedView!.yourWord, hosted!.viewFor(idOf('Priya')).yourWord);
    });
  });

  group('the wire itself', () {
    test('a garbled move is refused without taking the host down', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      // Straight onto the transport, bypassing the engine's encoder.
      await net.node('peer-Priya')!.send('host', {
        'type': 'move',
        'gameId': 'imposter',
        'move': {'type': 'not-a-real-move'},
      });
      await settle();

      expect(notices['Priya']!.last, contains('not understood'));

      // Still fully working.
      await clientMove('Priya', MarkRevealed(idOf('Priya')));
      expect(hosted!.hostView.revealedCount, 1);
    });

    test('a move for a different game is ignored', () async {
      await openRoom(['Priya', 'Arun', 'Divya']);
      deal();
      await settle();

      await net.node('peer-Priya')!.send('host', {
        'type': 'move',
        'gameId': 'spyfall',
        'move': {'type': 'markRevealed', 'playerId': idOf('Priya')},
      });
      await settle();

      expect(hosted!.hostView.revealedCount, 0);
    });
  });
}
