// Port of lib/src/engine.dart, actions.dart and events.dart. Same actions in,
// same events and state out.
import { COLOURS, Progress, cellOf, hops } from './geometry.js';
import { type LegalMove, isCapture, legalMoves, reachesHome } from './moves.js';
import type { LudoRng } from './rng.js';
import {
  BASELINE,
  DEFAULT_RULES,
  type GameState,
  type Personality,
  type RuleSet,
  type Seat,
  activeSeats,
  actor,
  clampReputation,
  dice,
  hasFinished,
  hasPiecesInPlay,
  movingSeat,
  partnerOf,
  totalProgress,
} from './state.js';

/** What a player asks to do. `seat` is checked against whose turn it is. */
export type GameAction =
  | { type: 'roll'; seat: number }
  | { type: 'move'; seat: number; piece: number; to: number; roll?: number }
  | { type: 'pass'; seat: number };

/** What happened. Play these back in order to animate a turn. */
export type GameEvent =
  | { type: 'rolled'; seat: number; value: number; assisted: boolean }
  | { type: 'rollAgain'; seat: number }
  | { type: 'noMoves'; seat: number }
  | { type: 'forfeited'; seat: number }
  | { type: 'moved'; seat: number; piece: number; from: number; to: number; hops: number[]; backward: boolean; roll?: number }
  | { type: 'captured'; by: number; seat: number; piece: number; from: number; side: boolean }
  | { type: 'labourStarted'; labourer: number; boss: number }
  | { type: 'labourRoll'; labourer: number; boss: number; value: number }
  | { type: 'labourEnded'; labourer: number; boss: number }
  | { type: 'reachedHome'; seat: number; piece: number }
  | { type: 'playerFinished'; seat: number; place: number }
  | { type: 'passed'; seat: number }
  | { type: 'turnChanged'; seat: number; extraTurn: boolean }
  | { type: 'gameEnded'; finishOrder: number[] };

/** Thrown by {@link apply} for an action out of turn, out of phase or against the rules. */
export class IllegalActionError extends Error {
  override name = 'IllegalActionError';
}

/** The next state, and what led to it. */
export interface StepResult {
  state: GameState;
  events: GameEvent[];
}

const clone = <T>(value: T): T => structuredClone(value);

/** What a game starts with. */
export interface GameOptions {
  /** 2 to 4 players, in any order. */
  seats: readonly Seat[];
  /** House rules. Any left out are as in {@link DEFAULT_RULES}. */
  rules?: Partial<RuleSet>;
  /** Which player goes first, counting in colour order. */
  firstTurn?: number;
}

/** A fresh game. Seats are put in turn order (by colour). */
export function newGame({ seats, rules = {}, firstTurn = 0 }: GameOptions): GameState {
  if (seats.length < 2 || seats.length > COLOURS) throw new RangeError('A game needs 2 to 4 players');
  const colours = new Set(seats.map((s) => s.colour));
  if (colours.size !== seats.length || [...colours].some((c) => !Number.isInteger(c) || c < 0 || c >= COLOURS)) {
    throw new RangeError('Colours must be different, from 0 to 3');
  }
  if (rules.teams && seats.length !== 4) throw new RangeError('Two against two needs 4 players');
  const ordered = clone([...seats]).sort((a, b) => a.colour - b.colour);
  return {
    v: 1,
    rules: { ...DEFAULT_RULES, ...rules },
    seats: ordered,
    turn: ((firstTurn % ordered.length) + ordered.length) % ordered.length,
    phase: 'roll',
    die: null,
    consecutiveSixes: 0,
    finishOrder: [],
    seq: 0,
  };
}

/** Hands a seat whose player left to the computer. */
export function aiTakeover(state: GameState, seat: number, personality: Personality = 'averageJoe'): GameState {
  const next = clone(state);
  next.seats[seat].isAi = true;
  next.seats[seat].personality = personality;
  next.seats[seat].reputation = BASELINE[personality];
  return next;
}

/** The moves the player to act can make with any of the rolls in hand. */
export const currentMoves = (state: GameState): LegalMove[] =>
  state.phase === 'move' ? movesWith(state, dice(state)) : [];

