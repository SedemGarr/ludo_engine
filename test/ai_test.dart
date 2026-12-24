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

  test('hardcore vicious would rather kick than walk on', () {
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

  test('hardcore moves the piece furthest along between equal moves', () {
    final s = position(
      [
        bot(0, pieces: [10, 30, b, b]),
        human(1),
      ],
      die: 2,
      rules: hard,
    );
    for (var seed = 0; seed < 5; seed++) {
      expect(AiPlayer.chooseMove(s, SeededRng(seed))!.piece, 1);
    }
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

  group('house rules', () {
    const w = AiWeights();
    int gain(GameState s, RuleSet rules) {
      final with_ = s.copyWith(rules: rules);
      final m = Engine.currentMoves(with_).firstWhere((m) => m.isCapture);
      return AiPlayer.score(with_, m, Personality.averageJoe, null, w);
    }

    // Red at 4 kicks blue on red's ring 8.
    GameState kick(List<int> blue) => position([
      bot(0, pieces: [4, 30, b, b]),
      human(1, pieces: blue),
    ], die: 4);

    test('making a labourer of someone is worth more', () {
      const off = RuleSet(startAssist: false);
      const on = RuleSet(startAssist: false, labourers: true);
      expect(gain(kick([47, b, b, b]), on) - gain(kick([47, b, b, b]), off), w.labour);
      expect(
        gain(kick([47, 20, b, b]), on),
        gain(kick([47, 20, b, b]), off),
        reason: 'not the last',
      );
    });

    test('so is a kick that earns another roll', () {
      final s = kick([47, 20, b, b]);
      expect(
        gain(s, const RuleSet(extraTurnOnCapture: true)) - gain(s, const RuleSet()),
        w.extraTurn,
      );
    });

    test('threats are the pieces that really could kick, whatever the rules', () {
      var seen = 0;
      for (final rules in const [
        RuleSet(adaptiveAi: false),
        RuleSet(adaptiveAi: false, sideKicks: true, homeKicks: true, labourers: true),
        RuleSet(adaptiveAi: false, sideKicks: true, homeKicks: true, safeSquares: true),
      ]) {
        for (var seed = 0; seed < 6; seed++) {
          final rng = SeededRng(seed);
          var s = Engine.newGame(rules: rules, seats: [for (var c = 0; c < 4; c++) bot(c)]);
          while (!s.isOver) {
            s = Engine.apply(s, AiPlayer.decide(s, rng), rng).state;
            final me = s.actor;
            for (final (i, p) in s.current.pieces.indexed) {
              if (!Progress.isInPlay(p)) continue;
              final kickers = <PieceRef>{};
              for (var e = 0; e < 4; e++) {
                if (e == me) continue;
                final theirs = s.copyWith(turn: e, mover: () => null);
                for (var roll = 1; roll <= 6; roll++) {
                  for (final m in legalMoves(theirs, roll)) {
                    // A raider on its way out is left out of the count.
                    if (Progress.isRaid(m.from)) continue;
                    if (m.captures.contains(PieceRef(me, i))) kickers.add(PieceRef(e, m.piece));
                  }
                }
              }
              expect(AiPlayer.threats(s, p), kickers.length, reason: 'seed $seed, piece at $p');
              seen += kickers.length;
            }
          }
        }
      }
      expect(seen, greaterThan(500));
    });
  });

  group('planning the whole hand', () {
    // Red's piece at 16; blue's on red's ring 18 (blue 5) and 24 (blue 11).
    GameState twoTargets() => position([
      bot(0, pieces: [16, h, h, h]),
      human(1, pieces: [5, 11, b, b]),
    ], rules: hard).copyWith(phase: Phase.move, bank: const [6], die: () => 2);

    test('saves the kick for the last roll rather than lose a roll to it', () {
      final s = twoTargets();
      // One move at a time, the kick with the 2 looks best, and then the 6 is
      // lost: the piece that kicked can't use it.
      expect(AiPlayer.rank(s).first.move.to, 18);
      final m = AiPlayer.plan(s, SeededRng(1))!;
      expect((m.to, m.roll), (22, 6));
      final after = Engine.apply(s, MoveAction(0, piece: 0, to: 22, roll: 6), SeededRng(1)).state;
      expect(AiPlayer.plan(after, SeededRng(1))!.to, 24, reason: 'and kicks with the 2');
    });

    test('danger only counts where the plan ends, not on squares passed through', () {
      // Blue is two behind. Either roll alone leaves red's 14 in reach; both
      // together take it to a safe square.
      const rules = RuleSet(hardcoreAi: true, safeSquares: true, backwardCaptures: false);
      final s = position([
        bot(0, pieces: [14, 40, h, h]),
        human(1, pieces: [-1, b, b, b]), // red's ring 12
      ], rules: rules).copyWith(phase: Phase.move, bank: const [6], die: () => 1);
      const w = AiWeights(exposed: 50, foresight: 0);
      final m = AiPlayer.plan(s, SeededRng(1), weights: w)!;
      expect(m.piece, 0);
      final next = Engine.apply(
        s,
        MoveAction(0, piece: 0, to: m.to, roll: m.roll),
        SeededRng(1),
      ).state;
      expect(AiPlayer.plan(next, SeededRng(1), weights: w)!.to, 21);
    });

    test('a no-mercy player gets a piece home rather than take a poor kick', () {
      final s = position(
        [
          bot(0, personality: Personality.vicious, pieces: [52, 4, b, b]),
          human(1, pieces: [47, b, b, b]),
        ],
        die: 4,
        rules: hard,
      );
      const w = AiWeights(captureVicious: 1, target: 0, victimProgress: 0);
      expect(AiPlayer.plan(s, SeededRng(1), weights: w)!.reachesHome, isTrue);
      expect(AiPlayer.plan(s, SeededRng(1))!.isCapture, isTrue, reason: 'usually it kicks');
    });

    test('a wall just ahead of an opponent is worth more than one behind them', () {
      GameState wallAt(int at) => position([
        bot(0, pieces: [at, at, b, b]),
        human(1, pieces: [5, b, b, b]), // red's ring 18
      ]);
      const w = AiWeights(risk: 0);
      expect(AiPlayer.shape(wallAt(21), 0, w), greaterThan(AiPlayer.shape(wallAt(12), 0, w)));
    });

    test('a wall across an opponent\'s way home is worth more', () {
      // Blue's column starts after their progress 50: red's ring 11.
      GameState wallAt(int at) => position([
        bot(0, pieces: [at, at, b, b]),
        human(1, pieces: [20, b, b, b]),
      ]);
      const w = AiWeights(risk: 0, block: 0);
      expect(AiPlayer.shape(wallAt(9), 0, w), greaterThan(AiPlayer.shape(wallAt(30), 0, w)));
    });

    test('a runner pushes its leader on; a spreader brings pieces out', () {
      final s = position([
        bot(0, pieces: [20, b, b, b]),
        human(1),
      ], rules: hard).copyWith(phase: Phase.move, bank: const [6], die: () => 6);
      final runner = AiPlayer.plan(s, SeededRng(1), weights: const AiWeights(runner: 12))!;
      final spreader = AiPlayer.plan(s, SeededRng(1), weights: const AiWeights(spreader: 30))!;
      expect(runner.piece, 0);
      expect(spreader.from, b);
    });

    test('a threat from far off counts only when sixes are kept', () {
      // Red's piece on ring 40; blue at their 17 (ring 30) is ten behind, and
      // at their 14 (ring 27) thirteen.
      GameState behind(int blue, RuleSet rules) => position([
        bot(0, pieces: [40, b, b, b]),
        human(1, pieces: [blue, b, b, b]),
      ], rules: rules);
      const w = AiWeights(farDanger: 5, risk: 0, options: 0, block: 0, homeBlock: 0);
      expect(AiPlayer.shape(behind(17, const RuleSet()), 0, w), -5);
      expect(AiPlayer.shape(behind(17, const RuleSet(bankSixes: false)), 0, w), 0);
      expect(
        AiPlayer.shape(behind(14, const RuleSet()), 0, w),
        0,
        reason: 'thirteen is out of reach',
      );
    });

    test('the endgame keeps rolls it can use', () {
      // One piece four from home can use 1 to 4; one on the ring, anything.
      GameState with2(int a, int c) => position([
        bot(0, pieces: [a, c, h, h]),
        human(1),
      ]);
      const w = AiWeights(risk: 0, block: 0, homeBlock: 0);
      expect(AiPlayer.shape(with2(52, 54), 0, w), 4 * w.options);
      expect(AiPlayer.shape(with2(52, 30), 0, w), 6 * w.options);
      expect(AiPlayer.shape(with2(52, 54), 0, const AiWeights(options: 4)), isNot(0));
      final off = with2(52, 54).copyWith(rules: const RuleSet(exactRollHome: false));
      expect(AiPlayer.shape(off, 0, w), 0, reason: 'overshooting lands home anyway');
    });

    test('allow keeps moves out of every step of the plan', () {
      final m = AiPlayer.plan(twoTargets(), SeededRng(1), allow: (m) => m.captures.isEmpty)!;
      expect(m.captures, isEmpty);
      expect(AiPlayer.plan(twoTargets(), SeededRng(1), allow: (_) => false), isNull);
    });
  });

  test('weights round-trip and tolerate missing keys', () {
    final w = AiWeights.fromJson({'danger': 12, 'unknown': 1});
    expect(w.danger, 12);
    expect(w.home, const AiWeights().home);
    expect(AiWeights.fromJson(w.toJson()).toJson(), w.toJson());
  });
}
