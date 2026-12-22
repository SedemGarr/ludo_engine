// Plays the planning AI against the one-move AI: dart run tool/plan_check.dart
import 'package:ludo_engine/ludo_engine.dart';

typedef Chooser = GameAction Function(GameState, LudoRng);

/// Today's hardest AI before planning: the best-scoring single move.
GameAction greedy(GameState s, LudoRng rng) {
  if (s.phase == Phase.roll) return RollAction(s.turn);
  final ranked = AiPlayer.rank(s);
  if (ranked.isEmpty) return PassAction(s.actor);
  final m = ranked.first.move;
  return MoveAction(s.actor, piece: m.piece, to: m.to, roll: m.roll);
}

Chooser planner([AiWeights w = const AiWeights()]) => (s, rng) {
  if (s.phase == Phase.roll) return RollAction(s.turn);
  final m = AiPlayer.plan(s, rng, weights: w);
  return m == null
      ? PassAction(s.actor)
      : MoveAction(s.actor, piece: m.piece, to: m.to, roll: m.roll);
};

double match(
  Chooser a,
  Chooser b, {
  int games = 600,
  RuleSet rules = const RuleSet(adaptiveAi: false),
}) {
  var wins = 0;
  for (var seed = 0; seed < games; seed++) {
    final rng = SeededRng(seed);
    var s = Engine.newGame(
      rules: rules,
      seats: [
        Seat.ai(id: 'a', name: 'a', colour: 0, personality: Personality.averageJoe),
        Seat.ai(id: 'b', name: 'b', colour: 2, personality: Personality.averageJoe),
      ],
      firstTurn: seed,
    );
    while (!s.isOver) {
      s = Engine.apply(s, (s.turn == 0 ? a : b)(s, rng), rng).state;
    }
    if (s.finishOrder.first == 0) wins++;
  }
  return wins / games;
}

void main(List<String> args) => run(args);

void run(List<String> args) {
  final games = args.isEmpty ? 600 : int.parse(args.first);
  String pct(double x) => '${(x * 100).toStringAsFixed(1)}%';
  final sw = Stopwatch()..start();
  print('planner vs greedy, default rules: ${pct(match(planner(), greedy, games: games))}');
  print(
    'planner vs greedy, one six at a time: '
    '${pct(match(planner(), greedy, games: games, rules: const RuleSet(adaptiveAi: false, bankSixes: false)))}',
  );
  print('greedy vs greedy (fairness check): ${pct(match(greedy, greedy, games: games))}');
  print('took ${sw.elapsed.inSeconds}s');
}
