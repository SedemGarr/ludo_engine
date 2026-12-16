import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Plays a whole game. [chooser] picks the action for each turn.
({GameState state, int actions}) playOut(
  GameState start,
  LudoRng rng,
  GameAction Function(GameState) chooser, {
  void Function(GameState)? check,
}) {
  var s = start;
  var actions = 0;
  while (!s.isOver) {
    s = Engine.apply(s, chooser(s), rng).state;
    check?.call(s);
    if (++actions > 20000) fail('Game did not finish');
  }
  return (state: s, actions: actions);
}

GameAction randomMover(GameState s, LudoRng rng) {
  if (s.phase == Phase.roll) return RollAction(s.turn);
  final moves = Engine.currentMoves(s);
  final m = moves[rng.nextInt(moves.length)];
  return MoveAction(s.actor, piece: m.piece, to: m.to, roll: m.roll);
}

void checkInvariants(GameState s) {
  expect(s.finishOrder.toSet(), hasLength(s.finishOrder.length), reason: 'finishOrder unique');
  for (final seat in s.seats) {
    expect(seat.pieces, hasLength(4));
    for (final p in seat.pieces) {
      expect(
        p == Progress.base ||
            (Progress.isRaid(p) || (p >= Progress.furthestBehind && p <= Progress.home)),
        isTrue,
        reason: 'progress $p in range',
      );
    }
  }
  if (!s.rules.stacking && !s.rules.safeSquares) {
    final cells = <int>{};
    for (final seat in s.seats) {
      for (final p in seat.pieces) {
        if (!Progress.isInPlay(p)) continue;
        final cell = BoardGeometry.cellOf(seat.colour, p);
        expect(cells.add(cell), isTrue, reason: 'two pieces on cell $cell');
      }
    }
  }
  if (s.rules.stacking && !s.rules.safeSquares) {
    final owner = <int, int>{};
    for (final (i, seat) in s.seats.indexed) {
      for (final p in seat.pieces.where(Progress.isInPlay)) {
        final cell = BoardGeometry.cellOf(seat.colour, p);
        expect(owner.putIfAbsent(cell, () => i), i, reason: 'two colours on cell $cell');
      }
    }
  }
  expect(s.phase == Phase.move, s.die != null, reason: 'a roll to spend, and only then');
  if (s.isOver) expect(s.finishOrder, hasLength(s.seats.length));
}

void main() {
  const ruleSets = {
    'default': RuleSet(),
    'everything on': RuleSet(
      safeSquares: true,
      threeSixesForfeit: true,
      stacking: true,
      catchUpAssist: true,
      extraTurnOnCapture: true,
      extraTurnOnHome: true,
      exactRollHome: false,
    ),
    'classic, no backward': RuleSet(backwardCaptures: false, startAssist: false),
    'ghana': RuleSet(sideKicks: true, homeKicks: true, labourers: true),
    'sixes moved one by one': RuleSet(bankSixes: false),
    'no stacking': RuleSet(stacking: false),
    'ghana, everything on': RuleSet(
      sideKicks: true,
      homeKicks: true,
      labourers: true,
      safeSquares: true,
      stacking: true,
      catchUpAssist: true,
      extraTurnOnCapture: true,
      exactRollHome: false,
    ),
  };

  for (final MapEntry(key: name, value: rules) in ruleSets.entries) {
    test('seeded AI games keep the invariants ($name)', () {
      for (var seed = 0; seed < 30; seed++) {
        final rng = SeededRng(seed);
        final start = Engine.newGame(
          rules: rules.copyWith(endWhenHumansDone: false),
          seats: [
            bot(0, personality: Personality.pacifist),
            bot(1),
            bot(2, personality: Personality.vicious),
            bot(3),
          ],
        );
        playOut(start, rng, (s) => AiPlayer.decide(s, rng), check: checkInvariants);
      }
    });
  }

  test('the same seed replays the same game', () {
    String replay() {
      final rng = SeededRng(42);
      final start = Engine.newGame(rules: const RuleSet(), seats: [bot(0), bot(2)]);
      return playOut(start, rng, (s) => AiPlayer.decide(s, rng)).state.toJson().toString();
    }

    expect(replay(), replay());
  });

  test('the AI beats a random mover', () {
    var wins = 0;
    const games = 200;
    for (var seed = 0; seed < games; seed++) {
      final rng = SeededRng(seed);
      final start = Engine.newGame(
        rules: const RuleSet(hardcoreAi: true),
        seats: [
          bot(0),
          bot(2, personality: Personality.averageJoe),
        ],
        firstTurn: seed,
      );
      final result = playOut(
        start,
        rng,
        (s) => s.turn == 0 ? AiPlayer.decide(s, rng) : randomMover(s, rng),
      );
      if (result.state.finishOrder.first == 0) wins++;
    }
    // ignore: avoid_print
    print('AI won $wins/$games against a random mover');
    // ~84% after tuning; random against random is ~49%.
    expect(wins / games, greaterThan(0.75));
  });
}
