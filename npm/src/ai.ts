// Port of lib/src/ai.dart. Integer scores only, so both engines pick identically.
import { type GameAction, apply, currentMoves } from './engine.js';
import { Progress, RING_LENGTH, cellOf, effective, isInPlay, isRaid, isSafeRing, ringIndex, startRing } from './geometry.js';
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
  /** When planning: per threat to a piece, per 10 steps it has come; a far threat counts a sixth. */
  risk: number;
  /** When planning, with bankSixes: per opponent piece 7 to 12 cells behind. Off (0) by default. */
  farDanger: number;
  /** When planning, with exactRollHome: per die value (1 to 6) some piece could use next turn. */
  options: number;
  /** When planning: per opponent piece up to six cells behind a wall. */
  block: number;
  /** When planning: a wall on the last six cells before an opponent's home column. */
  homeBlock: number;
  /** When planning: per step of the furthest piece still on its way. Off (0) by default. */
  runner: number;
  /** When planning: per piece out and on its way. Off (0) by default. */
  spreader: number;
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
  risk: 2,
  farDanger: 0,
  options: 4,
  block: 3,
  homeBlock: 6,
  runner: 0,
  spreader: 0,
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
  // At its hardest it plans the whole hand.
  if (state.rules.hardcoreAi) return plan(state, rng, weights);

  const candidates = rank(state, weights);
  if (candidates.length === 0) return null;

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
  return threatsTo(state, actor(state), progress);
}

