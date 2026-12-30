// Port of lib/src/ai.dart. Integer scores only, so both engines pick identically.
import { type GameAction, apply, currentMoves } from './engine.js';
import {
  Progress,
  RING,
  RING_LENGTH,
  across,
  cellOf,
  effective,
  entryAhead,
  hops,
  isInPlay,
  isOnRing,
  isRaid,
  isSafeRing,
  raid,
  raidDepth,
  raidLane,
  ringIndex,
  slideAcross,
  startRing,
} from './geometry.js';
import { type LegalMove, isCapture, legalMoves, reachesHome } from './moves.js';
import type { LudoRng } from './rng.js';
import {
  type GameState,
  type Personality,
  activeSeats,
  actor,
  effectivePersonality,
  hasFinished,
  hasPiecesInPlay,
  movingSeat,
  partnerOf,
  sameSide,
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
  /** With labourers: kicking an opponent's last piece in play, so their rolls are yours until they throw a six. */
  labour: number;
  /** When planning, with labourers: per threat to your own last piece in play. */
  lastPiece: number;
  /** A move that earns another roll. */
  extraTurn: number;
  /** When planning: per opponent piece that could capture one of yours where the plan leaves it. Off (0) by default. */
  exposed: number;
  /** When planning: per 10 steps an opponent's next roll could be expected to take off you. */
  foresight: number;
  /** How strongly a casual pick leans to the better moves: a share is the score over the worst one's, to this power (1 to 3). */
  casualPower: number;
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
  risk: 0,
  farDanger: 0,
  options: 4,
  block: 3,
  homeBlock: 6,
  runner: 0,
  spreader: 0,
  labour: 20,
  lastPiece: 4,
  extraTurn: 8,
  exposed: 0,
  foresight: 15,
  casualPower: 2,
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

  return pickCasually(rank(state, weights), rng, weights);
}

