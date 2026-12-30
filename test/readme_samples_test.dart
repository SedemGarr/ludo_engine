import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

// The README's samples, so they can't go stale.
void main() {
  test('quick start plays a game to the end', () {
    final rng = SeededRng(7);
    var state = Engine.newGame(
      rules: const RuleSet(safeSquares: true),
      seats: [
        Seat.ai(id: 'ama', name: 'Ama', colour: 0, personality: Personality.vicious),
        Seat.ai(id: 'esi', name: 'Esi', colour: 2, personality: Personality.pacifist),
      ],
    );
    while (!state.isOver) {
      state = Engine.apply(state, AiPlayer.decide(state, rng), rng).state;
    }
    expect(state.finishOrder, hasLength(2));
  });

  test('a turn: roll, then pick from the current moves', () {
    final rng = SeededRng(1);
    var state = Engine.newGame(
      rules: const RuleSet(),
      seats: [
        const Seat(id: 'a', name: 'A', colour: 0),
        const Seat(id: 'b', name: 'B', colour: 2),
      ],
    );
    final player = state.turn;
    while (state.phase == Phase.roll && state.turn == player) {
      state = Engine.apply(state, RollAction(player), rng).state;
    }
    expect(state.dice.first, 6, reason: 'start assist: the first roll is a six');
    final move = Engine.currentMoves(state).first;
    state = Engine.apply(
      state,
      MoveAction(state.actor, piece: move.piece, to: move.to, roll: move.roll),
      rng,
    ).state;
    expect(state.seats[0].pieces, contains(0));
  });
}
