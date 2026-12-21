// Port of lib/src/ai.dart. Integer scores only, so both engines pick identically.
import { type GameAction, currentMoves } from './engine.js';
import { Progress, RING_LENGTH, cellOf, effective, isInPlay, isSafeRing, ringIndex, startRing } from './geometry.js';
import { type LegalMove, isCapture, reachesHome } from './moves.js';
import type { LudoRng } from './rng.js';
import {
  type GameState,
  type Personality,
  activeSeats,
  actor,
  effectivePersonality,
  hasPiecesInPlay,
  totalProgress,
} from './state.js';

/** How much the computer values each feature of a move. Whole numbers only. */
export interface AiWeights {
  /** Per step of progress gained. */
  progress: number;
  /** Bringing a piece out of base. */
  leaveBase: number;
  /** Extra for leaving base when no other piece is in play. */
  leaveBaseWhenEmpty: number;
  /** Bringing a piece home. */
  home: number;
  /** Entering the home stretch. */
  enterStretch: number;
  /** A capture, to a pacifist (negative: it would rather not). */
  capturePacifist: number;
  /** A capture, to an average Joe. */
  captureAverage: number;
  /** A capture, to a vicious player. */
  captureVicious: number;
  /** Capturing the opponent who's furthest ahead. */
  target: number;
  /** Per 10 steps the captured piece had travelled. */
  victimProgress: number;
  /** Per opponent piece that could capture you where you land. */
  danger: number;
  /** Per opponent piece threatening the cell you leave. */
  escape: number;
  /** Landing on a safe square. */
  safeSquare: number;
  /** Landing on an own piece to make a wall. */
  wall: number;
  /** Added to every option in casual mode, so weak moves still get picked sometimes. */
  casualFloor: number;
}

/** Weights tuned by playing thousands of games. */
export const DEFAULT_WEIGHTS: AiWeights = {
  progress: 2,
  leaveBase: 20,
  leaveBaseWhenEmpty: 6,
  home: 18,
  enterStretch: 6,
  capturePacifist: -30,
  captureAverage: 10,
  captureVicious: 22,
  target: 8,
  victimProgress: 3,
  danger: 3,
  escape: 2,
  safeSquare: 5,
  wall: 4,
  casualFloor: 4,
};

/** Weights from JSON. Unknown keys are ignored and missing ones fall back to the defaults. */
export function weightsFrom(json: Record<string, unknown> | null | undefined): AiWeights {
  const out = { ...DEFAULT_WEIGHTS };
  for (const key of Object.keys(out) as (keyof AiWeights)[]) {
    const value = json?.[key];
    if (typeof value === 'number' && Number.isFinite(value)) out[key] = Math.trunc(value);
  }
  return out;
}

const captureFor = (w: AiWeights, p: Personality): number =>
  p === 'pacifist' ? w.capturePacifist : p === 'averageJoe' ? w.captureAverage : w.captureVicious;

/** The computer's action for the player to act: a roll, a move or a pass. */
export function decide(state: GameState, rng: LudoRng, weights: AiWeights = DEFAULT_WEIGHTS): GameAction {
  const seat = actor(state);
  if (state.phase === 'roll') return { type: 'roll', seat };
  const move = chooseMove(state, rng, weights);
  return move === null
    ? { type: 'pass', seat }
    : { type: 'move', seat, piece: move.piece, to: move.to, roll: move.roll };
}

/** The move the computer plays, or null to pass. */
export function chooseMove(state: GameState, rng: LudoRng, weights: AiWeights = DEFAULT_WEIGHTS): LegalMove | null {
  const candidates = rank(state, weights);
  if (candidates.length === 0) return null;

  if (state.rules.hardcoreAi) {
    const best = candidates[0].score;
    const ties = candidates.filter((c) => c.score === best);
    return ties.length === 1 ? ties[0].move : ties[rng.nextInt(ties.length)].move;
  }

  const lowest = candidates[candidates.length - 1].score;
  const shares = candidates.map((c) => c.score - lowest + weights.casualFloor);
  let pick = rng.nextInt(shares.reduce((a, b) => a + b, 0));
  for (let i = 0; i < candidates.length; i++) {
    pick -= shares[i];
    if (pick < 0) return candidates[i].move;
  }
  return candidates[candidates.length - 1].move;
}

/** A legal move with the computer's score for it. Higher is better. */
export interface ScoredMove {
  move: LegalMove;
  score: number;
}

