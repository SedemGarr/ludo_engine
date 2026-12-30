import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Games with house rules picked at random, for the mixes nobody thinks to
/// try. Seeded, so a failure can be played again.
void main() {
  final names = const RuleSet().toJson().keys.toList();

  // The game being played, so a failure names the one it was in.
  var game = '';
  tearDown(() => printOnFailure(game));

  void play(int seed, {Map<String, Object?> fixed = const {}}) {
    final rng = SeededRng(seed);
    final rules = RuleSet.fromJson({for (final n in names) n: rng.nextInt(2) == 1, ...fixed});
    final colours = [0, 1, 2, 3];
    for (var drop = rules.teams ? 0 : rng.nextInt(3); drop > 0; drop--) {
      colours.removeAt(rng.nextInt(colours.length));
    }
    final start = Engine.newGame(
      rules: rules,
      seats: [for (final c in colours) bot(c, personality: Personality.values[rng.nextInt(3)])],
    );
    final on = [
      for (final n in names)
        if (rules.toJson()[n] == true) n,
    ];
    game = 'seed $seed, colours $colours, rules: ${on.join(', ')}';
    final end = playOut(start, rng, (s) => AiPlayer.decide(s, rng), check: checkInvariants).state;
    expect(GameState.fromJson(end.toJson()).toJson(), end.toJson());
  }

  for (var batch = 0; batch < 4; batch++) {
    test('any mix of house rules plays to the end (${batch + 1} of 4)', () {
      for (var seed = batch * 100; seed < (batch + 1) * 100; seed++) {
        play(seed);
      }
    });
  }

  // The mix that used to get stuck, on a start nobody would leave.
  for (final stacking in [true, false]) {
    test('catch-up sixes moved one by one play to the end (stacking: $stacking)', () {
      for (var seed = 0; seed < 60; seed++) {
        play(
          seed,
          fixed: {
            'catchUpAssist': true,
            'bankSixes': false,
            'threeSixesForfeit': false,
            'teams': true,
            'stacking': stacking,
          },
        );
      }
    });
  }
}
