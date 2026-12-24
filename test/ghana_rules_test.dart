import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('side kicks', () {
    // Colour 0 at progress 1 rolls 2: progress 3 is cell 66 (row 4, col 6).
    // Straight across the arm is cell 68 (ring 45, colour 1's progress 32),
    // with colour 0's stretch cell 67 between them.
    const rules = RuleSet(startAssist: false, sideKicks: true);

    test('landing kicks the piece straight across the arm', () {
      final s = position([
        human(0, pieces: [1, b, b, b]),
        human(1, pieces: [32, b, b, b]),
      ], rules: rules);
      final move = legalMoves(s, 2).single;
      expect(move.landing, 3);
      expect(move.captures, [const PieceRef(1, 0)]);
      expect(move.sideKicks, [const PieceRef(1, 0)]);
    });

    test('in its own arm, from the start lane, the kicker slides across '
        'to the end of its lap: a shortcut home', () {
      final s = position([
        human(0, pieces: [1, b, b, b]),
        human(1, pieces: [32, b, b, b]),
      ], rules: rules);
      final move = legalMoves(s, 2).single;
      expect(move.to, 45);
      expect(BoardGeometry.cellOf(0, move.to), 68);
    });

    test('in its own arm, from the end of its lap, there is no side kick', () {
      // Colour 0 at 44 rolls 2 to 46, cell 53. Across is cell 51 (ring 2),
      // colour 1's progress 41.
      final s = position([
        human(0, pieces: [44, b, b, b]),
        human(1, pieces: [41, b, b, b]),
      ], rules: rules);
      final move = legalMoves(s, 2).single;
      expect(move.to, 46);
      expect(move.captures, isEmpty);
    });

    test("in another colour's arm the kicker slides straight across", () {
      // Colour 0 at 4 rolls 2 to 6, cell 94 (row 6, col 4). Across is cell
      // 124 (ring 16), colour 1's progress 3, with colour 1's stretch cell
      // 109 between.
      final s = position([
        human(0, pieces: [4, b, b, b]),
        human(1, pieces: [3, b, b, b]),
      ], rules: rules);
      final move = legalMoves(s, 2).single;
      expect(move.landing, 6);
      expect(move.to, 16);
      expect(move.sideKicks, [const PieceRef(1, 0)]);
      expect(BoardGeometry.cellOf(0, move.to), 124);
    });

    // Colour 0 at 14 rolls 2 to 16, cell 124. Across is cell 94 (ring 6),
    // ten cells back, where colour 1 stands at progress 45.
    GameState backwards({int landing = b, int? die}) => position(
      [
        human(0, pieces: [14, b, b, b]),
        human(1, pieces: [45, landing, b, b]),
      ],
      rules: rules,
      die: die,
    );

    test('one that would slide backwards can be declined', () {
      final moves = legalMoves(backwards(), 2);
      expect(moves.map((m) => (m.to, m.isCapture)), [(6, true), (16, false)]);

      final s = backwards(die: 2);
      final kept = Engine.apply(s, const MoveAction(0, piece: 0, to: 16), rolls([]));
      expect(kept.events.whereType<Captured>(), isEmpty);
      expect(kept.state.seats[0].pieces[0], 16);
      expect(kept.state.seats[1].pieces[0], 45);
      expect(kept.events.whereType<Moved>().single.hops, hasLength(2), reason: 'no slide');
      final kicked = Engine.apply(s, const MoveAction(0, piece: 0, to: 6), rolls([]));
      expect(kicked.state.seats[0].pieces[0], 6);
      expect(kicked.state.seats[1].pieces[0], b);
    });

    test('declining it still kicks whoever stands where the roll lands', () {
      // Colour 1's second piece is on cell 124, its progress 3.
      final moves = legalMoves(backwards(landing: 3), 2);
      expect(moves.map((m) => (m.to, m.captures.length)), [(6, 2), (16, 1)]);
      expect(moves.last.captures, [const PieceRef(1, 1)]);
      expect(moves.last.sideKicks, isEmpty);
    });

    test('a piece behind its start keeps its lap as it slides', () {
      // As above, but a whole lap back.
      final s = position([
        human(0, pieces: [4 - 52, b, b, b]),
        human(1, pieces: [3, b, b, b]),
      ], rules: rules);
      expect(legalMoves(s, 2).single.to, 16 - 52);
    });

    test('a piece on the cell between blocks it', () {
      final s = position([
        human(0, pieces: [1, 54, b, b]),
        human(1, pieces: [32, b, b, b]),
      ], rules: rules);
      expect(legalMoves(s, 2).where((m) => m.piece == 0).single.captures, isEmpty);
    });

    test("anyone's piece on the cell between blocks it", () {
      // Colour 0 at 4 rolls 2 to cell 94; across is cell 124 (colour 1's
      // progress 3), and between is colour 1's stretch cell 109 (its 54).
      final s = position([
        human(0, pieces: [4, b, b, b]),
        human(1, pieces: [3, 54, b, b]),
      ], rules: rules);
      final move = legalMoves(s, 2).single;
      expect(move.captures, isEmpty);
      expect(move.to, 6);
    });

    test('at the tip of an arm, a piece on the middle cell blocks it', () {
      // Colour 1 at 34 rolls 2 to 36, cell 8 at the top tip. Across is cell 6,
      // where colour 0 stands behind its start, over cell 7 (colour 2's 24).
      GameState at({required bool blocker}) => position(
        [
          human(0, pieces: [-1, b, b, b]),
          human(1, pieces: [34, b, b, b]),
          human(2, pieces: [if (blocker) 24 else b, b, b, b]),
        ],
        rules: rules,
        turn: 1,
      );
      expect(BoardGeometry.cellOf(2, 24), 7);
      expect(legalMoves(at(blocker: false), 2).single.sideKicks, [const PieceRef(0, 0)]);
      final blocked = legalMoves(at(blocker: true), 2).single;
      expect(blocked.captures, isEmpty);
      expect(blocked.to, 36);
    });

    test('off by default', () {
      final s = position([
        human(0, pieces: [1, b, b, b]),
        human(1, pieces: [32, b, b, b]),
      ]);
      expect(legalMoves(s, 2).single.captures, isEmpty);
    });

    test('the event says it was a side kick', () {
      final s = position(
        [
          human(0, pieces: [1, b, b, b]),
          human(1, pieces: [32, b, b, b]),
        ],
        rules: rules,
        die: 2,
      );
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 45), rolls([]));
      final captured = r.events.whereType<Captured>().single;
      expect(captured.side, isTrue);
      expect(r.state.seats[1].pieces[0], b);
      expect(r.state.seats[0].pieces[0], 45);
      final moved = r.events.whereType<Moved>().single;
      expect(moved.to, 45);
      expect(moved.hops, [51, 66, 68]);
    });
  });

  group('home kicks', () {
    // Colour 1's stretch turns off the ring at ring 11, colour 0's progress
    // 11. Its second stretch cell (progress 52) is cell 107.
    const rules = RuleSet(startAssist: false, homeKicks: true);

    test('an exact roll turns into their stretch and kicks', () {
      final s = position([
        human(0, pieces: [8, b, b, b]),
        human(1, pieces: [52, b, b, b]),
      ], rules: rules);
      final kick = legalMoves(s, 5).where((m) => m.isHomeKick).single;
      expect(kick.to, Progress.raid(11, 2));
      expect(kick.captures, [const PieceRef(1, 0)]);
      expect(BoardGeometry.cellOf(0, kick.to), 107);
      expect(BoardGeometry.hops(0, 8, kick.to), [91, 90, 105, 106, 107]);
    });

    test('only to kick: no turning into an empty stretch', () {
      final s = position([
        human(0, pieces: [8, b, b, b]),
        human(1, pieces: [53, b, b, b]),
      ], rules: rules);
      expect(legalMoves(s, 5).where((m) => m.isHomeKick), isEmpty);
    });

    test('off by default', () {
      final s = position([
        human(0, pieces: [8, b, b, b]),
        human(1, pieces: [52, b, b, b]),
      ]);
      expect(legalMoves(s, 5).where((m) => m.isHomeKick), isEmpty);
    });

    test('the raider walks back out the way it came', () {
      final s = position([
        human(0, pieces: [Progress.raid(11, 2), b, b, b]),
        human(1),
      ], rules: rules);
      expect(legalMoves(s, 4).single.to, 13);
      expect(BoardGeometry.hops(0, Progress.raid(11, 2), 13), [106, 105, 120, 121]);
      expect(legalMoves(s, 1).single.to, Progress.raid(11, 1));
    });

    test('the owner can kick a raider out of their stretch', () {
      // Colour 1 at 49 rolls 3 to 52, where colour 0's raider stands.
      final s = position(
        [
          human(0, pieces: [Progress.raid(11, 2), b, b, b]),
          human(1, pieces: [49, b, b, b]),
        ],
        rules: rules,
        turn: 1,
      );
      expect(legalMoves(s, 3).single.captures, [const PieceRef(0, 0)]);
    });

    test('a raider counts for its entrance, less the walk out', () {
      expect(Progress.effective(Progress.raid(11, 2)), 9);
      expect(human(0, pieces: [Progress.raid(11, 2), b, b, b]).totalProgress, 10);
    });
  });

  group('labourers', () {
    const rules = RuleSet(startAssist: false, labourers: true);

    // Colour 0 at 10 rolls 3 onto colour 1's only piece in play, standing on
    // its start (ring 13).
    GameState kickTheLastPiece() {
      final s = position(
        [
          human(0, pieces: [10, b, b, b]),
          human(1, pieces: [0, b, b, b]),
          human(2),
        ],
        rules: rules,
        die: 3,
      );
      return Engine.apply(s, const MoveAction(0, piece: 0, to: 13), rolls([])).state;
    }

    test('kicking an opponent\'s last piece in play makes them your labourer', () {
      final s = position(
        [
          human(0, pieces: [10, b, b, b]),
          human(1, pieces: [0, b, b, b]),
          human(2),
        ],
        rules: rules,
        die: 3,
      );
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 13), rolls([]));
      expect(r.events.whereType<LabourStarted>().single.boss, 0);
      expect(r.state.labour, {1: 0});
      expect(r.state.turn, 1);
    });

    test('not while they still have a piece in play', () {
      final s = position(
        [
          human(0, pieces: [10, b, b, b]),
          human(1, pieces: [0, 20, b, b]),
        ],
        rules: rules,
        die: 3,
      );
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 13), rolls([]));
      expect(r.state.labour, isEmpty);
    });

    test('a labourer\'s roll is their boss\'s to move with', () {
      final s = kickTheLastPiece();
      final rolled = Engine.apply(s, const RollAction(1), rolls([4]));
      expect(rolled.events.whereType<LabourRoll>().single.value, 4);
      expect(rolled.state.actor, 0);
      expect(rolled.state.die, 4);
      // The labourer can't move; their boss does.
      expect(
        () => Engine.apply(rolled.state, const PassAction(1), rolls([])),
        throwsA(isA<IllegalActionException>()),
      );
      final moved = Engine.apply(rolled.state, const MoveAction(0, piece: 0, to: 17), rolls([]));
      expect(moved.state.seats[0].pieces[0], 17);
      // Then the turn moves on from the labourer, not the boss.
      expect(moved.state.turn, 2);
      expect(moved.state.mover, isNull);
      expect(moved.state.labour, {1: 0});
    });

    test('a six sets them free, and the six is theirs', () {
      final s = kickTheLastPiece();
      final r = Engine.apply(s, const RollAction(1), rolls([6]));
      expect(r.events.whereType<LabourEnded>().single.labourer, 1);
      expect(r.state.labour, isEmpty);
      expect(r.state.actor, 1);
      expect(Engine.currentMoves(r.state).every((m) => m.kind == MoveKind.leaveBase), isTrue);
    });

    test('a roll the boss can\'t use is lost', () {
      final s = position(
        [
          human(0, pieces: [h, h, h, 54]),
          human(1),
          human(2, pieces: [5, b, b, b]),
        ],
        rules: rules,
        turn: 1,
      ).copyWith(labour: {1: 0});
      final r = Engine.apply(s, const RollAction(1), rolls([3]));
      expect(r.events.whereType<NoMoves>().single.seat, 0);
      expect(r.state.turn, 2);
      expect(r.state.mover, isNull);
    });

    test('a boss can have more than one labourer', () {
      final s = position(
        [
          human(0, pieces: [10, b, b, b]),
          human(1),
          human(2),
        ],
        rules: rules,
        turn: 1,
      ).copyWith(labour: {1: 0, 2: 0});
      expect(Engine.apply(s, const RollAction(1), rolls([2])).state.actor, 0);
      final again = s.copyWith(turn: 2);
      expect(Engine.apply(again, const RollAction(2), rolls([5])).state.actor, 0);
    });

    test('labour ends when the boss finishes', () {
      final s = position(
        [
          human(0, pieces: [h, h, h, 54]),
          human(1),
          human(2, pieces: [5, b, b, b]),
        ],
        rules: rules,
        die: 2,
      ).copyWith(labour: {1: 0});
      final r = Engine.apply(s, const MoveAction(0, piece: 3, to: h), rolls([]));
      expect(r.events.whereType<LabourEnded>().single.boss, 0);
      expect(r.state.labour, isEmpty);
    });

    test('labour survives a JSON round trip', () {
      final s = kickTheLastPiece();
      final rolled = Engine.apply(s, const RollAction(1), rolls([4])).state;
      final back = GameState.fromJson(rolled.toJson());
      expect(back.labour, {1: 0});
      expect(back.mover, 0);
      expect(back.toJson(), rolled.toJson());
    });
  });
}
