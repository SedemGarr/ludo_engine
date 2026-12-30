// Reads files, so not in JavaScript.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

/// Replays the golden fixtures that the TypeScript engine also runs. A
/// failure here means the rules or the AI changed behaviour.
void main() {
  final files =
      Directory(
          'fixtures',
        ).listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('fixtures exist', () => expect(files, isNotEmpty));

  for (final file in files) {
    test('replays ${file.uri.pathSegments.last}', () {
      final fixture = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      final rng = SeededRng(fixture['seed'] as int);
      var state = GameState.fromJson(fixture['start'] as Map<String, Object?>);
      final steps = fixture['steps'] as List<Object?>;
      for (final (i, raw) in steps.indexed) {
        final step = raw as Map<String, Object?>;
        final action = AiPlayer.decide(state, rng);
        expect(action.toJson(), step['action'], reason: 'AI action at step $i');
        final result = Engine.apply(state, action, rng);
        expect(
          [for (final e in result.events) e.toJson()],
          step['events'],
          reason: 'events at step $i',
        );
        state = result.state;
        if (step['state'] != null) {
          expect(state.toJson(), step['state'], reason: 'state at step $i');
        }
        // Events survive a JSON round trip.
        for (final e in result.events) {
          expect(GameEvent.fromJson(e.toJson()).toJson(), e.toJson());
        }
      }
      expect(state.toJson(), fixture['final']);
    });
  }
}
