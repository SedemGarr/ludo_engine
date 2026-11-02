import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const hard = RuleSet(startAssist: false, hardcoreAi: true, adaptiveAi: false);

void main() {
  test('pacifist never takes a kick it can avoid', () {
    final s = position(
      [
        bot(0, personality: Personality.pacifist, pieces: [4, 20, b, b]),
        human(1, pieces: [47, b, b, b]),
      ],
      die: 4,
      rules: hard,
    );
    expect(AiPlayer.chooseMove(s, SeededRng(1))!.piece, 1);
  });

  test('pacifist passes when every move is a kick', () {
    final s = position(
      [
        bot(0, personality: Personality.pacifist, pieces: [4, h, h, h]),
        human(1, pieces: [47, b, b, b]),
      ],
      die: 4,
      rules: hard,
    );
    expect(AiPlayer.decide(s, SeededRng(1)), isA<PassAction>());
  });

  test('pacifist still leaves base onto an enemy (it has no choice of cell)', () {
    final s = position(
      [
        bot(0, personality: Personality.pacifist, pieces: [b, h, h, h]),
        human(1, pieces: [39, b, b, b]),
      ],
      die: 6,
      rules: hard,
    );
    expect(AiPlayer.chooseMove(s, SeededRng(1))!.kind, MoveKind.leaveBase);
  });

  test('hardcore vicious always kicks when it can', () {
    final s = position(
      [
        bot(0, personality: Personality.vicious, pieces: [4, 49, b, b]),
        human(1, pieces: [47, b, b, b]),
      ],
      die: 4,
      rules: hard,
    );
    // Piece 1 could walk into the home stretch; vicious kicks instead.
    expect(AiPlayer.chooseMove(s, SeededRng(1))!.isCapture, isTrue);
  });

  test('avoids landing just in front of an enemy when a safe option exists', () {
    // Enemy (colour 1) at ring 2. Piece 0 at 0 → 3 (one ahead of the enemy);
    // piece 1 at 30 → 33 (nobody near).
    final s = position(
      [
        bot(0, pieces: [0, 30, b, b]),
        human(1, pieces: [41, b, b, b]),
      ],
      die: 3,
      rules: hard,
    );
    expect(AiPlayer.threats(s, 3), greaterThan(0));
    expect(AiPlayer.chooseMove(s, SeededRng(1))!.piece, 1);
  });

  test('runs a threatened piece away', () {
    // Enemy right behind piece 0 (ring 20, piece at 22); piece 1 is far away.
    final s = position(
      [
        bot(0, pieces: [22, 40, b, b]),
        human(1, pieces: [7, b, b, b]),
      ],
      die: 5,
      rules: hard,
    );
    expect(AiPlayer.chooseMove(s, SeededRng(1))!.piece, 0);
  });

  test('takes a piece home when it can', () {
    final s = position(
      [
        bot(0, pieces: [53, 10, b, b]),
        human(1),
      ],
      die: 3,
      rules: hard,
    );
    expect(AiPlayer.chooseMove(s, SeededRng(1))!.reachesHome, isTrue);
  });

  test('scores are integers and the pacifist penalty pushes kicks down (old bug #22)', () {
    final s = position(
      [
        bot(0, personality: Personality.pacifist, pieces: [b, h, h, h]),
        human(1, pieces: [39, b, b, b]),
      ],
      die: 6,
      rules: hard,
    );
    final m = Engine.currentMoves(s).single;
    final kick = AiPlayer.score(s, m, Personality.pacifist, 1, const AiWeights());
    final calm = AiPlayer.score(s, m, Personality.averageJoe, 1, const AiWeights());
    expect(kick, lessThan(calm));
  });

  test('hardcore breaks ties with the rng', () {
    final s = position(
      [
        bot(0, pieces: [b, b, b, b]),
        human(1),
      ],
      die: 6,
      rules: hard,
    );
    final picks = {
      for (var seed = 0; seed < 20; seed++) AiPlayer.chooseMove(s, SeededRng(seed))!.piece,
    };
    expect(picks.length, greaterThan(1));
  });

  test('casual picks are weighted but every option stays possible', () {
    final s = position([
      bot(0, pieces: [53, 10, b, b]),
      human(1),
    ], die: 3);
    final counts = <int, int>{};
    for (var seed = 0; seed < 400; seed++) {
      final m = AiPlayer.chooseMove(s, SeededRng(seed))!;
      counts[m.piece] = (counts[m.piece] ?? 0) + 1;
    }
    expect(counts.keys, containsAll([0, 1]));
    expect(counts[0]!, greaterThan(counts[1]!));
  });

  test('weights round-trip and tolerate missing keys', () {
    final w = AiWeights.fromJson({'danger': 12, 'unknown': 1});
    expect(w.danger, 12);
    expect(w.home, const AiWeights().home);
    expect(AiWeights.fromJson(w.toJson()).toJson(), w.toJson());
  });
}
