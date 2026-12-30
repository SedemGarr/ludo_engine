// Records seeded AI games as golden fixtures. The Dart and TypeScript engines
// must both replay them exactly. Regenerate only on a deliberate rules or AI
// change: dart run tool/gen_fixtures.dart
import 'dart:convert';
import 'dart:io';

import 'package:ludo_engine/ludo_engine.dart';

const scenarios = <String, RuleSet>{
  'default': RuleSet(),
  'hardcore': RuleSet(hardcoreAi: true),
  'house_rules': RuleSet(
    safeSquares: true,
    threeSixesForfeit: true,
    stacking: true,
    catchUpAssist: true,
    extraTurnOnCapture: true,
    extraTurnOnHome: true,
    exactRollHome: false,
    endWhenHumansDone: false,
  ),
  'no_backward': RuleSet(backwardCaptures: false, startAssist: false),
  // As games ran before 0.8, which those saved then still do: a wall lets its
  // own player's pieces past.
  'own_walls_open': RuleSet(wallsStopOwn: false),
  // As games ran before 0.4: no walls, and each six moved before the next roll.
  'one_by_one': RuleSet(stacking: false, bankSixes: false),
  'ghana': RuleSet(sideKicks: true, homeKicks: true, labourers: true),
  // Two against two, always four players.
  'teams': RuleSet(teams: true),
  'teams_ghana': RuleSet(
    teams: true,
    sideKicks: true,
    homeKicks: true,
    labourers: true,
    catchUpAssist: true,
    extraTurnOnCapture: true,
  ),
  // A partner's piece can block a start, where a catch-up six is no use.
  'teams_catch_up': RuleSet(
    teams: true,
    stacking: false,
    catchUpAssist: true,
    bankSixes: false,
    extraTurnOnHome: true,
  ),
  'teams_hardcore': RuleSet(teams: true, hardcoreAi: true, extraTurnOnHome: true),
};

Map<String, Object?> record(String name, RuleSet rules, int seed, int players) {
  final colours = players == 2 ? [0, 2] : [for (var c = 0; c < players; c++) c];
  final personalities = Personality.values;
  final start = Engine.newGame(
    rules: rules,
    seats: [
      for (final (i, c) in colours.indexed)
        Seat.ai(id: 'p$c', name: 'P$c', colour: c, personality: personalities[(seed + i) % 3]),
    ],
  );
  final rng = SeededRng(seed);
  var state = start;
  final steps = <Map<String, Object?>>[];
  while (!state.isOver) {
    final action = AiPlayer.decide(state, rng);
    final result = Engine.apply(state, action, rng);
    state = result.state;
    steps.add({
      'action': action.toJson(),
      'events': [for (final e in result.events) e.toJson()],
      if (steps.length % 25 == 0) 'state': state.toJson(),
    });
  }
  return {
    'name': name,
    'seed': seed,
    'start': start.toJson(),
    'steps': steps,
    'final': state.toJson(),
  };
}

void main() {
  final dir = Directory('fixtures')..createSync();
  var count = 0;
  for (final MapEntry(key: name, value: rules) in scenarios.entries) {
    final games = rules.teams ? [(1, 4), (2, 4), (3, 4)] : [(1, 2), (2, 3), (3, 4)];
    for (final (seed, players) in games) {
      final fixture = record(name, rules, seed, players);
      File('${dir.path}/${name}_${players}p_seed$seed.json').writeAsStringSync(jsonEncode(fixture));
      count++;
    }
  }
  print('Wrote $count fixtures to ${dir.path}/');
}