function threatsTo(state: GameState, seat: number, progress: number): number {
  const me = state.seats[seat];
  const ring = ringIndex(me.colour, progress);
  if (ring === null) return 0;
  if (state.rules.safeSquares && isSafeRing(ring)) return 0;

  let count = 0;
  state.seats.forEach((enemy, s) => {
    if (s === seat) return;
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

/** Options for {@link plan}. */
export interface PlanOptions {
  /** Defaults to the seat's own. */
  personality?: Personality;
  /** The opponent most wanted knocked back; defaults to the leader. */
  target?: number | null;
  /** If given, rules moves out at every step of a plan. */
  allow?: (m: LegalMove) => boolean;
}

/** Rolls a plan looks ahead through, at most, and moves it tries in all. */
const PLAN_DEPTH = 4;
const PLAN_BUDGET = 600;

/** Moves never roll: planning plays them with this, which refuses to. */
const noDice: LudoRng = {
  nextInt() {
    throw new Error('A move rolled a die');
  },
};

/**
 * The move that starts the best plan for every roll in hand, or null to pass.
 * A plan is worth what {@link score} gives each of its moves, plus how much
 * better it leaves what that can't see ({@link shape}). Between equal plans
 * it moves the piece furthest along. `rng` isn't used; it's there for the API.
 */
export function plan(
  state: GameState,
  rng: LudoRng,
  weights: AiWeights = DEFAULT_WEIGHTS,
  { personality, target, allow }: PlanOptions = {},
): LegalMove | null {
  void rng;
  const seat = actor(state);
  const mood = personality ?? effectivePersonality(state.seats[seat], state.rules);
  const aim = target === undefined || target === null ? leader(state) : target;
  const options = (s: GameState) =>
    filter(currentMoves(s), mood, s.rules.hardcoreAi).filter((m) => allow === undefined || allow(m));
  const before = shape(state, seat, weights);
  const play = (s: GameState, m: LegalMove) =>
    apply(s, { type: 'move', seat, piece: m.piece, to: m.to, roll: m.roll }, noDice).state;

  let budget = PLAN_BUDGET;
  const line = (s: GameState, depth: number): number => {
    if (depth === 0 || s.phase !== 'move' || actor(s) !== seat || s.turn !== state.turn) {
      return shape(s, seat, weights) - before;
    }
    const moves = options(s);
    if (moves.length === 0 || budget <= 0) return shape(s, seat, weights) - before;
    let best: number | null = null;
    for (const m of moves) {
      budget--;
      const v = score(s, m, mood, aim, weights) + line(play(s, m), depth - 1);
      if (best === null || v > best) best = v;
    }
    return best!;
  };

  const first = options(state);
  if (first.length === 0) return null;
  const scores = first.map((m) => score(state, m, mood, aim, weights) + line(play(state, m), PLAN_DEPTH - 1));
  // Between equal plans, the one that moves the piece furthest along.
  let pick = 0;
  for (let i = 1; i < first.length; i++) {
    const better = scores[i] > scores[pick] || (scores[i] === scores[pick] && along(first[i]) > along(first[pick]));
    if (better) pick = i;
  }
  return first[pick];
}

/** Opponent pieces 7 to 12 cells behind `seat`'s piece at `progress`, whose way round passes it. */
function farThreats(state: GameState, seat: number, progress: number): number {
  const me = state.seats[seat];
  const ring = ringIndex(me.colour, progress);
  if (ring === null) return 0;
  if (state.rules.safeSquares && isSafeRing(ring)) return 0;
  let count = 0;
  state.seats.forEach((enemy, s) => {
    if (s === seat) return;
    for (const q of enemy.pieces) {
      const theirs = ringIndex(enemy.colour, q);
      if (theirs === null) continue;
      const ahead = (ring - theirs + RING_LENGTH) % RING_LENGTH;
      if (ahead >= 7 && ahead <= 12 && q + ahead <= Progress.lastRing) count++;
    }
  });
  return count;
}

/** How far along the piece a move starts from is, base last. */
const along = (m: LegalMove): number => (m.from === Progress.base ? Progress.base : effective(m.from));

/**
 * What `seat`'s board is worth beyond what {@link score} counts move by move:
 * walls that hold opponents up, the extra risk to pieces far along, and style.
 */
export function shape(state: GameState, seat: number, w: AiWeights): number {
  const me = state.seats[seat];
  const rules = state.rules;
  let s = 0;
  let out = 0;
  let lead: number | null = null;
  const cells = new Map<number, number>();
  for (const p of me.pieces) {
    if (p === Progress.base || p === Progress.home) continue;
    out++;
    const at = effective(p);
    if (lead === null || at > lead) lead = at;
    if (ringIndex(me.colour, p) !== null) {
      const cell = cellOf(me.colour, p);
      cells.set(cell, (cells.get(cell) ?? 0) + 1);
    }
  }
  s += out * w.spreader + (lead ?? 0) * w.runner;

  const walls = new Set<number>();
  for (const p of me.pieces) {
    const ring = ringIndex(me.colour, p);
    if (ring === null) continue;
    const walled = rules.stacking && (cells.get(cellOf(me.colour, p)) ?? 0) > 1;
    if (walled) {
      walls.add(ring);
      continue;
    }
    const far = rules.bankSixes ? farThreats(state, seat, p) : 0;
    s -= far * w.farDanger;
    if (w.risk !== 0) {
      const odds = threatsTo(state, seat, p) * 6 + far;
      s -= Math.trunc((odds * (effective(p) + 1) * w.risk) / 60);
    }
  }

  if (rules.exactRollHome && w.options !== 0) {
    let usable = 0;
    for (let v = 1; v <= 6; v++) {
      const ok = me.pieces.some((p) =>
        p === Progress.base ? v === 6 : p !== Progress.home && (isRaid(p) || p + v <= Progress.home),
      );
      if (ok) usable++;
    }
    s += usable * w.options;
  }

  for (const wall of walls) {
    state.seats.forEach((enemy, o) => {
      if (o === seat) return;
      let holding = false;
      for (const q of enemy.pieces) {
        const theirs = ringIndex(enemy.colour, q);
        if (theirs === null) continue;
        holding = true;
        const gap = (wall - theirs + RING_LENGTH) % RING_LENGTH;
        if (gap >= 1 && gap <= 6 && q + gap <= Progress.lastRing) s += w.block;
      }
      // Their progress at the wall's cell: the last six before their column.
      const atWall = (wall - startRing(enemy.colour) + RING_LENGTH) % RING_LENGTH;
      if (holding && atWall > Progress.lastRing - 6 && atWall <= Progress.lastRing) s += w.homeBlock;
    });
  }
  return s;
}
