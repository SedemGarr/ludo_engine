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
      expect(move.to, 3);
      expect(move.captures, [const PieceRef(1, 0)]);
      expect(move.sideKicks, [const PieceRef(1, 0)]);
    });

    test('a piece on the cell between blocks it', () {
      final s = position([
        human(0, pieces: [1, 54, b, b]),
        human(1, pieces: [32, b, b, b]),
      ], rules: rules);
      expect(legalMoves(s, 2).where((m) => m.piece == 0).single.captures, isEmpty);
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
      final r = Engine.apply(s, const MoveAction(0, piece: 0, to: 3), rolls([]));
      final captured = r.events.whereType<Captured>().single;
      expect(captured.side, isTrue);
      expect(r.state.seats[1].pieces[0], b);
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