/** The moves with any of `rolls`, leaving out a benched piece's with a roll it held when it kicked. */
const movesWith = (state: GameState, rolls: number[]): LegalMove[] =>
  [...new Set(rolls)].flatMap((roll) => legalMoves(state, roll)).filter((m) => free(state, rolls, m));

function free(state: GameState, rolls: number[], m: LegalMove): boolean {
  if (state.mover !== undefined) return true;
  const held = state.benched?.[String(m.piece)];
  if (held === undefined) return true;
  const count = (list: number[]) => list.filter((r) => r === m.roll).length;
  return count(rolls) > count(held);
}

/** `benched` after `piece` spends `roll`: a roll a benched piece held is gone. */
function spendRoll(benched: Record<string, number[]>, piece: number, roll: number): Record<string, number[]> {
  const out: Record<string, number[]> = {};
  for (const [key, held] of Object.entries(benched)) {
    const rolls = [...held];
    if (Number(key) !== piece) {
      const i = rolls.indexOf(roll);
      if (i >= 0) rolls.splice(i, 1);
    }
    if (rolls.length > 0) out[key] = rolls;
  }
  return out;
}

/**
 * Plays `action` on `state`, and returns the next state with the events that
 * describe it. `state` isn't changed. `rng` supplies the die for a roll.
 *
 * Throws {@link IllegalActionError} if the game is over, the action is out of
 * turn or phase, or the move isn't legal.
 */
export function apply(state: GameState, action: GameAction, rng: LudoRng): StepResult {
  if (state.phase === 'ended') throw new IllegalActionError('The game is over');
  // Rolls come from the turn's seat; moves from whoever uses the die.
  if (action.seat !== actor(state)) {
    throw new IllegalActionError(`Seat ${action.seat} acted when seat ${actor(state)} should`);
  }
  const events: GameEvent[] = [];
  const next = clone(state);
  switch (action.type) {
    case 'roll':
      roll(next, rng, events);
      break;
    case 'move':
      move(next, action, events);
      break;
    case 'pass':
      pass(next, events);
      break;
    default:
      throw new IllegalActionError(`Unknown action type: ${(action as { type?: unknown }).type}`);
  }
  next.seq = state.seq + 1;
  return { state: next, events };
}

// The helpers below mutate `s`, a private copy made in apply().

function roll(s: GameState, rng: LudoRng, events: GameEvent[]): void {
  if (s.phase !== 'roll') throw new IllegalActionError('Move or pass before rolling again');
  const seat = s.seats[s.turn];
  const boss = s.rules.labourers ? s.labour?.[s.turn] : undefined;
  const moving = s.seats[movingSeat(s)];
  // No catch-up help for a player whose start is blocked: a six they can't
  // use would earn another, for ever.
  const assisted =
    (s.rules.startAssist && seat.stats.rolls === 0) ||
    (s.rules.catchUpAssist &&
      boss === undefined &&
      !s.bank &&
      !hasPiecesInPlay(moving) &&
      moving.pieces.includes(Progress.base) &&
      legalMoves(s, 6).length > 0);
  const value = assisted ? 6 : rng.nextInt(6) + 1;
  const sixes = value === 6 ? s.consecutiveSixes + 1 : 0;

  seat.stats.rolls += 1;
  if (value === 6) seat.stats.sixes += 1;
  s.consecutiveSixes = sixes;
  events.push({ type: 'rolled', seat: s.turn, value, assisted });

  if (s.rules.threeSixesForfeit && sixes >= 3) {
    events.push({ type: 'forfeited', seat: s.turn });
    endTurn(s, events, false);
    return;
  }
  if (boss !== undefined) {
    if (value === 6) {
      removeLabour(s, s.turn);
      events.push({ type: 'labourEnded', labourer: s.turn, boss });
    } else {
      events.push({ type: 'labourRoll', labourer: s.turn, boss, value });
      s.mover = boss;
      if (legalMoves(s, value).length === 0) {
        delete s.mover;
        events.push({ type: 'noMoves', seat: boss });
        endTurn(s, events, false);
        return;
      }
      s.phase = 'move';
      s.die = value;
      return;
    }
  }
  if (s.rules.bankSixes && value === 6) {
    events.push({ type: 'rollAgain', seat: s.turn });
    s.bank = [...(s.bank ?? []), value];
    return;
  }
  if (movesWith(s, [...(s.bank ?? []), value]).length === 0) {
    events.push({ type: 'noMoves', seat: s.turn });
    endTurn(s, events, value === 6);
    return;
  }
  s.phase = 'move';
  s.die = value;
}

