// Plays AI weight sets against a random mover and against the default AI,
// to tune weights. Run: dart run tool/tune.dart
import 'package:ludo_engine/ludo_engine.dart';

typedef Chooser = GameAction Function(GameState, LudoRng);

GameAction randomMover(GameState s, LudoRng rng) {
  if (s.phase == Phase.roll) return RollAction(s.turn);
  final moves = Engine.currentMoves(s);
  final m = moves[rng.nextInt(moves.length)];
  return MoveAction(s.actor, piece: m.piece, to: m.to, roll: m.roll);
}

Chooser ai(AiWeights w) =>
    (s, rng) => AiPlayer.decide(s, rng, weights: w);

double match(Chooser a, Chooser b, {int games = 2000}) {
  var wins = 0;
  for (var seed = 0; seed < games; seed++) {
    final rng = SeededRng(seed);
    var s = Engine.newGame(
      rules: const RuleSet(hardcoreAi: true, adaptiveAi: false),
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

void main() {
  const base = AiWeights();
  final candidates = <String, AiWeights>{
    'lb16 d2/2': const AiWeights(leaveBase: 16, danger: 2, escape: 2),
    'lb20 d2/2': const AiWeights(leaveBase: 20, danger: 2, escape: 2),
    'lb24 d2/2': const AiWeights(leaveBase: 24, danger: 2, escape: 2),
    'lb20 d3/2': const AiWeights(leaveBase: 20, danger: 3, escape: 2),
    'lb20 d2/1': const AiWeights(leaveBase: 20, danger: 2, escape: 1),
  };
  print('${'weights'.padRight(34)} vs random   vs default');
  for (final MapEntry(key: name, value: w) in candidates.entries) {
    final r = match(ai(w), randomMover);
    final d = match(ai(w), ai(base));
    print(
      '${name.padRight(34)} ${(r * 100).toStringAsFixed(1).padLeft(7)}%  ${(d * 100).toStringAsFixed(1).padLeft(9)}%',
    );
  }
}
