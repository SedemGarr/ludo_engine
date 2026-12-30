# @wayyyoutgames/ludo-engine

The rules and computer players of [Six-Me-Ludo](https://play.google.com/store/apps/details?id=com.wayyyoutgames.six.me.ludo), in TypeScript. No dependencies: it runs in a browser, on a server or in a test.

- **Immutable and deterministic.** Give it a game state and an action; get back the next state and a list of events saying what happened. The same state, action and dice always give the same result.
- **Eighteen house rules**, from safe squares and stacking to backward captures and catch-up sixes, plus Ghanaian side kicks, home kicks and labourers, and two against two.
- **Computer players with personalities** (peaceful, average, vicious) that can shift with how the game treats them.
- **Plain JSON.** States, actions and events are ordinary objects, ready to save or send.
- **The same game as in Dart.** It replays the same recorded games as the [ludo_engine](https://pub.dev/packages/ludo_engine) package, move for move, so a Flutter app and a Node server can share one.

## Quick start

```sh
npm install @wayyyoutgames/ludo-engine
```

```js
import { aiSeat, apply, decide, newGame, SeededRng } from '@wayyyoutgames/ludo-engine';

const rng = new SeededRng(7);
let state = newGame({
  rules: { safeSquares: true },
  seats: [
    aiSeat({ id: 'ama', name: 'Ama', colour: 0, personality: 'vicious' }),
    aiSeat({ id: 'esi', name: 'Esi', colour: 2, personality: 'pacifist' }),
  ],
});

while (state.phase !== 'ended') {
  const result = apply(state, decide(state, rng), rng);
  for (const event of result.events) {
    if (event.type === 'captured') console.log(`${state.seats[event.by].name} captured a piece!`);
  }
  state = result.state;
}
console.log(`Winner: ${state.seats[state.finishOrder[0]].name}`);
```

## Playing a game

Use `newSeat` for people and `aiSeat` for computer players. Colours are 0 to 3, going round the board.

A turn has two steps. In the `roll` phase the player rolls; in the `move` phase they pick one of the moves the roll allows, or pass.

```js
import { actor, apply, cryptoRng, currentMoves } from '@wayyyoutgames/ludo-engine';

// Roll. A six is kept, and the phase stays 'roll' to roll again. If no move is
// possible, the turn passes to the next player.
const player = state.turn;
while (state.phase === 'roll' && state.turn === player) {
  state = apply(state, { type: 'roll', seat: player }, cryptoRng).state;
}

// Choose. Each move has the roll it spends.
if (state.phase === 'move') {
  const { piece, to, roll } = currentMoves(state)[0];
  state = apply(state, { type: 'move', seat: actor(state), piece, to, roll }, cryptoRng).state;
}
```

- When a roll leaves no legal move, the engine says so with a `noMoves` event and passes the turn on by itself.
- An action out of turn or against the rules throws `IllegalActionError`, so a server can apply players' actions as they come.
- For a computer player, `decide(state, rng)` returns the action to take.
- When a player leaves, `aiTakeover(state, seat)` hands their seat to the computer.

`cryptoRng` gives unpredictable dice, for real games. `SeededRng` gives the same dice every time, for tests and replays. For your own, pass any object with a `nextInt(max)` method.

## House rules

Pass the ones you want to `newGame`. The rest are as in `DEFAULT_RULES`, the commonest way to play.

| Rule | Default | What it does |
|---|---|---|
| `safeSquares` | off | Start squares, and the square 8 steps after each, are safe from capture |
| `threeSixesForfeit` | off | A third six in a row ends the turn without a move |
| `stacking` | on | Your own pieces may share a square. Two or more are a wall: nobody else can land on, pass or kick them |
| `wallsStopOwn` | on | Your wall stops your other pieces too: they can join it, but not pass it |
| `exactRollHome` | on | Reaching home needs the exact number; when off, overshooting lands home |
| `backwardCaptures` | on | A piece may move backwards, but only to capture |
| `startAssist` | on | Each player's first roll is a six |
| `catchUpAssist` | off | With no pieces in play, the next roll is a six, as long as it can bring one out |
| `extraTurnOnCapture` | off | Capturing earns another roll |
| `extraTurnOnHome` | off | Bringing a piece home earns another roll |
| `bankSixes` | on | A six is kept and rolled again before moving; the rolls are then spent in any order, on any pieces |
| `sideKicks` | off | Landing on a square also kicks an opponent straight across the arm, and slides there. If the slide goes backwards, stopping short of it is offered too |
| `homeKicks` | off | Pieces can be kicked in their home column |
| `labourers` | off | Kick a player's last piece in play and their rolls are yours until they throw a six |
| `adaptiveAi` | on | Computer players' personalities shift with how the game treats them |
| `hardcoreAi` | off | Computer players always take their best move instead of a weighted pick |
| `endWhenHumansDone` | on | The game ends once every human has finished |
| `teams` | off | Two against two: seats opposite each other are partners. They can't kick each other, they pass each other's walls, and whoever is home first rolls for the other. Needs four seats |

## Drawing the board

The board is 15 × 15 cells, numbered `row * 15 + col`. Each number in a seat's `pieces` is how far that piece is from its own start:

| Progress | Where |
|---|---|
| `Progress.base` (-100) | Waiting in its corner |
| 0 to 50 | On the shared track, 0 being its start square |
| 51 to 55 | Its own coloured lane |
| `Progress.home` (56) | Home, in the centre |

A piece can also be at -1 after a backward capture, and above 1000 with `homeKicks`. You don't need to handle those yourself: `cellOf(colour, progress, piece)` gives the cell to draw any piece on. `moved` events list the cells passed through in `hops`, for animating a step at a time.

`RING`, `STRETCHES`, `HOMES` and `BASE_SLOTS` have the cells of the board itself.

## Saving and online play

A state is plain JSON. Save it as it is, and read it back with `normalizeState`, which fills in anything your database dropped or that was added since, and throws a `RangeError` if what's left can't be played.

Each action raises the state's `seq` by one. Send it along with each action and reject any that don't match, and players can never act on an out-of-date board. On a server, roll with `cryptoRng` and never let players send their own dice.

## Computer players

- **`pacifist`** never captures, except when bringing a piece out lands on someone.
- **`averageJoe`** weighs captures like any other move.
- **`vicious`** goes out of its way to capture, especially whoever is winning.

With `adaptiveAi`, a player's reputation decides: capturing lowers it and passing up a capture raises it, so a peaceful player that keeps getting kicked turns vicious.

`rank(state)` scores every move the computer would consider. To change how it plays, pass your own weights: `decide(state, rng, weightsFrom({ danger: 6 }))`.

## Licence

MIT. See LICENSE.