function move(
  s: GameState,
  action: { piece: number; to: number; roll?: number },
  events: GameEvent[],
): void {
  if (s.phase !== 'move') throw new IllegalActionError('Roll before moving');
  const { piece, to, roll: spend } = action;
  const options = currentMoves(s);
  const chosen = options.find((m) => m.piece === piece && m.to === to && (spend === undefined || m.roll === spend));
  if (!chosen) throw new IllegalActionError(`Piece ${piece} cannot move to ${to} with ${spend ?? dice(s)}`);

  const player = actor(s);
  // Whose piece moves: a partner's, once the player's own are home.
  const seatIndex = movingSeat(s);
  const seat = s.seats[seatIndex];
  const kicker = s.seats[player];
  const labouring = s.mover !== undefined;
  const kicks = chosen.captures.length;
  const home = reachesHome(chosen);

  seat.pieces[chosen.piece] = chosen.to;
  kicker.reputation = clampReputation(kicker.reputation - kicks);
  kicker.stats.kicks += kicks;
  if (home) seat.stats.piecesHome += 1;

  const left = dice(s);
  left.splice(left.indexOf(chosen.roll), 1);
  if (!labouring) {
    const benched = spendRoll(s.benched ?? {}, chosen.piece, chosen.roll);
    // The kicker sits out the rest of the rolls in hand, even one that
    // kicked on its way out of base.
    if (isCapture(chosen) && left.length > 0) {
      benched[String(chosen.piece)] = [...left];
    }
    // When the last piece got home, the rest of the hand is for the partner's.
    if (Object.keys(benched).length > 0 && movingSeat(s) === seatIndex) s.benched = benched;
    else delete s.benched;
  }
  // Passed up for good, rather than left for a roll still in hand.
  if (!isCapture(chosen) && options.some(isCapture) && !movesWith(s, left).some(isCapture)) missKick(kicker);
  events.push({
    type: 'moved',
    seat: seatIndex,
    piece: chosen.piece,
    from: chosen.from,
    to: chosen.to,
    hops: [
      ...hops(seat.colour, chosen.from, chosen.landing, chosen.kind === 'backward'),
      // A side kick slides across the arm onto the kicked piece's cell.
      ...(chosen.sideKicks.length > 0 ? [cellOf(seat.colour, chosen.to)] : []),
    ],
    backward: chosen.kind === 'backward',
    ...(s.rules.bankSixes ? { roll: chosen.roll } : {}),
  });

  for (const victim of chosen.captures) {
    const victimSeat = s.seats[victim.seat];
    const from = victimSeat.pieces[victim.piece];
    victimSeat.pieces[victim.piece] = Progress.base;
    if (s.rules.adaptiveAi && victimSeat.isAi) {
      victimSeat.reputation = clampReputation(victimSeat.reputation - 1);
    }
    victimSeat.stats.kicked += 1;
    const side = chosen.sideKicks.some((r) => r.seat === victim.seat && r.piece === victim.piece);
    events.push({ type: 'captured', by: seatIndex, seat: victim.seat, piece: victim.piece, from, side });
  }

  // Kicked out of play entirely: they work for the kicker now.
  if (s.rules.labourers && isCapture(chosen)) {
    for (const victimSeat of new Set(chosen.captures.map((v) => v.seat))) {
      const victim = s.seats[victimSeat];
      if (hasPiecesInPlay(victim) || hasFinished(victim) || s.labour?.[victimSeat] !== undefined) continue;
      s.labour = { ...(s.labour ?? {}), [victimSeat]: player };
      events.push({ type: 'labourStarted', labourer: victimSeat, boss: player });
    }
  }

  if (home) events.push({ type: 'reachedHome', seat: seatIndex, piece: chosen.piece });
  if (s.rules.teams && hasFinished(seat)) {
    events.push({ type: 'playerFinished', seat: seatIndex, place: s.seats.filter(hasFinished).length });
  } else if (hasFinished(seat) && !s.finishOrder.includes(seatIndex)) {
    s.finishOrder.push(seatIndex);
    events.push({ type: 'playerFinished', seat: seatIndex, place: s.finishOrder.length });
  }

  if (endIfOver(s, events)) return;

  // A labourer's roll never earns their boss another go.
  const extra =
    !labouring &&
    ((chosen.roll === 6 && !s.rules.bankSixes) ||
      (s.rules.extraTurnOnCapture && isCapture(chosen)) || (s.rules.extraTurnOnHome && home));

  if (left.length === 0 || s.finishOrder.includes(player)) {
    endTurn(s, events, extra);
    return;
  }
  if (extra) {
    events.push({ type: 'rollAgain', seat: s.turn });
    s.phase = 'roll';
    s.die = null;
    s.bank = left;
    return;
  }
  s.die = left.pop()!;
  if (left.length > 0) s.bank = left;
  else delete s.bank;
  if (currentMoves(s).length === 0) {
    events.push({ type: 'noMoves', seat: player });
    endTurn(s, events, false);
  }
}

