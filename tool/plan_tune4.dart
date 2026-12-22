// Planning weights at a four-player table, one planner against three
// one-move AIs (an even share is 25%): dart run tool/plan_tune4.dart
import 'package:ludo_engine/ludo_engine.dart';

import 'plan_check.dart';

double four(
  Chooser a,
  Chooser b, {
  int games = 2000,
  RuleSet rules = const RuleSet(adaptiveAi: false),
}) {
  var wins = 0;
  for (var seed = 0; seed < games; seed++) {
    final rng = SeededRng(seed);
    final me = seed % 4;
    var s = Engine.newGame(
      rules: rules,
      seats: [
        for (var c = 0; c < 4; c++)
          Seat.ai(id: 'p$c', name: 'p$c', colour: c, personality: Personality.averageJoe),
      ],
      firstTurn: seed % 4,
    );
    while (!s.isOver) {
      s = Engine.apply(s, (s.turn == me ? a : b)(s, rng), rng).state;
    }
    if (s.finishOrder.first == me) wins++;
  }
  return wins / games;
}

void main() {
  String p(double x) => '${(x * 100).toStringAsFixed(1)}%';
  final sets = <String, AiWeights>{
    'greedy (even share)': const AiWeights(),
    'risk 2': const AiWeights(risk: 2),
    'risk 2, danger 4, escape 3': const AiWeights(risk: 2, danger: 4, escape: 3),
    'risk 2, danger 2': const AiWeights(risk: 2, danger: 2),
    'risk 3, no blocks': const AiWeights(risk: 3, block: 0, homeBlock: 0),
  };
  for (final MapEntry(key: name, value: w) in sets.entries) {
    final chooser = name.startsWith('greedy') ? greedy : planner(w);
    print(
      '${name.padRight(28)} kept ${p(four(chooser, greedy))}  one ${p(four(chooser, greedy, rules: const RuleSet(adaptiveAi: false, bankSixes: false)))}',
    );
  }
}
