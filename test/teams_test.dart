import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const teams = RuleSet(startAssist: false, teams: true);

/// Four seats, red with green's opposite, and so on: 0 and 2 against 1 and 3.
GameState table(
  List<List<int>> pieces, {
  int turn = 0,
  int? die,
  List<int> bank = const [],
  RuleSet rules = teams,
}) => position(
  [for (final (i, p) in pieces.indexed) human(i, pieces: p)],
  turn: turn,
  die: die,
  rules: rules,
).copyWith(bank: bank);

const home = [h, h, h, h];
const base = [b, b, b, b];

/// The progress at which [colour] stands where [other] does at [progress].
int same(int colour, int other, int progress) => [
  for (var p = 0; p <= Progress.lastRing; p++)
    if (BoardGeometry.cellOf(colour, p) == BoardGeometry.cellOf(other, progress)) p,
].single;

void main() {
  test('needs four players', () {
    expect(() => Engine.newGame(rules: teams, seats: [human(0), human(2)]), throwsArgumentError);
    final state = Engine.newGame(rules: teams, seats: [for (var c = 0; c < 4; c++) human(c)]);
    expect([for (var i = 0; i < 4; i++) state.partnerOf(i)], [2, 3, 0, 1]);
    expect(state.copyWith(rules: const RuleSet()).partnerOf(0), isNull);
  });

  test('games without teams have no partners, and one winner', () {
    final over = position([human(0), human(2)]).copyWith(phase: Phase.ended, finishOrder: [1, 0]);
    expect(over.winners, {1});
    expect([over.placeOf(0), over.placeOf(1)], [2, 1]);
  });

  test("partners share a square instead of kicking, and opponents don't", () {
    final at = same(2, 0, 20);
    final state = table([
      [17, b, b, b],
      base,
      [at, b, b, b],
      base,
    ], die: 3);
    expect(legalMoves(state, 3).single.captures, isEmpty);

    final enemy = table([
      [17, b, b, b],
      [same(1, 0, 20), b, b, b],
      base,
      base,
    ], die: 3);
    expect(legalMoves(enemy, 3).single.captures, [const PieceRef(1, 0)]);
  });

  test("an opponent kicks both partners off one square: they aren't a wall", () {
    final state = table(
      [
        [20, b, b, b],
        [same(1, 0, 20) - 2, b, b, b],
        [same(2, 0, 20), b, b, b],
        base,
      ],
      turn: 1,
      die: 2,
    );
    final move = legalMoves(state, 2).singleWhere((m) => m.isCapture);
    expect(move.captures, unorderedEquals([const PieceRef(0, 0), const PieceRef(2, 0)]));
  });

  test("a partner's wall lets you past, an opponent's doesn't", () {
    GameState walled(int seat) {
      final at = same(seat, 0, 20);
      return table([
        [18, b, b, b],
        for (var s = 1; s < 4; s++) s == seat ? [at, at, b, b] : base,
      ], die: 4);
    }

    expect(legalMoves(walled(2), 4).map((m) => m.to), [22]);
    expect(legalMoves(walled(2), 2).map((m) => m.to), [20]);
    expect(legalMoves(walled(1), 4), isEmpty);
  });

  test('with walls off, partners keep to a square each', () {
    final state = table(
      [
        [17, b, b, b],
        base,
        [same(2, 0, 20), b, b, b],
        base,
      ],
      die: 3,
      rules: teams.copyWith(stacking: false),
    );
    expect(legalMoves(state, 3), isEmpty);
  });

  test('a side kick leaves a partner across the arm alone', () {
    final all = [
      for (var p = 1; p < Progress.lastRing; p++)
        if (BoardGeometry.across(BoardGeometry.cellOf(0, p)) != null) p,
    ];
    final to = all.firstWhere((p) => p > 6);
    final (other, _) = BoardGeometry.across(BoardGeometry.cellOf(0, to))!;
    int at(int colour) => [
      for (var p = 0; p <= Progress.lastRing; p++)
        if (BoardGeometry.cellOf(colour, p) == other) p,
    ].first;
    GameState facing(int seat) => table(
      [
        [to - 3, b, b, b],
        for (var s = 1; s < 4; s++) s == seat ? [at(seat), b, b, b] : base,
      ],
      die: 3,
      rules: teams.copyWith(sideKicks: true),
    );
    expect(legalMoves(facing(2), 3).any((m) => m.isCapture), isFalse);
    expect(legalMoves(facing(1), 3).any((m) => m.isCapture), isTrue);
  });

  test("with every piece home, your rolls move your partner's", () {
    final state = table([
      home,
      [10, b, b, b],
      [30, b, b, b],
      [10, b, b, b],
    ]);
    expect(state.movingSeat, 2);
    var r = Engine.apply(state, const RollAction(0), rolls([3]));
    expect(r.state.actor, 0);
    r = Engine.apply(r.state, const MoveAction(0, piece: 0, to: 33), rolls([]));
    expect(r.state.seats[2].pieces.first, 33);
    expect(r.events.whereType<Moved>().single.seat, 2);
    expect(r.state.turn, 1);
    expect(
      () => Engine.apply(state, const RollAction(2), rolls([3])),
      throwsA(isA<IllegalActionException>()),
    );
  });

  test('a kick with a partner\'s piece counts for whoever rolled', () {
    final state = table([
      home,
      [same(1, 2, 33), b, b, b],
      [30, b, b, b],
      base,
    ], die: 3);
    final r = Engine.apply(state, const MoveAction(0, piece: 0, to: 33), rolls([]));
    expect(r.state.seats[0].stats.kicks, 1);
    expect(r.state.seats[2].stats.kicks, 0);
    expect(r.state.seats[1].stats.kicked, 1);
    expect(r.events.whereType<Captured>().single.by, 2);
  });

  test('getting home with rolls in hand leaves them for the partner', () {
    final state = table(
      [
        [h, h, h, h - 2],
        base,
        [10, b, b, b],
        base,
      ],
      die: 2,
      bank: [6],
    );
    final r = Engine.apply(state, const MoveAction(0, piece: 3, to: h, roll: 2), rolls([]));
    expect(r.events.whereType<PlayerFinished>().single.place, 1);
    expect(r.state.isOver, isFalse);
    expect(r.state.finishOrder, isEmpty);
    expect((r.state.turn, r.state.actor, r.state.movingSeat), (0, 0, 2));
    expect(r.state.dice, [6]);
    expect(Engine.currentMoves(r.state).map((m) => m.to), containsAll([0, 16]));
    final last = Engine.apply(r.state, const MoveAction(0, piece: 0, to: 16, roll: 6), rolls([]));
    expect(last.state.turn, 1);
  });

  test('catch-up looks at the pieces the roll would move', () {
    GameState start(List<int> partner) =>
        table([home, base, partner, base], rules: teams.copyWith(catchUpAssist: true));
    Rolled roll(GameState s) =>
        Engine.apply(s, const RollAction(0), rolls([2])).events.whereType<Rolled>().single;
    expect(roll(start(base)).assisted, isTrue);
    expect(roll(start([5, b, b, b])).assisted, isFalse);
  });

  test("a labourer's roll goes to a boss who's home, for their partner's pieces", () {
    final state = table(
      [
        home,
        base,
        [10, b, b, b],
        base,
      ],
      turn: 1,
      rules: teams.copyWith(labourers: true),
    ).copyWith(labour: {1: 0});
    var r = Engine.apply(state, const RollAction(1), rolls([4]));
    expect((r.state.actor, r.state.movingSeat), (0, 2));
    r = Engine.apply(r.state, const MoveAction(0, piece: 0, to: 14), rolls([]));
    expect(r.state.seats[2].pieces.first, 14);
    expect(r.state.turn, 2);
    expect(r.state.labour, {1: 0});
  });

  test('the first pair home wins, whoever finished first alone', () {
    final state = table(
      [
        home,
        home,
        [h, h, h, h - 1],
        [40, 3, b, b],
      ],
      turn: 2,
      die: 1,
    );
    final r = Engine.apply(state, const MoveAction(2, piece: 3, to: h), rolls([]));
    expect(r.state.isOver, isTrue);
    expect(r.state.finishOrder, [0, 2, 1, 3]);
    expect(r.state.winners, {0, 2});
    expect([for (var i = 0; i < 4; i++) r.state.placeOf(i)], [1, 2, 1, 2]);
    expect(r.events.last, isA<GameEnded>());
  });

  test('one player home ends nothing, even with every human finished', () {
    final state = position(
      [
        human(0, pieces: [h, h, h, h - 1]),
        bot(1),
        bot(2),
        bot(3),
      ],
      die: 1,
      rules: teams,
    );
    final r = Engine.apply(state, const MoveAction(0, piece: 3, to: h), rolls([]));
    expect(r.state.isOver, isFalse);
  });

  test("the computer isn't afraid of its partner, and doesn't aim at them", () {
    final near = table([
      [20, b, b, b],
      base,
      [same(2, 0, 18), b, b, b],
      base,
    ], die: 1);
    expect(AiPlayer.threats(near, 20), 0);
    expect(AiPlayer.threats(near.copyWith(rules: const RuleSet()), 20), 1);
  });

  test('survives JSON, and saves from before teams play without it', () {
    final state = table([home, base, base, base]);
    expect(GameState.fromJson(state.toJson()).movingSeat, 2);
    final old = state.toJson();
    old['rules'] = {...old['rules']! as Map<String, Object?>}..remove('teams');
    expect(GameState.fromJson(old).rules.teams, isFalse);
  });

  for (final (name, rules) in [
    ('usual', teams),
    ('ghana', teams.copyWith(sideKicks: true, homeKicks: true, labourers: true, bankSixes: false)),
    ('no walls', teams.copyWith(stacking: false, catchUpAssist: true, extraTurnOnHome: true)),
    ('planning', teams.copyWith(hardcoreAi: true, safeSquares: true)),
  ]) {
    test('whole games end with a pair home, and partners never kick ($name)', () {
      for (var seed = 0; seed < (rules.hardcoreAi ? 4 : 25); seed++) {
        final rng = SeededRng(seed);
        var s = Engine.newGame(
          rules: rules,
          seats: [for (var c = 0; c < 4; c++) bot(c, personality: Personality.vicious)],
        );
        var actions = 0;
        while (!s.isOver) {
          final before = s;
          final r = Engine.apply(s, AiPlayer.decide(s, rng), rng);
          s = r.state;
          for (final c in r.events.whereType<Captured>()) {
            expect(before.sameSide(c.by, c.victim.seat), isFalse);
          }
          expect(++actions, lessThan(20000));
        }
        final won = s.winners.toList();
        expect(won, hasLength(2));
        expect(s.partnerOf(won.first), won.last);
        expect(won.every((i) => s.seats[i].hasFinished), isTrue);
      }
    });
  }
}