function missKick(seat: Seat): void {
  seat.reputation = clampReputation(seat.reputation + 1);
  seat.stats.missedKicks += 1;
}

function pass(s: GameState, events: GameEvent[]): void {
  if (s.phase !== 'move') throw new IllegalActionError('Nothing to pass: roll first');
  const extra = !s.rules.bankSixes && s.die === 6 && s.mover === undefined;
  if (currentMoves(s).some(isCapture)) missKick(s.seats[actor(s)]);
  events.push({ type: 'passed', seat: actor(s) });
  endTurn(s, events, extra);
}

function removeLabour(s: GameState, labourer: number): void {
  if (!s.labour) return;
  delete s.labour[labourer];
  if (Object.keys(s.labour).length === 0) delete s.labour;
}

function endTurn(s: GameState, events: GameEvent[], extra: boolean): void {
  s.phase = 'roll';
  s.die = null;
  delete s.bank;
  delete s.mover;
  delete s.benched;
  // Nobody works for someone who's finished, and the finished don't work.
  for (const [key, boss] of Object.entries(s.labour ?? {})) {
    const labourer = Number(key);
    if (s.finishOrder.includes(boss) || s.finishOrder.includes(labourer)) {
      removeLabour(s, labourer);
      events.push({ type: 'labourEnded', labourer, boss });
    }
  }
  if (extra && !s.finishOrder.includes(s.turn)) {
    events.push({ type: 'turnChanged', seat: s.turn, extraTurn: true });
    return;
  }
  const count = s.seats.length;
  let next = s.turn;
  for (let i = 1; i <= count; i++) {
    const candidate = (s.turn + i) % count;
    if (!s.finishOrder.includes(candidate)) {
      next = candidate;
      break;
    }
  }
  events.push({ type: 'turnChanged', seat: next, extraTurn: false });
  s.turn = next;
  s.consecutiveSixes = 0;
}

function endIfOver(s: GameState, events: GameEvent[]): boolean {
  const active = activeSeats(s);
  const won = (i: number) => hasFinished(s.seats[i]) && hasFinished(s.seats[partnerOf(s, i)!]);
  if (s.rules.teams) {
    if (!active.some(won)) return false;
  } else {
    const hadHumans = s.seats.some((seat) => !seat.isAi);
    const humansLeft = active.some((i) => !s.seats[i].isAi);
    const over = active.length <= 1 || (s.rules.endWhenHumansDone && hadHumans && !humansLeft);
    if (!over) return false;
  }

  const remaining = [...active].sort((a, b) => {
    if (s.rules.teams && won(a) !== won(b)) return won(a) ? -1 : 1;
    const byProgress = totalProgress(s.seats[b]) - totalProgress(s.seats[a]);
    return byProgress !== 0 ? byProgress : a - b;
  });
  s.finishOrder = [...s.finishOrder, ...remaining];
  events.push({ type: 'gameEnded', finishOrder: [...s.finishOrder] });
  s.phase = 'ended';
  s.die = null;
  delete s.bank;
  delete s.benched;
  return true;
}
