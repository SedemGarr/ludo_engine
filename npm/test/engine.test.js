import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

import {
  actor,
  aiSeat,
  aiTakeover,
  apply,
  cellOf,
  cryptoRng,
  currentMoves,
  decide,
  DEFAULT_RULES,
  DEFAULT_WEIGHTS,
  IllegalActionError,
  newGame,
  newSeat,
  normalizeState,
  Progress,
  SeededRng,
  weightsFrom,
} from '@wayyyoutgames/ludo-engine';

const { base, home } = Progress;

/** Rolls exactly these, in order. */
const rolls = (...values) => ({ nextInt: () => values.shift() - 1 });

/** A game mid-play, with these pieces, where the first player is about to use `die`. */
function position(pieces, die, rules = {}) {
  const state = newGame({
    rules: { startAssist: false, ...rules },
    seats: pieces.map((_, i) => newSeat({ id: `p${i}`, name: `P${i}`, colour: i * 2 })),
  });
  pieces.forEach((p, i) => (state.seats[i].pieces = p));
  return { ...state, phase: 'move', die };
}

const types = (result) => result.events.map((e) => e.type);

// The games the Dart package recorded (tool/gen_fixtures.dart).
const fixtures = new URL('../../fixtures/', import.meta.url);
for (const file of readdirSync(fixtures).filter((f) => f.endsWith('.json'))) {
  test(`replays ${file} as Dart played it`, () => {
    const fixture = JSON.parse(readFileSync(new URL(file, fixtures), 'utf8'));
    const rng = new SeededRng(fixture.seed);
    let state = normalizeState(fixture.start);
    fixture.steps.forEach((step, i) => {
      const action = decide(state, rng);
      assert.deepEqual(action, step.action, `action ${i}`);
      const result = apply(state, action, rng);
      assert.deepEqual(result.events, step.events, `events ${i}`);
      state = result.state;
      if (step.state) assert.deepEqual(state, step.state, `state ${i}`);
    });
    assert.deepEqual(state, fixture.final);
  });
}

test('SeededRng matches Dart, and carries on from its state', () => {
  const rng = new SeededRng(1);
  assert.deepEqual([rng.nextUint32(), rng.nextUint32()], [2693262067, 11749833]);
  assert.equal(new SeededRng(rng.state).nextUint32(), 2265367787);
});

test('cryptoRng rolls every number about as often', () => {
  const counts = Array(6).fill(0);
  for (let i = 0; i < 60000; i++) counts[cryptoRng.nextInt(6)]++;
  for (const count of counts) assert.ok(Math.abs(count - 10000) < 600, String(counts));
});

test('the README quick start plays to the end', () => {
  const rng = new SeededRng(7);
  let state = newGame({
    rules: { safeSquares: true },
    seats: [
      aiSeat({ id: 'ama', name: 'Ama', colour: 0, personality: 'vicious' }),
      aiSeat({ id: 'esi', name: 'Esi', colour: 2, personality: 'pacifist' }),
    ],
  });
  while (state.phase !== 'ended') state = apply(state, decide(state, rng), rng).state;
  assert.equal(state.finishOrder.length, 2);
});

test('a turn by hand: roll, then pick a move', () => {
  let state = newGame({
    seats: [newSeat({ id: 'a', name: 'A', colour: 0 }), newSeat({ id: 'b', name: 'B', colour: 2 })],
  });
  while (state.phase === 'roll') {
    state = apply(state, { type: 'roll', seat: state.turn }, rolls(3)).state;
  }
  assert.deepEqual([...state.bank, state.die], [6, 3], 'the first roll is a six, which is kept');
  const { piece, to, roll } = currentMoves(state)[0];
  state = apply(state, { type: 'move', seat: actor(state), piece, to, roll }, cryptoRng).state;
  assert.ok(state.seats[0].pieces.includes(0));
  assert.equal(state.seq, 3);
});

test('newGame sorts the seats, fills in the rules and copies what it is given', () => {
  const seats = [newSeat({ id: 'b', name: 'B', colour: 3 }), newSeat({ id: 'a', name: 'A', colour: 1 })];
  const state = newGame({ seats, rules: { sideKicks: true }, firstTurn: -1 });
  assert.deepEqual(state.seats.map((s) => s.id), ['a', 'b']);
  assert.deepEqual(state.rules, { ...DEFAULT_RULES, sideKicks: true });
  assert.equal(state.turn, 1);
  assert.notEqual(state.seats[0], seats[1]);
});

test('newGame refuses games that cannot be played', () => {
  const seat = (colour) => newSeat({ id: `${colour}`, name: '', colour });
  for (const colours of [[], [0], [0, 0], [0, 4], [-1, 0], [0, 1.5], [0, 1, 2, 3, 0]]) {
    assert.throws(() => newGame({ seats: colours.map(seat) }), RangeError, String(colours));
  }
});

test('apply never changes the state it is given', () => {
  const state = position([[10, base, base, base], [base, base, base, base]], 3);
  const before = structuredClone(state);
  apply(state, { type: 'move', seat: 0, piece: 0, to: 13 }, cryptoRng);
  assert.deepEqual(state, before);
});

