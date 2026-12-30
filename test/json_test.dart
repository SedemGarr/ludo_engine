import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  Map<String, Object?> game() => position([
    human(0, pieces: [10, b, b, b]),
    human(2),
  ], die: 3).toJson();

  test('malformed actions and events are format exceptions', () {
    for (final json in <Map<String, Object?>>[
      {},
      {'type': 'roll'},
      {'type': 'cheat', 'seat': 0},
      {'type': 'roll', 'seat': '0'},
      {'type': 'roll', 'seat': 0.5},
      {'type': 'roll', 'seat': double.infinity},
      {'type': 'move', 'seat': 0, 'piece': '1', 'to': 3},
      {'type': 'move', 'seat': 0, 'piece': 1},
    ]) {
      expect(() => GameAction.fromJson(json), throwsFormatException, reason: '$json');
    }
    for (final json in <Map<String, Object?>>[
      {'type': 'rolled', 'seat': 0},
      {'type': 'rolled', 'seat': 0, 'value': 3, 'assisted': 'no'},
      {'type': 'gameEnded'},
      {'type': 'gameEnded', 'finishOrder': 'me'},
    ]) {
      expect(() => GameEvent.fromJson(json), throwsFormatException, reason: '$json');
    }
  });

  test('games that cannot be played are format exceptions', () {
    expect(GameState.fromJson(game()).toJson(), game());
    final seats = game()['seats'] as List<Object?>;
    Map<String, Object?> seat(Map<String, Object?> change) => {
      'seats': [
        {...seats[0] as Map<String, Object?>, ...change},
        seats[1],
      ],
    };
    for (final change in <Map<String, Object?>>[
      {'v': GameState.schemaVersion + 1},
      {'rules': null},
      {
        'rules': {'stacking': 'yes'},
      },
      {
        'rules': {'teams': true},
      },
      {'die': 42},
      {'die': null},
      {'turn': 2},
      {'phase': 'dance'},
      {
        'finishOrder': [0, 0],
      },
      {
        'bank': [7],
      },
      {
        'labour': {'x': 0},
      },
      {
        'benched': {
          '4': [1],
        },
      },
      {'seats': null},
      {
        'seats': [seats[0]],
      },
      seat({'id': null}),
      seat({'colour': 9}),
      seat({'colour': 2}),
      seat({
        'pieces': [1],
      }),
      seat({
        'pieces': [57, b, b, b],
      }),
      seat({'personality': 'grumpy'}),
      seat({'stats': 3}),
    ]) {
      final json = {...game(), ...change};
      expect(() => GameState.fromJson(json), throwsFormatException, reason: '$change');
    }
  });

  test('a raider reads back, and its place is on the board', () {
    expect(Progress.isValid(Progress.raid(11, 5)), isTrue);
    expect(Progress.isValid(Progress.raid(11, 6)), isFalse);
    expect(Progress.isValid(Progress.raid(60, 1)), isFalse);
  });

  test('weights that are not numbers keep their defaults', () {
    expect(AiWeights.fromJson({'danger': 6, 'wall': 'x'}).toJson(), {
      ...const AiWeights().toJson(),
      'danger': 6,
    });
  });

  test('seats cannot be changed in place, however the state was made', () {
    final start = Engine.newGame(rules: const RuleSet(), seats: [human(0), human(2)]);
    for (final s in [
      start,
      Engine.apply(start, const RollAction(0), rolls([])).state,
      GameState.fromJson(start.toJson()),
    ]) {
      expect(() => s.seats[0] = human(1), throwsUnsupportedError);
    }
  });
}
