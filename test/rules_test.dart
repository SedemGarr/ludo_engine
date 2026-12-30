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
      ], rules: const RuleSet(startAssist: false, stacking: false));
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
      ], rules: const RuleSet(startAssist: false, stacking: false));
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

    test('come out, roll a two, kick back, and home is a six away', () {
      // Colour 3 progress 11 is ring 50, where colour 0 turns for home.
      final s = position([
        human(0, pieces: [0, b, b, b]),
        human(3, pieces: [11, b, b, b]),
      ], die: 2);
      final back = Engine.currentMoves(s).where((m) => m.isBackward).single;
      expect(back.to, Progress.lastRing);
      expect(back.landing, -2);
      final r = Engine.apply(s, MoveAction(0, piece: 0, to: back.to, roll: back.roll), rolls([]));
      expect(r.state.seats[1].pieces[0], Progress.base);
      // It walks back past its start, not round the board.
      expect(r.events.whereType<Moved>().single.hops, [6, 7]);
      expect(legalMoves(r.state.copyWith(turn: 0), 6).first.reachesHome, isTrue);
    });

    test('further behind the start is further from home', () {
      // Colour 0 at progress 1, rolls 4: ring 49, where colour 3's 10 is.
      final s = position([
        human(0, pieces: [1, b, b, b]),
        human(3, pieces: [10, b, b, b]),
      ]);
      expect(legalMoves(s, 4).where((m) => m.isBackward).single.to, 49);
    });

    test('a piece a 0.3 game left behind its start still plays', () {
      final s = position([
        human(0, pieces: [-2, b, b, b]),
        human(3, pieces: [8, b, b, b]),
      ]);
      final back = legalMoves(s, 3).where((m) => m.isBackward).single;
      expect(back.to, 47);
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
      ], rules: const RuleSet(startAssist: false, stacking: false));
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
      ], rules: const RuleSet(startAssist: false, bankSixes: false));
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

    test('catch-up assist leaves the die alone when the start is blocked', () {
      // Colour 2's 26 is colour 0's start: a wall there keeps colour 0 in.
      GameState at(int progress) => position([
        human(0),
        human(2, pieces: [progress, progress, b, b]),
      ], rules: const RuleSet(startAssist: false, catchUpAssist: true, bankSixes: false));
      final blocked = Engine.apply(at(26), const RollAction(0), rolls([3]));
      expect((blocked.events.first as Rolled).assisted, isFalse);
      expect(blocked.state.turn, 1);

      final open = Engine.apply(at(25), const RollAction(0), rolls([]));
      expect((open.events.first as Rolled).assisted, isTrue);
    });

    test('three sixes forfeits the turn when the rule is on', () {
      var s = position([
        human(0, pieces: [10, b, b, b]),
        human(1),
      ], rules: const RuleSet(startAssist: false, threeSixesForfeit: true, bankSixes: false));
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

  group('walls', () {
    // Colour 1 progress 46 is ring 7.
    GameState wall(int from, {int size = 2, RuleSet rules = const RuleSet(startAssist: false)}) =>
        position([
          human(0, pieces: [from, b, b, b]),
          human(1, pieces: [for (var i = 0; i < 4; i++) i < size ? 46 : b]),
        ], rules: rules);

    test("can't be landed on or passed", () {
      expect(legalMoves(wall(5), 1), hasLength(1));
      expect(legalMoves(wall(5), 2), isEmpty);
      expect(legalMoves(wall(5), 5), isEmpty);
      expect(legalMoves(wall(5, size: 1), 2).single.isCapture, isTrue);
      expect(legalMoves(wall(5, size: 1), 5), hasLength(1));
    });

    test("can't be kicked or passed backwards", () {
      expect(legalMoves(wall(10), 3).where((m) => m.isBackward), isEmpty);
      final beyond = position([
        human(0, pieces: [10, b, b, b]),
        human(1, pieces: [46, 46, b, b]),
        human(2, pieces: [31, b, b, b]), // ring 5
      ]);
      expect(legalMoves(beyond, 5).where((m) => m.isBackward), isEmpty);
    });

    test('on your start, it keeps your pieces in base', () {
      final s = position([
        human(0),
        human(1, pieces: [39, 39, b, b]),
      ]);
      expect(legalMoves(s, 6), isEmpty);
    });

    test("can't be kicked from across the arm", () {
      // Colour 1's 47 is ring 8, straight across from ring 14.
      List<LegalMove> roll2(List<int> theirs) => legalMoves(
        position([
          human(0, pieces: [12, b, b, b]),
          human(1, pieces: theirs),
        ], rules: const RuleSet(startAssist: false, sideKicks: true)),
        2,
      );
      expect(roll2([47, b, b, b]).first.sideKicks, hasLength(1));
      final past = roll2([47, 47, b, b]).single;
      expect(past.captures, isEmpty);
      expect(past.to, 14, reason: 'it lands as usual, and stays on its side');
    });

    test("in a home column, a raider can't kick or pass it", () {
      const rules = RuleSet(startAssist: false, homeKicks: true);
      // Colour 1 turns home at ring 11, colour 0's progress 11.
      GameState column(List<int> theirs) => position([
        human(0, pieces: [10, b, b, b]),
        human(1, pieces: theirs),
      ], rules: rules);
      expect(legalMoves(column([52, b, b, b]), 3).any((m) => m.isHomeKick), isTrue);
      expect(legalMoves(column([52, 52, b, b]), 3).any((m) => m.isHomeKick), isFalse);
      expect(legalMoves(column([51, 51, 52, b]), 3).any((m) => m.isHomeKick), isFalse);
    });

    group('of your own', () {
      GameState own(List<int> pieces, {RuleSet rules = const RuleSet(startAssist: false)}) =>
          position([human(0, pieces: pieces), human(1)], rules: rules);
      List<int> movers(GameState s, int roll) => [for (final m in legalMoves(s, roll)) m.piece];

      test("can be joined, but your other pieces can't pass it", () {
        final s = own([5, 7, 7, b]);
        expect(targets(legalMoves(s, 2)), contains((0, 7)));
        expect(movers(s, 1), [0, 1, 2]);
        expect(movers(s, 5), [1, 2], reason: 'its own pieces move off freely');
      });

      test('one piece alone stops nothing', () {
        expect(movers(own([5, 7, b, b]), 5), [0, 1]);
      });

      test('can be joined coming out of base', () {
        expect(targets(legalMoves(own([0, 0, b, b]), 6)), containsAll([(2, 0), (3, 0)]));
      });

      test("can't be passed in the home column, on the way home", () {
        expect(movers(own([51, 53, 53, b]), 5), isEmpty);
        expect(movers(own([51, 53, h, b]), 5), [0]);
      });

      test("can't be passed backwards to kick", () {
        // Colour 1's 46 is ring 7.
        List<LegalMove> back(List<int> mine) => [
          ...legalMoves(
            position([
              human(0, pieces: mine),
              human(1, pieces: [46, b, b, b]),
            ]),
            3,
          ).where((m) => m.isBackward),
        ];
        expect(back([10, 9, b, b]), hasLength(1));
        expect(back([10, 9, 9, b]), isEmpty);
      });

      test("lets you through with the rule off, and in games saved before it", () {
        const off = RuleSet(startAssist: false, wallsStopOwn: false);
        expect(movers(own([5, 7, 7, b], rules: off), 5), [0, 1, 2]);
        final json = own([5, 7, 7, b]).toJson();
        final old = GameState.fromJson({
          ...json,
          'rules': {...json['rules']! as Map<String, Object?>}..remove('wallsStopOwn'),
        });
        expect(movers(old, 5), [0, 1, 2]);
        expect(movers(GameState.fromJson(json), 5), [1, 2]);
      });

      test("shields what's beyond it from the pieces behind", () {
        // Colour 0's 10 is colour 1's 49.
        int threats(List<int> theirs) => AiPlayer.threats(
          position([
            human(0, pieces: [10, b, b, b]),
            human(1, pieces: theirs),
          ], rules: const RuleSet(startAssist: false, backwardCaptures: false)),
          10,
        );
        expect(threats([45, 47, b, b]), 2);
        expect(threats([45, 47, 47, b]), 2, reason: 'the two in the wall, not the one behind');
      });
    });

    test('only with stacking on', () {
      const off = RuleSet(startAssist: false, stacking: false);
      expect(legalMoves(wall(5, rules: off), 2).single.captures, hasLength(2));
    });
  });

  group('keeping sixes', () {
    GameState start(List<int> pieces, {RuleSet rules = const RuleSet(startAssist: false)}) =>
        position([human(0, pieces: pieces), human(1)], rules: rules);

    GameState rollAll(GameState s, List<int> values) {
      final rng = rolls(values);
      for (final _ in values) {
        s = Engine.apply(s, RollAction(s.turn), rng).state;
      }
      return s;
    }

    test('a six is rolled again before anything moves', () {
      final r = Engine.apply(start([10, b, b, b]), const RollAction(0), rolls([6]));
      expect(r.events.map((e) => e.runtimeType), [Rolled, RollAgain]);
      expect(r.state.phase, Phase.roll);
      expect(r.state.dice, [6]);
      expect(Engine.currentMoves(r.state), isEmpty);
    });

    test('rolls are spent in any order, on any pieces', () {
      var s = rollAll(start([10, b, b, b]), [6, 6, 3]);
      expect(s.phase, Phase.move);
      expect(s.dice, [6, 6, 3]);
      s = Engine.apply(s, const MoveAction(0, piece: 0, to: 13, roll: 3), rolls([])).state;
      expect(s.dice, [6, 6]);
      expect(s.turn, 0);
      s = Engine.apply(s, const MoveAction(0, piece: 1, to: 0, roll: 6), rolls([])).state;
      final end = Engine.apply(s, const MoveAction(0, piece: 1, to: 6, roll: 6), rolls([]));
      expect(end.state.turn, 1, reason: 'the sixes were already rolled for');
      expect(end.state.dice, isEmpty);
      expect(end.state.seats[0].pieces, [13, 6, b, b]);
    });

    test("a roll you don't hold is refused", () {
      final s = rollAll(start([10, b, b, b]), [6, 3]);
      expect(
        () => Engine.apply(s, const MoveAction(0, piece: 0, to: 13, roll: 6), rolls([])),
        throwsA(isA<IllegalActionException>()),
      );
    });

    test('a six opens the way for the roll after it', () {
      final s = rollAll(start([b, b, b, b]), [6, 2]);
      expect({for (final m in Engine.currentMoves(s)) m.roll}, {6});
      final out = Engine.apply(s, const MoveAction(0, piece: 0, to: 0), rolls([])).state;
      expect(Engine.currentMoves(out).single.roll, 2);
    });

    test('rolls nothing can use end the turn', () {
      final s = rollAll(start([54, h, h, h]), [6, 1]);
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 55), rolls([]));
      expect(r.events.map((e) => e.runtimeType), [Moved, NoMoves, TurnChanged]);
      expect(r.state.dice, isEmpty);
    });

    test('passing gives up every roll', () {
      final r = Engine.apply(rollAll(start([10, b, b, b]), [6, 3]), const PassAction(0), rolls([]));
      expect(r.state.turn, 1);
      expect(r.state.dice, isEmpty);
    });

    test('a third six loses the lot, with that rule on', () {
      const rules = RuleSet(startAssist: false, threeSixesForfeit: true);
      final s = rollAll(start([10, b, b, b], rules: rules), [6, 6, 6]);
      expect(s.turn, 1);
      expect(s.dice, isEmpty);
    });

    test('help out of base is one six, not a stream of them', () {
      const rules = RuleSet(startAssist: false, catchUpAssist: true);
      final s = rollAll(start([b, b, b, b], rules: rules), [5, 5]..removeLast());
      expect(s.dice, [6]);
      expect(Engine.apply(s, const RollAction(0), rolls([5])).state.dice, [6, 5]);
    });

    test('a roll earned by a kick joins the rolls in hand', () {
      const rules = RuleSet(startAssist: false, extraTurnOnCapture: true);
      var s = position([
        human(0, pieces: [4, b, b, b]),
        human(1, pieces: [47, b, b, b]), // ring 8
      ], rules: rules);
      s = rollAll(s, [6, 4]);
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 8), rolls([]));
      expect(r.events.last, isA<RollAgain>());
      expect(r.state.phase, Phase.roll);
      expect(Engine.apply(r.state, const RollAction(0), rolls([2])).state.dice, [6, 2]);
    });

    test('a kick left for the next roll is not passed up', () {
      var s = position([
        human(0, pieces: [4, 20, b, b]),
        human(1, pieces: [47, b, b, b]),
      ]);
      s = rollAll(s, [6, 4]);
      s = Engine.apply(s, const MoveAction(0, piece: 1, to: 26), rolls([])).state;
      expect(s.seats[0].stats.missedKicks, 0);
      s = Engine.apply(s, const MoveAction(0, piece: 1, to: 30), rolls([])).state;
      expect(s.seats[0].stats.missedKicks, 1);
    });

    test('a freed labourer keeps the six and rolls on', () {
      const rules = RuleSet(startAssist: false, labourers: true);
      final s = start([b, b, b, b], rules: rules).copyWith(labour: {0: 1});
      final r = Engine.apply(s, const RollAction(0), rolls([6]));
      expect(r.events.map((e) => e.runtimeType), [Rolled, LabourEnded, RollAgain]);
      expect(r.state.dice, [6]);
    });

    group('a piece that kicks', () {
      // Red's piece at 2, six behind blue's piece on red's ring 8.
      GameState kickable(List<int> pieces, {RuleSet rules = const RuleSet(startAssist: false)}) =>
          position([
            human(0, pieces: pieces),
            human(1, pieces: [47, b, b, b]),
          ], rules: rules);

      test("can't spend the rest of the rolls on itself", () {
        final s = rollAll(kickable([2, b, b, b]), [6, 2]);
        final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 8, roll: 6), rolls([]));
        expect(r.events.whereType<Captured>(), hasLength(1));
        expect(r.events.map((e) => e.runtimeType), contains(NoMoves));
        expect(r.state.turn, 1, reason: 'nothing else could use the 2');
        expect(r.state.seats[0].pieces, [8, b, b, b]);
        expect(
          () => Engine.apply(
            s.copyWith(
              benched: {
                0: const [2],
              },
              die: () => 2,
              bank: const [],
            ),
            const MoveAction(0, piece: 0, to: 10, roll: 2),
            rolls([]),
          ),
          throwsA(isA<IllegalActionException>()),
        );
      });

      test('leaves the rest to other pieces', () {
        final s = rollAll(kickable([2, 20, b, b]), [6, 2]);
        final kicked = Engine.apply(
          s,
          const MoveAction(0, piece: 0, to: 8, roll: 6),
          rolls([]),
        ).state;
        expect(kicked.turn, 0);
        expect(Engine.currentMoves(kicked).map((m) => m.piece), [1]);
        final end = Engine.apply(kicked, const MoveAction(0, piece: 1, to: 22, roll: 2), rolls([]));
        expect(end.state.turn, 1);
        expect(end.state.benched, isEmpty);
      });

      test('can still walk past with both rolls instead', () {
        var s = rollAll(kickable([2, b, b, b]), [6, 2]);
        s = Engine.apply(s, const MoveAction(0, piece: 0, to: 4, roll: 2), rolls([])).state;
        s = Engine.apply(s, const MoveAction(0, piece: 0, to: 10, roll: 6), rolls([])).state;
        expect(s.seats[0].pieces, [10, b, b, b]);
        expect(s.seats[1].pieces, [47, b, b, b]);
      });

      test('can use a roll made after the kick', () {
        const rules = RuleSet(startAssist: false, extraTurnOnCapture: true);
        var s = rollAll(kickable([2, b, b, b], rules: rules), [6, 2]);
        s = Engine.apply(s, const MoveAction(0, piece: 0, to: 8, roll: 6), rolls([])).state;
        expect(s.phase, Phase.roll);
        s = Engine.apply(s, const RollAction(0), rolls([3])).state;
        expect(s.dice, [2, 3]);
        expect([for (final m in Engine.currentMoves(s)) m.roll], [3]);
      });

      test('moves on its next six when sixes are moved one at a time', () {
        const rules = RuleSet(startAssist: false, bankSixes: false);
        var s = kickable([2, b, b, b], rules: rules);
        s = Engine.apply(s, const RollAction(0), rolls([6])).state;
        s = Engine.apply(s, const MoveAction(0, piece: 0, to: 8), rolls([])).state;
        s = Engine.apply(s, const RollAction(0), rolls([3])).state;
        expect(Engine.currentMoves(s).single.piece, 0);
      });

      test('coming out of base onto a kick, sits out the rest too', () {
        final s = rollAll(
          position([
            human(0, pieces: [b, b, b, b]),
            human(1, pieces: [39, b, b, b]), // red's start
          ]),
          [6, 3],
        );
        final out = Engine.apply(s, const MoveAction(0, piece: 0, to: 0, roll: 6), rolls([]));
        expect(out.events.whereType<Captured>(), hasLength(1));
        expect(out.events.whereType<NoMoves>(), hasLength(1), reason: 'the 3 is lost');
        expect(out.state.turn, 1);
        expect(out.state.benched, isEmpty);
      });

      test('coming out of base onto a kick, leaves the rest to other pieces', () {
        final s = rollAll(
          position([
            human(0, pieces: [b, 20, b, b]),
            human(1, pieces: [39, b, b, b]),
          ]),
          [6, 3],
        );
        final out = Engine.apply(s, const MoveAction(0, piece: 0, to: 0, roll: 6), rolls([]));
        expect(out.state.benched, {
          0: [3],
        });
        expect(Engine.currentMoves(out.state).map((m) => (m.piece, m.to)), [(1, 23)]);
      });

      test('stays benched through JSON', () {
        final s = rollAll(kickable([2, 20, b, b]), [6, 2]);
        final kicked = Engine.apply(
          s,
          const MoveAction(0, piece: 0, to: 8, roll: 6),
          rolls([]),
        ).state;
        expect(kicked.benched, {
          0: [2],
        });
        final copy = GameState.fromJson(kicked.toJson());
        expect(copy.toJson(), kicked.toJson());
        expect(Engine.currentMoves(copy).map((m) => m.piece), [1]);
      });
    });

    test('survives JSON, and older saves play on without it', () {
      final s = rollAll(start([10, b, b, b]), [6, 6, 3]);
      final copy = GameState.fromJson(s.toJson());
      expect(copy.toJson(), s.toJson());
      expect(copy.dice, [6, 6, 3]);
      final json = start([10, b, b, b]).toJson();
      final old = {
        ...json,
        'rules': {...json['rules']! as Map<String, Object?>}..remove('bankSixes'),
      };
      expect(GameState.fromJson(old).rules.bankSixes, isFalse);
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