/** One of `candidates`, best first as {@link rank} gives them: better ones more often, but any of them sometimes. */
export function pickCasually(
  candidates: ScoredMove[],
  rng: LudoRng,
  weights: AiWeights = DEFAULT_WEIGHTS,
): LegalMove | null {
  if (candidates.length === 0) return null;

  const lowest = candidates[candidates.length - 1].score;
  const shares = candidates.map((c) => {
    const lead = c.score - lowest + weights.casualFloor;
    return weights.casualPower <= 1 ? lead : weights.casualPower === 2 ? lead * lead : lead * lead * lead;
  });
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
  const options = filter(currentMoves(state), personality);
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

/** A pacifist only makes kicks it can't avoid. Everyone else weighs kicks against their other moves. */
const filter = (moves: LegalMove[], personality: Personality): LegalMove[] =>
  personality !== 'pacifist' ? moves : moves.filter((m) => !isCapture(m) || m.kind === 'leaveBase');

/** The opponent furthest ahead, who non-pacifists like to knock back. */
function leader(state: GameState): number | null {
  let result: number | null = null;
  let best = -1;
  for (const i of activeSeats(state)) {
    if (sameSide(state, i, movingSeat(state)) || hasFinished(state.seats[i])) continue;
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
  const seat = state.seats[movingSeat(state)];
  let s = gain(state, m, personality, target, w);

  const field = new Field(state);
  const ring = ringIndex(seat.colour, m.to);
  if (joinsOwn(state, m.piece, m.to)) {
    if (ring !== null) s += w.wall;
  } else {
    s -= w.danger * field.threats(movingSeat(state), m.to);
  }
  if (m.from !== Progress.base && !joinsOwn(state, m.piece, m.from)) {
    s += w.escape * field.threats(movingSeat(state), m.from);
  }

  if (state.rules.safeSquares && ring !== null && isSafeRing(ring)) s += w.safeSquare;
  return s;
}

/** What `m` gains there and then, whatever the danger where it lands. */
function gain(state: GameState, m: LegalMove, personality: Personality, target: number | null, w: AiWeights): number {
  const rules = state.rules;
  const seat = state.seats[movingSeat(state)];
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

  if (rules.labourers && personality !== 'pacifist') {
    for (const v of new Set(m.captures.map((c) => c.seat))) {
      const kicked = m.captures.filter((c) => c.seat === v).length;
      const out = state.seats[v].pieces.filter(isInPlay).length;
      if (kicked === out && state.labour?.[String(v)] === undefined) s += w.labour;
    }
  }
  // A labourer's roll never earns another.
  if (
    state.mover === undefined &&
    ((rules.extraTurnOnCapture && isCapture(m)) || (rules.extraTurnOnHome && reachesHome(m)))
  ) {
    s += w.extraTurn;
  }
  return s;
}

/** Whether `piece` at `progress` shares a cell with another of its own. */
function joinsOwn(state: GameState, piece: number, progress: number): boolean {
  const me = state.seats[movingSeat(state)];
  const cell = cellOf(me.colour, progress);
  return me.pieces.some((p, i) => i !== piece && isInPlay(p) && cellOf(me.colour, p) === cell);
}

/**
 * Opponent pieces that could capture the acting player's piece at `progress`
 * on their next roll, by whatever kicks the rules allow. Walls in their way count.
 */
export function threats(state: GameState, progress: number): number {
  return new Field(state).threats(movingSeat(state), progress);
}

/** The board by cell, for working out who could kick what. */
class Field {
  /** Per cell, a bit for each seat with a piece there, and with two or more. */
  private readonly here = new Map<number, number>();
  private readonly walls = new Map<number, number>();

  constructor(private readonly state: GameState) {
    state.seats.forEach((seat, s) => {
      for (const p of seat.pieces) {
        if (!isInPlay(p)) continue;
        const cell = cellOf(seat.colour, p);
        const seats = this.here.get(cell) ?? 0;
        if ((seats & (1 << s)) !== 0) this.walls.set(cell, (this.walls.get(cell) ?? 0) | (1 << s));
        this.here.set(cell, seats | (1 << s));
      }
    });
  }

  /** Whether somebody's wall on `cell` stops `seat` landing there. */
  private stops(seat: number, cell: number): boolean {
    return this.state.rules.stacking && ((this.walls.get(cell) ?? 0) & ~((1 << seat) | this.partner(seat))) !== 0;
  }

  /** The bit for `seat`'s partner, whose walls let it through. */
  private partner(seat: number): number {
    const p = partnerOf(this.state, seat);
    return p === null ? 0 : 1 << p;
  }

  /** Whether a wall on `cell`, its own included, stops `seat` going past. */
  private bars(seat: number, cell: number): boolean {
    const { stacking, wallsStopOwn } = this.state.rules;
    return stacking && (wallsStopOwn ? ((this.walls.get(cell) ?? 0) & ~this.partner(seat)) !== 0 : this.stops(seat, cell));
  }

  /** Opponent pieces that could kick `seat`'s piece at `progress` with one roll, or only those of the seat `from`. */
  threats(seat: number, progress: number, from?: number): number {
    if (!isInPlay(progress)) return 0;
    const rules = this.state.rules;
    const colour = this.state.seats[seat].colour;
    const cell = cellOf(colour, progress);
    const ring = ringIndex(colour, progress);
    if (ring === null) return rules.homeKicks ? this.inColumn(seat, progress, cell, from) : 0;
    if (rules.safeSquares && isSafeRing(ring)) return 0;

    // The cell a side kick comes from, unless something stands between.
    let opposite: number | null = null;
    if (rules.sideKicks) {
      const pair = across(cell);
      if (pair !== null && !this.here.has(pair[1])) opposite = RING.indexOf(pair[0]);
    }
    let count = 0;
    this.state.seats.forEach((enemy, e) => {
      if (sameSide(this.state, e, seat) || (from !== undefined && e !== from) || this.stops(e, cell)) return;
      const side = opposite !== null && slides(enemy.colour, opposite) ? opposite : null;
      for (const p of enemy.pieces) {
        if (this.reaches(e, enemy.colour, p, ring) || (side !== null && this.reaches(e, enemy.colour, p, side))) {
          count++;
        }
      }
    });
    return count;
  }

  /** Whether `seat`'s piece at `p` can land on `ring` with one roll. */
  private reaches(seat: number, colour: number, p: number, ring: number): boolean {
    if (p === Progress.base) return ring === startRing(colour) && !this.stops(seat, RING[ring]);
    const from = ringIndex(colour, p);
    if (from === null) return false;
    const clear = (steps: number, way: number): boolean => {
      for (let i = 1; i <= steps; i++) {
        const cell = RING[(from + i * way + RING_LENGTH) % RING_LENGTH];
        if (i < steps ? this.bars(seat, cell) : this.stops(seat, cell)) return false;
      }
      return true;
    };
    const ahead = (ring - from + RING_LENGTH) % RING_LENGTH;
    if (ahead >= 1 && ahead <= 6 && p + ahead <= Progress.lastRing && clear(ahead, 1)) return true;
    const behind = (from - ring + RING_LENGTH) % RING_LENGTH;
    return this.state.rules.backwardCaptures && behind >= 1 && behind <= 6 && clear(behind, -1);
  }

  /** Threats to a piece in a home column, its own or one it's raiding. */
  private inColumn(seat: number, progress: number, cell: number, from?: number): number {
    const colour = this.state.seats[seat].colour;
    const raiding = isRaid(progress);
    const lane = raiding ? raidLane(colour, progress) : colour;
    const depth = raiding ? raidDepth(progress) : progress - Progress.lastRing;
    let count = 0;
    this.state.seats.forEach((enemy, e) => {
      if (sameSide(this.state, e, seat) || (from !== undefined && e !== from) || this.stops(e, cell)) return;
      for (const p of enemy.pieces) {
        if (!isInPlay(p) || isRaid(p)) continue;
        let to: number;
        let steps: number;
        if (enemy.colour === lane) {
          to = Progress.lastRing + depth;
          steps = to - p;
        } else {
          if (!isOnRing(p)) continue;
          const entry = entryAhead(enemy.colour, lane, p);
          if (entry === null) continue;
          to = raid(entry, depth);
          steps = entry - p + depth;
        }
        if (steps < 1 || steps > 6) continue;
        const path = hops(enemy.colour, p, to);
        if (this.stops(e, path[path.length - 1]) || path.slice(0, -1).some((c) => this.bars(e, c))) continue;
        count++;
      }
    });
    return count;
  }
}

/** Whether a `colour` piece landing on `ring` may slide across from there. */
function slides(colour: number, ring: number): boolean {
  const at = (ring - startRing(colour) + RING_LENGTH) % RING_LENGTH;
  return slideAcross(colour, at > Progress.lastRing ? at - RING_LENGTH : at) !== null;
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
 * A plan is worth what each of its moves gains, plus how much better it leaves
 * the board ({@link shape}), less what opponents could do next. Between equal
 * plans it moves the piece furthest along. `rng` isn't used; it's there for the API.
 */
export function plan(
  state: GameState,
  rng: LudoRng,
  weights: AiWeights = DEFAULT_WEIGHTS,
  { personality, target, allow }: PlanOptions = {},
): LegalMove | null {
  void rng;
  const seat = movingSeat(state);
  const mood = personality ?? effectivePersonality(state.seats[actor(state)], state.rules);
  const aim = target === undefined || target === null ? leader(state) : target;
  const options = (s: GameState) =>
    filter(
      currentMoves(s).filter((m) => allow === undefined || allow(m)),
      mood,
    );
  const worth = (s: GameState) => shape(s, seat, weights) + standing(s, seat, weights);
  const before = worth(state);
  const play = (s: GameState, m: LegalMove) =>
    apply(s, { type: 'move', seat: actor(s), piece: m.piece, to: m.to, roll: m.roll }, noDice).state;

  let budget = PLAN_BUDGET;
  const line = (at: GameState, depth: number): [number, GameState] => {
    let s = at;
    // An extra roll is already in the score; plan on with the rolls kept.
    if (s.phase === 'roll' && s.turn === state.turn && s.bank !== undefined && s.bank.length > 0) {
      const kept = s.bank.slice(0, -1);
      s = { ...s, phase: 'move', die: s.bank[s.bank.length - 1] };
      if (kept.length > 0) s.bank = kept;
      else delete s.bank;
    }
    if (depth === 0 || s.phase !== 'move' || movingSeat(s) !== seat || s.turn !== state.turn) return [worth(s) - before, s];
    const moves = options(s);
    if (moves.length === 0 || budget <= 0) return [worth(s) - before, s];
    let best: [number, GameState] | null = null;
    for (const m of moves) {
      budget--;
      const [rest, end] = line(play(s, m), depth - 1);
      const v = gain(s, m, mood, aim, weights) + rest;
      if (best === null || v > best[0]) best = [v, end];
    }
    return best!;
  };

  const first = options(state);
  if (first.length === 0) return null;
  if (first.length === 1) return first[0];
  const scores = first.map((m) => {
    const [rest, end] = line(play(state, m), PLAN_DEPTH - 1);
    const loss = weights.foresight === 0 ? 0 : Math.trunc((expectedLoss(end, seat) * weights.foresight) / 60);
    return gain(state, m, mood, aim, weights) + rest - loss;
  });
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
    if (sameSide(state, s, seat)) return;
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

/** Where `seat`'s pieces stand: walled, safe or in danger. */
function standing(state: GameState, seat: number, w: AiWeights): number {
  const me = state.seats[seat];
  const field = new Field(state);
  let s = 0;
  const cells = new Set<number>();
  for (const p of me.pieces) {
    if (!isInPlay(p)) continue;
    const cell = cellOf(me.colour, p);
    const ring = ringIndex(me.colour, p);
    if (cells.has(cell) && ring !== null) s += w.wall;
    cells.add(cell);
    if (w.exposed !== 0) s -= w.exposed * field.threats(seat, p);
    if (state.rules.safeSquares && ring !== null && isSafeRing(ring)) s += w.safeSquare;
  }
  return s;
}

/** Steps `seat` stands to lose to each opponent's next roll at worst, summed over opponents and die values. */
function expectedLoss(state: GameState, seat: number): number {
  const me = state.seats[seat];
  const out = me.pieces.filter(isInPlay).length;
  const field = new Field(state);
  let total = 0;
  state.seats.forEach((other, o) => {
    if (sameSide(state, o, seat) || hasFinished(other) || state.labour?.[String(o)] !== undefined) return;
    // Most can't kick anything: no need to play their rolls out. Threats leave out raiders.
    if (!other.pieces.some(isRaid) && !me.pieces.some((p) => field.threats(seat, p, o) > 0)) return;
    const theirs = { ...state, turn: o };
    delete theirs.mover;
    for (let roll = 1; roll <= 6; roll++) {
      let worst = 0;
      for (const m of legalMoves(theirs, roll)) {
        let loss = 0;
        let lost = 0;
        for (const v of m.captures) {
          if (v.seat !== seat) continue;
          lost++;
          loss += effective(me.pieces[v.piece]) + 1;
        }
        if (state.rules.labourers && lost > 0 && lost === out) loss += 15;
        if (loss > worst) worst = loss;
      }
      total += worst;
    }
  });
  return total;
}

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

  // Working out threats is most of the cost, so only if they'd count.
  const guarded = w.risk !== 0 || (rules.labourers && out === 1 && w.lastPiece !== 0);
  const field = new Field(state);
  const walls = new Set<number>();
  for (const p of me.pieces) {
    const ring = ringIndex(me.colour, p);
    if (ring === null) {
      if (!guarded || !isInPlay(p)) continue;
      const threatened = field.threats(seat, p);
      s -= Math.trunc((threatened * 6 * (effective(p) + 1) * w.risk) / 60);
      if (rules.labourers && out === 1) s -= threatened * w.lastPiece;
      continue;
    }
    const walled = rules.stacking && (cells.get(cellOf(me.colour, p)) ?? 0) > 1;
    if (walled) {
      walls.add(ring);
      continue;
    }
    const far = rules.bankSixes ? farThreats(state, seat, p) : 0;
    s -= far * w.farDanger;
    if (!guarded) continue;
    const threatened = field.threats(seat, p);
    s -= Math.trunc(((threatened * 6 + far) * (effective(p) + 1) * w.risk) / 60);
    if (rules.labourers && out === 1) s -= threatened * w.lastPiece;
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
      if (sameSide(state, o, seat)) return;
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
