// Plays computer players against each other: one seat with some weights
// against three with others, on every core. Used to tune AiWeights.
// dart run tool/arena.dart '{"danger":6}' [games] [classic|ghana] [salt]
// Differences under about 2 points need far more than the usual 2000 games,
// and the best of a sweep should win again on another salt.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:ludo_engine/ludo_engine.dart';

const classic = RuleSet(adaptiveAi: false, hardcoreAi: true);
const ghana = RuleSet(
  adaptiveAi: false,
  hardcoreAi: true,
  sideKicks: true,
  homeKicks: true,
  labourers: true,
);

/// Wins in [games] for one seat with [w] against three with [other].
int wins(
  AiWeights w,
  AiWeights other,
  RuleSet rules,
  int from,
  int games,
  Personality mood,
  int salt,
) {
  var won = 0;
  for (var g = from; g < from + games; g++) {
    final rng = SeededRng(g * 7919 + salt);
    final hero = g % 4;
    var s = Engine.newGame(
      rules: rules,
      seats: [
        for (var c = 0; c < 4; c++) Seat.ai(id: '$c', name: '$c', colour: c, personality: mood),
      ],
      firstTurn: (g ~/ 4) % 4,
    );
    while (s.finishOrder.isEmpty) {
      final action = AiPlayer.decide(s, rng, weights: s.actor == hero ? w : other);
      s = Engine.apply(s, action, rng).state;
    }
    if (s.finishOrder.first == hero) won++;
  }
  return won;
}

/// The share of [games] one seat wins (an even share is 25%).
Future<String> share(
  AiWeights w, {
  AiWeights other = const AiWeights(),
  RuleSet rules = ghana,
  int games = 2000,
  Personality mood = Personality.averageJoe,
  int salt = 13,
}) async {
  final cores = max(1, Platform.numberOfProcessors - 2);
  final each = games ~/ cores;
  final parts = await Future.wait([
    for (var i = 0; i < cores; i++)
      Isolate.run(() => wins(w, other, rules, i * each, each, mood, salt)),
  ]);
  final n = each * cores;
  final p = parts.reduce((a, b) => a + b) / n;
  return '${(p * 100).toStringAsFixed(1)}% ±${(196 * sqrt(p * (1 - p) / n)).toStringAsFixed(1)}';
}

Future<void> main(List<String> args) async {
  final json = jsonDecode(args.elementAtOrNull(0) ?? '{}') as Map<String, Object?>;
  print(
    await share(
      AiWeights.fromJson(json),
      games: int.parse(args.elementAtOrNull(1) ?? '2000'),
      rules: args.elementAtOrNull(2) == 'classic' ? classic : ghana,
      salt: int.parse(args.elementAtOrNull(3) ?? '13'),
    ),
  );
}
