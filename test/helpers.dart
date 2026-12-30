import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

/// An rng that returns the given values in order (as `nextInt` results).
final class ScriptedRng implements LudoRng {
  final List<int> values;
  var _i = 0;

  ScriptedRng(this.values);

  @override
  int nextInt(int max) {
    if (_i >= values.length) throw StateError('ScriptedRng ran out of values');
    final v = values[_i++];
    if (v >= max) throw StateError('Scripted $v is out of range for $max');
    return v;
  }
}

/// Rolls exactly [value] (rng returns value - 1).
LudoRng rolls(List<int> values) => ScriptedRng([for (final v in values) v - 1]);

Seat human(int colour, {List<int>? pieces}) => Seat(
  id: 'h$colour',
  name: 'Human $colour',
  colour: colour,
  pieces: pieces ?? const [Progress.base, Progress.base, Progress.base, Progress.base],
);

Seat bot(int colour, {Personality personality = Personality.averageJoe, List<int>? pieces}) =>
    Seat.ai(
      id: 'ai$colour',
      name: 'AI $colour',
      colour: colour,
      personality: personality,
    ).copyWith(pieces: pieces);

/// A game mid-play: [turn] is about to use [die].
GameState position(
  List<Seat> seats, {
  int turn = 0,
  int? die,
  RuleSet rules = const RuleSet(startAssist: false),
}) => GameState(
  rules: rules,
  seats: seats,
  turn: turn,
  phase: die == null ? Phase.roll : Phase.move,
  die: die,
);

const b = Progress.base;
const h = Progress.home;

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
        final other = owner.putIfAbsent(cell, () => i);
        expect(s.sameSide(other, i), isTrue, reason: 'opponents share cell $cell');
      }
    }
  }
  expect(s.phase == Phase.move, s.die != null, reason: 'a roll to spend, and only then');
  if (s.isOver) expect(s.finishOrder, hasLength(s.seats.length));
}