test('illegal actions are refused', () => {
  const state = position([[10, base, base, base], [base, base, base, base]], 3);
  for (const action of [
    { type: 'roll', seat: 0 },
    { type: 'pass', seat: 1 },
    { type: 'move', seat: 0, piece: 0, to: 14 },
    { type: 'move', seat: 0, piece: 1, to: 0 },
    { type: 'move', seat: 0, piece: 0, to: 13, roll: 4 },
    { type: 'move', seat: 0 },
    { type: 'cheat', seat: 0 },
    { seat: 0 },
  ]) {
    assert.throws(() => apply(state, action, cryptoRng), IllegalActionError, JSON.stringify(action));
  }
  assert.throws(
    () => apply({ ...state, phase: 'ended' }, { type: 'pass', seat: 0 }, cryptoRng),
    IllegalActionError,
  );
});

test('a capture sends the piece back to base', () => {
  // Colour 2 starts 26 cells after colour 0, so its 0 is colour 0's 26.
  const state = position([[24, base, base, base], [0, base, base, base]], 2);
  const result = apply(state, { type: 'move', seat: 0, piece: 0, to: 26 }, cryptoRng);
  assert.deepEqual(types(result), ['moved', 'captured', 'turnChanged']);
  assert.equal(result.state.seats[1].pieces[0], base);
  assert.equal(result.state.seats[0].stats.kicks, 1);
  assert.equal(cellOf(0, 26), cellOf(2, 0));
});

test('passing up a capture is remembered', () => {
  const state = position([[24, base, base, base], [0, base, base, base]], 2);
  const { seats } = apply(state, { type: 'pass', seat: 0 }, cryptoRng).state;
  assert.equal(seats[0].stats.missedKicks, 1);
  assert.equal(seats[0].reputation, 1);
});

test('the game ends when one player is left', () => {
  const state = position([[55, home, home, home], [5, base, base, base]], 1);
  const result = apply(state, { type: 'move', seat: 0, piece: 0, to: home }, cryptoRng);
  assert.deepEqual(types(result), ['moved', 'reachedHome', 'playerFinished', 'gameEnded']);
  assert.equal(result.state.phase, 'ended');
  assert.deepEqual(result.state.finishOrder, [0, 1]);
});

test('a catch-up six comes only when it can bring a piece out', () => {
  // Colour 2's 26 is colour 0's start: a wall there keeps colour 0 in.
  const rules = { catchUpAssist: true, bankSixes: false };
  const blocked = { ...position([[base, base, base, base], [26, 26, base, base]], null, rules), phase: 'roll' };
  const result = apply(blocked, { type: 'roll', seat: 0 }, rolls(3));
  assert.deepEqual(types(result), ['rolled', 'noMoves', 'turnChanged']);
  assert.equal(result.events[0].assisted, false);
  assert.equal(result.state.turn, 1);

  const open = { ...position([[base, base, base, base], [25, 25, base, base]], null, rules), phase: 'roll' };
  assert.equal(apply(open, { type: 'roll', seat: 0 }, rolls()).events[0].assisted, true);
});

test('normalizeState refuses games that cannot be played', () => {
  const good = position([[10, base, base, base], [base, base, base, base]], 3);
  assert.deepEqual(normalizeState(good), good);
  const seat = (change) => ({ ...good, seats: [{ ...good.seats[0], ...change }, good.seats[1]] });
  for (const bad of [
    null,
    { ...good, v: 2 },
    { ...good, die: 42 },
    { ...good, die: null },
    { ...good, turn: 2 },
    { ...good, phase: 'dance' },
    { ...good, finishOrder: [0, 0] },
    { ...good, bank: [7] },
    { ...good, seats: [good.seats[0]] },
    { ...good, rules: { ...good.rules, teams: true } },
    { ...good, rules: { ...good.rules, stacking: 'yes' } },
    seat({ colour: 9 }),
    seat({ colour: 2 }),
    seat({ pieces: [1] }),
    seat({ pieces: [57, base, base, base] }),
    seat({ personality: 'grumpy' }),
  ]) {
    assert.throws(() => normalizeState(bad), RangeError, JSON.stringify(bad));
  }
});

test('the computer can take over a seat', () => {
  const state = position([[10, base, base, base], [base, base, base, base]], 3);
  const taken = aiTakeover(state, 0, 'vicious');
  assert.equal(taken.seats[0].isAi, true);
  assert.equal(taken.seats[0].reputation, -4);
  assert.equal(state.seats[0].isAi, false);
  assert.equal(decide(taken, cryptoRng).type, 'move');
});

test('a state survives JSON, and a database that drops empty values', () => {
  const state = newGame({
    seats: [
      newSeat({ id: 'a', name: 'A', colour: 0, look: 'n1AgEB' }),
      aiSeat({ id: 'b', name: 'B', colour: 2 }),
    ],
  });
  assert.deepEqual(normalizeState(JSON.parse(JSON.stringify(state))), state);
  const { die, finishOrder, ...stored } = state;
  assert.deepEqual(normalizeState(stored), state);
});

test('weights can be changed one at a time', () => {
  assert.deepEqual(weightsFrom({ danger: 6, nonsense: 1, wall: 'x' }), { ...DEFAULT_WEIGHTS, danger: 6 });
  assert.deepEqual(weightsFrom(null), DEFAULT_WEIGHTS);
});
