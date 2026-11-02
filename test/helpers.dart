import 'package:ludo_engine/ludo_engine.dart';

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