/** The moves the player to act would consider, by personality, best first. */
export function rank(state: GameState, weights: AiWeights = DEFAULT_WEIGHTS): ScoredMove[] {
  const personality = effectivePersonality(state.seats[actor(state)], state.rules);
  const options = filter(currentMoves(state), personality, state.rules.hardcoreAi);
  const target = leader(state);
  const scored = options.map((m) => ({ move: m, score: score(state, m, personality, target, weights) }));
  // Insertion sort, stable, matching the Dart engine.
  for (let i = 1; i < scored.length; i++) {
    const item = scored[i];
    let j = i - 1;
    while (j >= 0 && scored[j].score < item.score) {
      scored[j + 1] = scored[j];
      j--;
    }
    scored[j + 1] = item;
  }
  return scored;
}

function filter(moves: LegalMove[], personality: Personality, hardcore: boolean): LegalMove[] {
  switch (personality) {
    case 'pacifist':
      return moves.filter((m) => !isCapture(m) || m.kind === 'leaveBase');
    case 'averageJoe':
      return moves;
    case 'vicious': {
      if (!hardcore) return moves;
      const kicks = moves.filter(isCapture);
      return kicks.length === 0 ? moves : kicks;
    }
  }
}

/** The opponent furthest ahead, who non-pacifists like to knock back. */
function leader(state: GameState): number | null {
  let result: number | null = null;
  let best = -1;
  for (const i of activeSeats(state)) {
    if (i === actor(state)) continue;
    const progress = totalProgress(state.seats[i]);
    if (progress > best) {
      best = progress;
      result = i;
    }
  }
  return result;
}

/** What `m` is worth to the player to act. `target` is the opponent they most want to knock back. */
export function score(
  state: GameState,
  m: LegalMove,
  personality: Personality,
  target: number | null,
  w: AiWeights,
): number {
  const seat = state.seats[actor(state)];
  const from = m.from === Progress.base ? Progress.behindStart : effective(m.from);
  const to = effective(m.to);
  let s = (to - from) * w.progress;

  if (m.kind === 'leaveBase') {
    s += w.leaveBase;
    if (!hasPiecesInPlay(seat)) s += w.leaveBaseWhenEmpty;
  }
  if (reachesHome(m)) {
    s += w.home;
  } else if (to >= Progress.firstStretch && from <= Progress.lastRing) {
    s += w.enterStretch;
  }

  for (const victim of m.captures) {
    s += captureFor(w, personality);
    const victimProgress = effective(state.seats[victim.seat].pieces[victim.piece]) + 1;
    s += Math.trunc((victimProgress * w.victimProgress) / 10);
    if (victim.seat === target && personality !== 'pacifist') s += w.target;
  }

  const ring = ringIndex(seat.colour, m.to);
  if (ring !== null && joinsOwn(state, m.piece, m.to)) s += w.wall;
  else s -= w.danger * threats(state, m.to);
  if (m.from !== Progress.base && !joinsOwn(state, m.piece, m.from)) s += w.escape * threats(state, m.from);

  if (state.rules.safeSquares && ring !== null && isSafeRing(ring)) s += w.safeSquare;
  return s;
}

/** Whether `piece` at `progress` shares a cell with another of its own. */
function joinsOwn(state: GameState, piece: number, progress: number): boolean {
  const me = state.seats[actor(state)];
  const cell = cellOf(me.colour, progress);
  return me.pieces.some((p, i) => i !== piece && isInPlay(p) && cellOf(me.colour, p) === cell);
}

/** Opponent pieces that could capture the acting player's piece at `progress` on their next roll. */
export function threats(state: GameState, progress: number): number {
  const me = state.seats[actor(state)];
  const ring = ringIndex(me.colour, progress);
  if (ring === null) return 0;
  if (state.rules.safeSquares && isSafeRing(ring)) return 0;

  let count = 0;
  state.seats.forEach((enemy, s) => {
    if (s === actor(state)) return;
    for (const p of enemy.pieces) {
      if (p === Progress.base) {
        if (ring === startRing(enemy.colour)) count++;
        continue;
      }
      const theirs = ringIndex(enemy.colour, p);
      if (theirs === null) continue;
      const ahead = (ring - theirs + RING_LENGTH) % RING_LENGTH;
      if (ahead >= 1 && ahead <= 6 && p + ahead <= Progress.lastRing) {
        count++;
        continue;
      }
      const behind = (theirs - ring + RING_LENGTH) % RING_LENGTH;
      if (state.rules.backwardCaptures && behind >= 1 && behind <= 6) count++;
    }
  });
  return count;
}
