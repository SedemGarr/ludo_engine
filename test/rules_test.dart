import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

List<(int, int)> targets(List<LegalMove> moves) => [for (final m in moves) (m.piece, m.to)];

void main() {
  group('leaving base', () {
    test('needs a six', () {
      final s = position([human(0), human(1)]);
      expect(legalMoves(s, 5), isEmpty);
      expect(targets(legalMoves(s, 6)), [(0, 0), (1, 0), (2, 0), (3, 0)]);
    });

    test('is blocked by an own piece on the start', () {
      final s = position([
        human(0, pieces: [0, b, b, b]),
        human(1),
      ]);
      expect(targets(legalMoves(s, 6)), [(0, 6)]);
    });

    test('captures an enemy on the start', () {
      // Colour 1 at its progress 39 stands on ring 0, colour 0's start.
      final s = position([
        human(0),
        human(1, pieces: [39, b, b, b]),
      ]);
      final m = legalMoves(s, 6).first;
      expect(m.kind, MoveKind.leaveBase);
      expect(m.captures, [const PieceRef(1, 0)]);
    });
  });

  group('forward', () {
    test('cannot land on an own piece without stacking', () {
      final s = position([
        human(0, pieces: [3, 5, b, b]),
        human(1),
      ]);
      expect(targets(legalMoves(s, 2)), [(1, 7)]);
      final stacked = position([
        human(0, pieces: [3, 5, b, b]),
        human(1),
      ], rules: const RuleSet(startAssist: false, stacking: true));
      expect(targets(legalMoves(stacked, 2)), [(0, 5), (1, 7)]);
    });

    test('needs the exact roll home unless the rule is off', () {
      final s = position([
        human(0, pieces: [53, h, h, h]),
        human(1),
      ]);
      expect(legalMoves(s, 4), isEmpty);
      expect(targets(legalMoves(s, 3)), [(0, h)]);
      final loose = position([
        human(0, pieces: [53, h, h, h]),
        human(1),
      ], rules: const RuleSet(startAssist: false, exactRollHome: false));
      expect(targets(legalMoves(loose, 6)), [(0, h)]);
    });

    test('captures on landing, but not on a safe square when the rule is on', () {
      // Colour 0 progress 8 is ring 8; colour 1 progress 47 is ring 8 too.
      final seats = [
        human(0, pieces: [4, b, b, b]),
        human(1, pieces: [47, b, b, b]),
      ];
      expect(legalMoves(position(seats), 4).single.captures, [const PieceRef(1, 0)]);
      final safe = position(seats, rules: const RuleSet(startAssist: false, safeSquares: true));
      expect(legalMoves(safe, 4).single.captures, isEmpty);
    });

    test('pieces in the home stretch are safe from everyone', () {
      final s = position([
        human(0, pieces: [52, b, b, b]),
        human(1, pieces: [10, b, b, b]),
      ]);
      expect(AiPlayer.threats(s, 52), 0);
    });
  });

  group('backward captures', () {
    test('a backward move is only legal as a capture', () {
      final s = position([
        human(0, pieces: [10, b, b, b]),
        human(1),
      ]);
      expect(legalMoves(s, 3).where((m) => m.isBackward), isEmpty);
    });

    test('capture behind on the ring', () {
      // Colour 0 progress 7 = ring 7; colour 1 progress 46 = ring 7.
      final s = position([
        human(0, pieces: [10, b, b, b]),
        human(1, pieces: [46, b, b, b]),
      ]);
      final back = legalMoves(s, 3).where((m) => m.isBackward).single;
      expect(back.to, 7);
      expect(back.captures, [const PieceRef(1, 0)]);
    });

    test('crossing the start means going round again, not skipping a lap', () {
      // Colour 0 at progress 1, rolls 4: lands 3 behind its start, cell 8.
      // Colour 3 progress 10 is ring 49.
      final s = position([
        human(0, pieces: [1, b, b, b]),
        human(3, pieces: [10, b, b, b]),
      ]);
      final back = legalMoves(s, 4).where((m) => m.isBackward).single;
      expect(back.to, -3);
      expect(BoardGeometry.cellOf(0, back.to), 8);
      // From there a six passes back through the start, not into the stretch.
      final after = position([
        human(0, pieces: [-3, b, b, b]),
        human(3),
      ]);
      expect(legalMoves(after, 6).where((m) => m.piece == 0).single.to, 3);
    });

    test('backward kicks chain further behind the start', () {
      // Colour 0 two behind its start (ring 50); colour 3 progress 8 is ring 47.
      final s = position([
        human(0, pieces: [-2, b, b, b]),
        human(3, pieces: [8, b, b, b]),
      ]);
      final back = legalMoves(s, 3).where((m) => m.isBackward).single;
      expect(back.to, -5);
      expect(back.captures, [const PieceRef(1, 0)]);
    });

    test('never backward out of the home stretch', () {
      // Colour 0 at 53 (in its stretch), rolls 4: 49 is ring 49, where
      // colour 3's piece stands, but the stretch is a one-way street.
      final s = position([
        human(0, pieces: [53, b, b, b]),
        human(3, pieces: [10, b, b, b]),
      ]);
      expect(legalMoves(s, 4).where((m) => m.isBackward), isEmpty);
    });

    test('an own piece blocks a backward kick by cell, not by number', () {
      // Colour 0's second piece at 49 is the cell three behind its start.
      final s = position([
        human(0, pieces: [1, 49, b, b]),
        human(3, pieces: [10, b, b, b]),
      ]);
      expect(legalMoves(s, 4).where((m) => m.isBackward), isEmpty);
    });

    test('one step behind the start is its own position', () {
      // Colour 3 progress 12 is ring 51, the cell just behind colour 0's start.
      final s = position([
        human(0, pieces: [2, b, b, b]),
        human(3, pieces: [12, b, b, b]),
      ]);
      final back = legalMoves(s, 3).where((m) => m.isBackward).single;
      expect(back.to, Progress.behindStart);
      expect(BoardGeometry.cellOf(0, back.to), 6);
      // And from there, forward rolls lead back through the start.
      expect(BoardGeometry.hops(0, Progress.behindStart, 1), [21, 36]);
    });

    test('can be switched off', () {
      final s = position([
        human(0, pieces: [10, b, b, b]),
        human(1, pieces: [46, b, b, b]),
      ], rules: const RuleSet(startAssist: false, backwardCaptures: false));
      expect(legalMoves(s, 3).where((m) => m.isBackward), isEmpty);
    });
  });

  group('turns', () {
    test('no moves passes the turn, except on a six', () {
      final s = position([human(0), human(1)]);
      final r = Engine.apply(s, const RollAction(0), rolls([3]));
      expect(r.state.turn, 1);
      expect(r.events.map((e) => e.runtimeType), [Rolled, NoMoves, TurnChanged]);
    });

    test('a six earns another roll', () {
      final s = position([
        human(0, pieces: [10, b, b, b]),
        human(1),
      ]);
      var r = Engine.apply(s, const RollAction(0), rolls([6]));
      expect(r.state.phase, Phase.move);
      r = Engine.apply(r.state, const MoveAction(0, piece: 0, to: 16), rolls([]));
      expect(r.state.turn, 0);
      expect((r.events.last as TurnChanged).extraTurn, isTrue);
    });

    test('start assist makes the first roll a six, without drawing randomness', () {
      final s = Engine.newGame(rules: const RuleSet(), seats: [human(0), human(1)]);
      final r = Engine.apply(s, const RollAction(0), rolls([]));
      expect((r.events.first as Rolled).value, 6);
      expect((r.events.first as Rolled).assisted, isTrue);
    });

    test('catch-up assist works on its own (old bug #7)', () {
      final s = position(
        [
          human(0, pieces: [b, h, h, h]),
          human(1),
        ],
        rules: const RuleSet(startAssist: false, catchUpAssist: true),
      ).replaceSeat(0, human(0, pieces: [b, h, h, h]).copyWith(stats: const SeatStats(rolls: 9)));
      final r = Engine.apply(s, const RollAction(0), rolls([]));
      expect((r.events.first as Rolled).value, 6);
    });

    test('three sixes forfeits the turn when the rule is on', () {
      var s = position([
        human(0, pieces: [10, b, b, b]),
        human(1),
      ], rules: const RuleSet(startAssist: false, threeSixesForfeit: true));
      final rng = rolls([6, 6, 6]);
      for (var i = 0; i < 2; i++) {
        s = Engine.apply(s, const RollAction(0), rng).state;
        final m = Engine.currentMoves(s).first;
        s = Engine.apply(s, MoveAction(0, piece: m.piece, to: m.to), rng).state;
      }
      final r = Engine.apply(s, const RollAction(0), rng);
      expect(r.events.whereType<Forfeited>(), hasLength(1));
      expect(r.state.turn, 1);
    });

    test('capture sends the victim to base and counts it', () {
      final s = position([
        human(0, pieces: [4, b, b, b]),
        bot(1, pieces: [47, b, b, b]),
      ], die: 4);
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 8), rolls([]));
      expect(r.state.seats[1].pieces[0], Progress.base);
      expect(r.state.seats[0].stats.kicks, 1);
      expect(r.state.seats[1].stats.kicked, 1);
      // The kicked adaptive computer player gets meaner.
      expect(r.state.seats[1].reputation, -1);
      expect(r.events.whereType<Captured>().single.from, 47);
    });

    test('passing up a kick is counted', () {
      final s = position([
        human(0, pieces: [4, 20, b, b]),
        human(1, pieces: [47, b, b, b]),
      ], die: 4);
      final r = Engine.apply(s, const MoveAction(0, piece: 1, to: 24), rolls([]));
      expect(r.state.seats[0].stats.missedKicks, 1);
      expect(r.state.seats[0].reputation, 1);
    });

    test('rejects acting out of turn and illegal moves', () {
      final s = position([
        human(0, pieces: [10, b, b, b]),
        human(1),
      ], die: 3);
      expect(
        () => Engine.apply(s, const RollAction(1), rolls([1])),
        throwsA(isA<IllegalActionException>()),
      );
      expect(
        () => Engine.apply(s, const RollAction(0), rolls([1])),
        throwsA(isA<IllegalActionException>()),
      );
      expect(
        () => Engine.apply(s, const MoveAction(0, piece: 0, to: 12), rolls([])),
        throwsA(isA<IllegalActionException>()),
      );
    });
  });

  group('finishing', () {
    test('a player finishes once, and the game ends with one left', () {
      final s = position([
        human(0, pieces: [55, h, h, h]),
        human(1, pieces: [10, b, b, b]),
      ], die: 1);
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: h), rolls([]));
      expect(r.state.isOver, isTrue);
      expect(r.state.finishOrder, [0, 1]);
      expect(r.events.whereType<PlayerFinished>().single.place, 1);
      expect(r.events.last, isA<GameEnded>());
    });

    test('ends when the last human finishes, ranking the rest by progress', () {
      final s = position([
        human(0, pieces: [55, h, h, h]),
        bot(1, pieces: [5, b, b, b]),
        bot(2, pieces: [40, 30, b, b]),
      ], die: 1);
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: h), rolls([]));
      expect(r.state.finishOrder, [0, 2, 1]);
    });

    test('finished players are skipped', () {
      final s = position([
        human(0, pieces: [10, b, b, b]),
        human(1, pieces: [h, h, h, h]),
        human(2, pieces: [10, b, b, b]),
      ]).copyWith(finishOrder: [1]);
      final r = Engine.apply(s, const RollAction(0), rolls([1]));
      final m = Engine.currentMoves(r.state).single;
      final r2 = Engine.apply(r.state, MoveAction(0, piece: m.piece, to: m.to), rolls([]));
      expect(r2.state.turn, 2);
    });
  });

  test('state round-trips through JSON', () {
    final s = position([
      human(0, pieces: [4, -1, 55, h]),
      bot(2, personality: Personality.vicious),
    ], die: 3).copyWith(finishOrder: [1], seq: 7);
    final copy = GameState.fromJson(s.toJson());
    expect(copy.toJson(), s.toJson());
  });
}
