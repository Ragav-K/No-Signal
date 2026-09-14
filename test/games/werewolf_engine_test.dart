import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/werewolf/werewolf_engine.dart';
import 'package:no_signal/games/werewolf/werewolf_state.dart';

const engine = WerewolfEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 7, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

WerewolfState _apply(WerewolfState s, WerewolfMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

/// Everyone looks at their role, which opens the first night.
WerewolfState _revealAll(WerewolfState s) {
  var next = s;
  for (final id in next.playerOrder) {
    next = _apply(next, MarkRoleSeen(id));
  }
  return next;
}

/// Every living wolf nominates [target].
WerewolfState _wolvesPick(WerewolfState s, PlayerId target) {
  var next = s;
  for (final wolf in next.livingWolves) {
    if (next.phase != WerewolfPhase.nightWolves) break;
    next = _apply(next, WolfNominate(wolfId: wolf, targetId: target));
  }
  return next;
}

/// Walk the seer and doctor through the night if they are awake.
WerewolfState _finishNight(
  WerewolfState s, {
  PlayerId? seerLooksAt,
  PlayerId? doctorSaves,
}) {
  var next = s;

  if (next.phase == WerewolfPhase.nightSeer) {
    final target =
        seerLooksAt ?? next.livingPlayers.firstWhere((id) => id != next.seerId);
    next = _apply(next, SeerInspect(target));
  }

  if (next.phase == WerewolfPhase.nightDoctor) {
    final target =
        doctorSaves ??
        next.livingPlayers.firstWhere((id) => id != next.previousDoctorTarget);
    next = _apply(next, DoctorProtect(target));
  }

  return next;
}

/// Everyone alive votes for [target] (the accused votes for someone else).
WerewolfState _villageLynches(WerewolfState s, PlayerId target) {
  var next = s;
  for (final id in next.livingPlayers) {
    if (next.phase != WerewolfPhase.dayVote) break;
    final accused = id == target
        ? next.livingPlayers.firstWhere((o) => o != id)
        : target;
    next = _apply(next, LynchVote(voterId: id, accusedId: accused));
  }
  return next;
}

void main() {
  group('dealing', () {
    test('needs seven players', () {
      expect(
        () => engine.createInitialState(_setup(players: 6)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 7)),
        returnsNormally,
      );
    });

    test('wolf counts follow the table sizes', () {
      expect(WerewolfEngine.wolvesFor(7), 2);
      expect(WerewolfEngine.wolvesFor(8), 2);
      expect(WerewolfEngine.wolvesFor(9), 3);
      expect(WerewolfEngine.wolvesFor(12), 3);
      expect(WerewolfEngine.wolvesFor(13), 4);
    });

    test('deals the right number of wolves, one seer, one doctor', () {
      for (final count in [7, 9, 13]) {
        final s = engine.createInitialState(_setup(players: count));

        expect(s.allWolves, hasLength(WerewolfEngine.wolvesFor(count)));
        expect(s.playersWithRole(WerewolfRole.seer), hasLength(1));
        expect(s.playersWithRole(WerewolfRole.doctor), hasLength(1));
        expect(s.roles.length, count);
      }
    });

    test('every player gets exactly one role and starts alive', () {
      final s = engine.createInitialState(_setup(players: 9));

      for (final id in s.playerOrder) {
        expect(s.roles.containsKey(id), isTrue);
        expect(s.isAlive(id), isTrue);
      }
    });

    test('roles move around between deals', () {
      final wolfSets = {
        for (var seed = 0; seed < 30; seed++)
          engine.createInitialState(_setup(seed: seed)).allWolves.join(','),
      };
      expect(wolfSets.length, greaterThan(5));
    });

    test('the same seed deals the same roles', () {
      final a = engine.createInitialState(_setup(seed: 4));
      final b = engine.createInitialState(_setup(seed: 4));
      expect(a.roles, b.roles);
    });
  });

  group('night order', () {
    test(
      'reveal advances to the first night only when everyone has looked',
      () {
        var s = engine.createInitialState(_setup(players: 7));
        for (var i = 0; i < 6; i++) {
          s = _apply(s, MarkRoleSeen('p$i'));
          expect(s.phase, WerewolfPhase.reveal);
        }
        s = _apply(s, const MarkRoleSeen('p6'));
        expect(s.phase, WerewolfPhase.nightWolves);
      },
    );

    test('wolves -> seer -> doctor -> morning', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      expect(s.phase, WerewolfPhase.nightWolves);

      final victim = s.livingVillagers.first;
      s = _wolvesPick(s, victim);
      expect(s.phase, WerewolfPhase.nightSeer);

      s = _apply(s, SeerInspect(s.livingWolves.first));
      expect(s.phase, WerewolfPhase.nightDoctor);

      s = _apply(s, DoctorProtect(s.livingPlayers.last));
      expect(s.phase, WerewolfPhase.dayAnnounce);
    });

    test('a dead seer is skipped', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 9)));
      final seer = s.seerId!;

      // Night one: eat the seer.
      s = _wolvesPick(s, seer);
      s = _finishNight(s, doctorSaves: s.livingWolves.first);
      expect(s.lastNightDeaths, [seer]);

      s = _apply(s, const AcknowledgeDay());
      s = _villageLynches(s, s.livingVillagers.first);
      s = _apply(s, const AcknowledgeLynch());

      // Night two: the seer is gone, so the wolves hand straight to the doctor.
      expect(s.phase, WerewolfPhase.nightWolves);
      s = _wolvesPick(s, s.livingVillagers.first);
      expect(s.phase, WerewolfPhase.nightDoctor);
    });

    test('only living wolves nominate, and only on non-wolves', () {
      final s = _revealAll(engine.createInitialState(_setup()));
      final wolf = s.livingWolves.first;
      final villager = s.livingVillagers.first;

      expect(
        engine.applyMove(s, WolfNominate(wolfId: villager, targetId: wolf)),
        isA<MoveRejected<WerewolfState>>(),
      );

      if (s.livingWolves.length > 1) {
        expect(
          engine.applyMove(
            s,
            WolfNominate(wolfId: wolf, targetId: s.livingWolves[1]),
          ),
          isA<MoveRejected<WerewolfState>>(),
        );
      }

      final voted = _apply(s, WolfNominate(wolfId: wolf, targetId: villager));
      expect(
        engine.applyMove(voted, WolfNominate(wolfId: wolf, targetId: villager)),
        isA<MoveRejected<WerewolfState>>(),
      );
    });

    test('split wolf nominations resolve by plurality', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 9)));
      final wolves = s.livingWolves;
      final targets = s.livingVillagers;

      // Three wolves: two pick the first villager, one picks the second.
      s = _apply(s, WolfNominate(wolfId: wolves[0], targetId: targets[0]));
      s = _apply(s, WolfNominate(wolfId: wolves[1], targetId: targets[0]));
      s = _apply(s, WolfNominate(wolfId: wolves[2], targetId: targets[1]));

      expect(s.wolfChoice, targets[0]);
    });
  });

  group('the doctor', () {
    test('a saved victim survives the night', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      final victim = s.livingVillagers.first;

      s = _wolvesPick(s, victim);
      s = _finishNight(s, doctorSaves: victim);

      expect(s.lastNightDeaths, isEmpty);
      expect(s.isAlive(victim), isTrue);
    });

    test('an unsaved victim dies', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      final victim = s.livingVillagers.first;
      final other = s.livingVillagers.last;

      s = _wolvesPick(s, victim);
      s = _finishNight(s, doctorSaves: other);

      expect(s.lastNightDeaths, [victim]);
      expect(s.isAlive(victim), isFalse);
    });

    test('cannot protect the same person two nights running', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 9)));
      final saved = s.livingVillagers.first;
      final victim = s.livingVillagers[1];

      s = _wolvesPick(s, victim);
      s = _finishNight(s, doctorSaves: saved);
      s = _apply(s, const AcknowledgeDay());
      s = _villageLynches(s, s.livingVillagers.last);
      s = _apply(s, const AcknowledgeLynch());

      s = _wolvesPick(s, s.livingVillagers.first);
      if (s.phase == WerewolfPhase.nightSeer) {
        s = _apply(s, SeerInspect(s.livingWolves.first));
      }

      expect(s.phase, WerewolfPhase.nightDoctor);
      // Otherwise the doctor parks on one person and nobody can ever be killed.
      expect(
        engine.applyMove(s, DoctorProtect(saved)),
        isA<MoveRejected<WerewolfState>>(),
      );
    });
  });

  group('the seer', () {
    test('learns whether a target is a wolf, and remembers', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      final wolf = s.livingWolves.first;
      final villager = s.livingVillagers.firstWhere((id) => id != s.seerId);

      s = _wolvesPick(s, s.livingVillagers.last);
      s = _apply(s, SeerInspect(wolf));
      expect(s.seerFindings[wolf], isTrue);

      s = _finishNight(s);
      s = _apply(s, const AcknowledgeDay());
      s = _villageLynches(s, villager);
      s = _apply(s, const AcknowledgeLynch());

      // Findings persist across nights — it's a notebook, not a flash of light.
      expect(s.seerFindings[wolf], isTrue);
    });

    test('cannot inspect themselves', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      s = _wolvesPick(s, s.livingVillagers.last);

      expect(
        engine.applyMove(s, SeerInspect(s.seerId!)),
        isA<MoveRejected<WerewolfState>>(),
      );
    });
  });

  group('the day', () {
    test('a plurality lynches, and the role is revealed', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      s = _wolvesPick(s, s.livingVillagers.first);
      s = _finishNight(s);
      s = _apply(s, const AcknowledgeDay());

      final target = s.livingVillagers.first;
      s = _villageLynches(s, target);

      expect(s.phase, WerewolfPhase.dayResult);
      expect(s.lastLynched, target);
      expect(s.isAlive(target), isFalse);
      expect(engine.viewFor(s, 'p0').lastLynchedRole, s.roleOf(target));
    });

    test('a tied vote lynches nobody', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 8)));
      s = _wolvesPick(s, s.livingVillagers.first);
      s = _finishNight(s);
      s = _apply(s, const AcknowledgeDay());

      // Seven alive after one death; split 3/3 with one odd vote elsewhere.
      final living = s.livingPlayers;
      final a = living[0];
      final b = living[1];
      final c = living[2];

      s = _apply(s, LynchVote(voterId: living[0], accusedId: b));
      s = _apply(s, LynchVote(voterId: living[1], accusedId: a));
      s = _apply(s, LynchVote(voterId: living[2], accusedId: b));
      s = _apply(s, LynchVote(voterId: living[3], accusedId: a));
      s = _apply(s, LynchVote(voterId: living[4], accusedId: b));
      s = _apply(s, LynchVote(voterId: living[5], accusedId: a));
      s = _apply(s, LynchVote(voterId: living[6], accusedId: c));

      expect(s.dayTally[a], 3);
      expect(s.dayTally[b], 3);
      expect(s.lynchChoice, isNull);
      expect(s.lastLynched, isNull);
      expect(s.livingPlayers.length, living.length, reason: 'nobody died');
    });

    test('the dead do not vote and cannot be voted for', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      final victim = s.livingVillagers.first;
      s = _wolvesPick(s, victim);
      s = _finishNight(s, doctorSaves: s.livingVillagers.last);
      s = _apply(s, const AcknowledgeDay());

      expect(
        engine.applyMove(
          s,
          LynchVote(voterId: victim, accusedId: s.livingPlayers.first),
        ),
        isA<MoveRejected<WerewolfState>>(),
      );
      expect(
        engine.applyMove(
          s,
          LynchVote(voterId: s.livingPlayers.first, accusedId: victim),
        ),
        isA<MoveRejected<WerewolfState>>(),
      );
    });

    test('you cannot vote for yourself or vote twice', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      s = _wolvesPick(s, s.livingVillagers.first);
      s = _finishNight(s);
      s = _apply(s, const AcknowledgeDay());

      final voter = s.livingPlayers.first;
      final other = s.livingPlayers[1];

      expect(
        engine.applyMove(s, LynchVote(voterId: voter, accusedId: voter)),
        isA<MoveRejected<WerewolfState>>(),
      );

      final voted = _apply(s, LynchVote(voterId: voter, accusedId: other));
      expect(
        engine.applyMove(voted, LynchVote(voterId: voter, accusedId: other)),
        isA<MoveRejected<WerewolfState>>(),
      );
    });
  });

  group('winning', () {
    test('the village wins when the last wolf is lynched', () {
      // Drive a game where the village lynches every wolf in turn.
      var s = _revealAll(engine.createInitialState(_setup(players: 7)));

      while (engine.isComplete(s) == false) {
        if (s.phase == WerewolfPhase.nightWolves) {
          s = _wolvesPick(s, s.livingVillagers.first);
          s = _finishNight(s);
        }
        if (s.phase == WerewolfPhase.dayAnnounce) {
          s = _apply(s, const AcknowledgeDay());
        }
        if (s.phase == WerewolfPhase.dayVote) {
          final wolf = s.livingWolves.isEmpty
              ? s.livingVillagers.first
              : s.livingWolves.first;
          s = _villageLynches(s, wolf);
        }
        if (s.phase == WerewolfPhase.dayResult) {
          s = _apply(s, const AcknowledgeLynch());
        }
      }

      expect(s.winner, WerewolfWinner.village);
      expect(s.livingWolves, isEmpty);
    });

    test('wolves win on parity, without needing to kill everyone', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 7)));

      // Village lynches its own every day; wolves eat every night.
      while (engine.isComplete(s) == false) {
        if (s.phase == WerewolfPhase.nightWolves) {
          s = _wolvesPick(s, s.livingVillagers.first);
          s = _finishNight(s, doctorSaves: s.livingWolves.first);
        }
        if (s.phase == WerewolfPhase.dayAnnounce) {
          s = _apply(s, const AcknowledgeDay());
        }
        if (s.phase == WerewolfPhase.dayVote) {
          s = _villageLynches(s, s.livingVillagers.first);
        }
        if (s.phase == WerewolfPhase.dayResult) {
          s = _apply(s, const AcknowledgeLynch());
        }
      }

      expect(s.winner, WerewolfWinner.wolves);
      expect(s.livingPlayers, isNotEmpty, reason: 'parity, not extinction');
      expect(
        s.livingWolves.length,
        greaterThanOrEqualTo(s.livingVillagers.length),
      );
    });

    test('everyone on the winning side scores, dead or alive', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 7)));
      final wolves = s.allWolves.toSet();

      while (engine.isComplete(s) == false) {
        if (s.phase == WerewolfPhase.nightWolves) {
          s = _wolvesPick(s, s.livingVillagers.first);
          s = _finishNight(s);
        }
        if (s.phase == WerewolfPhase.dayAnnounce) {
          s = _apply(s, const AcknowledgeDay());
        }
        if (s.phase == WerewolfPhase.dayVote) {
          final wolf = s.livingWolves.isEmpty
              ? s.livingVillagers.first
              : s.livingWolves.first;
          s = _villageLynches(s, wolf);
        }
        if (s.phase == WerewolfPhase.dayResult) {
          s = _apply(s, const AcknowledgeLynch());
        }
      }

      final scores = engine.roundScores(s);
      // The village won; every villager scores whether they survived or not.
      for (final id in s.playerOrder) {
        if (wolves.contains(id)) {
          expect(scores.containsKey(id), isFalse);
        } else {
          expect(scores[id], WerewolfEngine.kWinnerPoints);
        }
      }
    });

    test('no score while the game is running', () {
      final s = _revealAll(engine.createInitialState(_setup()));
      expect(engine.roundScores(s), isEmpty);
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('a player sees their own role and nobody else\'s', () {
      final s = engine.createInitialState(_setup(players: 9));

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.yourRole, s.roleOf(id));
        expect(view.allRoles, isNull);
      }
    });

    test('wolves know each other; nobody else gets a list at all', () {
      final s = engine.createInitialState(_setup(players: 9));

      for (final wolf in s.allWolves) {
        final view = engine.viewFor(s, wolf);
        expect(view.fellowWolves, isNotNull);
        expect(view.fellowWolves, isNot(contains(wolf)));
        expect(
          view.fellowWolves!.toSet(),
          s.allWolves.where((id) => id != wolf).toSet(),
        );
      }

      for (final id in s.playerOrder.where((i) => !s.allWolves.contains(i))) {
        // Null, not empty — an empty list would claim "there are no wolves".
        expect(engine.viewFor(s, id).fellowWolves, isNull);
      }
    });

    test('only the seer carries findings', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      final wolf = s.livingWolves.first;
      s = _wolvesPick(s, s.livingVillagers.last);
      s = _apply(s, SeerInspect(wolf));

      expect(engine.viewFor(s, s.seerId!).yourFindings, {wolf: true});

      for (final id in s.playerOrder.where((i) => i != s.seerId)) {
        expect(engine.viewFor(s, id).yourFindings, isNull);
      }
    });

    test('deaths and the living list are public', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      final victim = s.livingVillagers.first;
      s = _wolvesPick(s, victim);
      s = _finishNight(s, doctorSaves: s.livingVillagers.last);

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.lastNightDeaths, [victim]);
        expect(view.deadPlayers, contains(victim));
      }
    });

    test('all roles are revealed only once the game is over', () {
      var s = _revealAll(engine.createInitialState(_setup()));
      s = _wolvesPick(s, s.livingVillagers.first);
      s = _finishNight(s);

      expect(engine.viewFor(s, 'p0').allRoles, isNull);

      while (engine.isComplete(s) == false) {
        if (s.phase == WerewolfPhase.nightWolves) {
          s = _wolvesPick(s, s.livingVillagers.first);
          s = _finishNight(s);
        }
        if (s.phase == WerewolfPhase.dayAnnounce) {
          s = _apply(s, const AcknowledgeDay());
        }
        if (s.phase == WerewolfPhase.dayVote) {
          final wolf = s.livingWolves.isEmpty
              ? s.livingVillagers.first
              : s.livingWolves.first;
          s = _villageLynches(s, wolf);
        }
        if (s.phase == WerewolfPhase.dayResult) {
          s = _apply(s, const AcknowledgeLynch());
        }
      }

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).allRoles, s.roles);
        expect(engine.viewFor(s, id).winner, s.winner);
      }
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = engine.createInitialState(_setup());
      engine.applyMove(s, const MarkRoleSeen('p0'));

      expect(s.revealed, isEmpty);
      expect(s.phase, WerewolfPhase.reveal);
    });

    test('the same moves replay identically', () {
      WerewolfState run() {
        var s = _revealAll(engine.createInitialState(_setup(seed: 21)));
        s = _wolvesPick(s, s.livingVillagers.first);
        return _finishNight(s);
      }

      final a = run();
      final b = run();
      expect(a.lastNightDeaths, b.lastNightDeaths);
      expect(a.alive, b.alive);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <WerewolfMove>[
        const MarkRoleSeen('p1'),
        const WolfNominate(wolfId: 'p0', targetId: 'p3'),
        const SeerInspect('p2'),
        const DoctorProtect('p4'),
        const AcknowledgeDay(),
        const LynchVote(voterId: 'p1', accusedId: 'p5'),
        const AcknowledgeLynch(),
      ]) {
        expect(
          engine.moveToJson(engine.moveFromJson(engine.moveToJson(m))),
          engine.moveToJson(m),
        );
      }
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });

    test('a villager view round-trips with its nulls intact', () {
      final s = engine.createInitialState(_setup(players: 9));
      final villager = s.playersWithRole(WerewolfRole.villager).first;

      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(s, villager)),
      );

      expect(back.yourRole, WerewolfRole.villager);
      expect(back.fellowWolves, isNull);
      expect(back.yourFindings, isNull);
      expect(back.allRoles, isNull);
    });

    test('a wolf view round-trips with the pack intact', () {
      final s = engine.createInitialState(_setup(players: 9));
      final wolf = s.allWolves.first;

      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(s, wolf)),
      );

      expect(back.yourRole, WerewolfRole.werewolf);
      expect(back.fellowWolves!.toSet(), s.allWolves.toSet()..remove(wolf));
    });
  });
}
