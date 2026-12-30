// Port of lib/src/rules.dart and lib/src/state.dart. Everything here is plain
// JSON, in the shapes the Dart engine's toJson writes and fromJson reads.
import { Progress, effective, isInPlay } from './geometry.js';

/** House rules, chosen by the host when the game is set up. */
export interface RuleSet {
  /** Start cells and the cell 8 steps after each are safe from capture. */
  safeSquares: boolean;
  /** A third six in a row ends the turn without a move. */
  threeSixesForfeit: boolean;
  /** Your own pieces may share a cell. Two or more are a wall nobody else can land on, pass or kick. */
  stacking: boolean;
  /** Reaching home needs the exact number. When off, overshooting lands home. */
  exactRollHome: boolean;
  /** With stacking, a wall stops its own player's other pieces too: they may join it, but not pass it. */
  wallsStopOwn: boolean;
  /** A piece may move backwards, but only to capture. */
  backwardCaptures: boolean;
  /** Each player's first roll is a six. */
  startAssist: boolean;
  /** With no pieces in play, the next roll is a six. */
  catchUpAssist: boolean;
  /** Capturing a piece earns another roll. */
  extraTurnOnCapture: boolean;
  /** Bringing a piece home earns another roll. */
  extraTurnOnHome: boolean;
  /** Computer players' personalities shift with how the game treats them. */
  adaptiveAi: boolean;
  /** Computer players always take their best move instead of a weighted pick. */
  hardcoreAi: boolean;
  /** End the game once every human has finished. */
  endWhenHumansDone: boolean;
  /** Landing on a cell also kicks an opponent straight across the arm. */
  sideKicks: boolean;
  /** Pieces can be kicked in their home stretch. */
  homeKicks: boolean;
  /** Kick a player's last piece in play and their rolls are yours until they throw a six. */
  labourers: boolean;
  /** A six is kept and the die rolled again before anything moves. */
  bankSixes: boolean;
  /**
   * Two against two, for four players. Partners sit opposite each other, can't kick each other and go
   * through each other's walls. Someone with every piece home moves their partner's with their rolls,
   * and the first pair to bring all eight home wins. `endWhenHumansDone` does nothing then.
   */
  teams: boolean;
}

/** The commonest way to play. */
export const DEFAULT_RULES: RuleSet = {
  safeSquares: false,
  threeSixesForfeit: false,
  stacking: true,
  wallsStopOwn: true,
  exactRollHome: true,
  backwardCaptures: true,
  startAssist: true,
  catchUpAssist: false,
  extraTurnOnCapture: false,
  extraTurnOnHome: false,
  adaptiveAi: true,
  hardcoreAi: false,
  endWhenHumansDone: true,
  sideKicks: false,
  homeKicks: false,
  labourers: false,
  bankSixes: true,
  teams: false,
};

/** How a computer player treats other players' pieces. */
export type Personality = 'pacifist' | 'averageJoe' | 'vicious';

/** The reputation each personality starts with. */
export const BASELINE: Record<Personality, number> = { pacifist: 4, averageJoe: 0, vicious: -4 };
/** Reputation at or beyond which a player turns pacifist (positive) or vicious (negative). */
export const PERSONALITY_THRESHOLD = 3;
/** Reputation never goes beyond this, either way. */
export const PERSONALITY_LIMIT = 6;

/** Capturing lowers reputation, passing up a capture raises it. */
export function personalityFromReputation(reputation: number): Personality {
  if (reputation <= -PERSONALITY_THRESHOLD) return 'vicious';
  if (reputation >= PERSONALITY_THRESHOLD) return 'pacifist';
  return 'averageJoe';
}

/** Whether the player to act rolls next or moves, or the game is over. */
export type Phase = 'roll' | 'move' | 'ended';

/** What a player has done so far this game. */
export interface SeatStats {
  rolls: number;
  sixes: number;
  /** Opponents' pieces they captured. */
  kicks: number;
  /** Of their pieces captured by others. */
  kicked: number;
  /** Captures they could have made and didn't. */
  missedKicks: number;
  piecesHome: number;
}

/** One player. The rules never look at `id`, `name`, `avatar` or `look`. Make one with {@link newSeat} or {@link aiSeat}. */
export interface Seat {
  /** Who this is to your app, e.g. a user id. Unique in the game. */
  id: string;
  name: string;
  /** An avatar code for your UI. */
  avatar: number;
  /** An avatar code as text. Absent when there isn't one. */
  look?: string;
  /** 0 to 3. Sets where the pieces start and the turn order. */
  colour: number;
  /** Played by the computer. */
  isAi: boolean;
  /** The computer's personality, when `adaptiveAi` is off. */
  personality: Personality;
  /** Decides the personality when `adaptiveAi` is on. */
  reputation: number;
  /** The progress of each of the four pieces (see {@link Progress}). */
  pieces: number[];
  stats: SeatStats;
}

/** Everything the rules need to know about a game. Plain JSON: save it or send it as it is. */
export interface GameState {
  /** The format's version. */
  v: number;
  rules: RuleSet;
  /** In turn order (by colour). */
  seats: Seat[];
  /** Index into `seats` of the player whose turn it is. See also {@link actor}. */
  turn: number;
  phase: Phase;
  /** The latest roll waiting to be used, while moving. */
  die: number | null;
  /** Sixes the current player has rolled in a row this turn. */
  consecutiveSixes: number;
  /**
   * Seat indices in the order they finished. Complete once the game has ended.
   * With teams, empty until then: the winning pair, then the other.
   */
  finishOrder: number[];
  /** Goes up with every action, so a server can reject stale ones. */
  seq: number;
  /** Labourer seat (as a string key) to the seat they work for. Absent when empty. */
  labour?: Record<string, number>;
  /** During a move, the seat using a labourer's roll. Absent otherwise. */
  mover?: number;
  /** Rolls made before `die` and not yet spent, with bankSixes. Absent when empty. */
  bank?: number[];
  /**
   * Pieces of the turn's seat that kicked this turn (as string keys), each
   * mapped to the rolls still in hand when it did: it can't spend those on
   * itself. Absent when empty.
   */
  benched?: Record<string, number[]>;
}

/** Every roll in hand, oldest first. */
export const dice = (state: GameState): number[] => [
  ...(state.bank ?? []),
  ...(state.die === null ? [] : [state.die]),
];

/** The seat to act now: the turn's, unless it moves with a labourer's roll. */
export const actor = (state: GameState): number => state.mover ?? state.turn;

/** The seat opposite `seat`, who plays with them, with teams. Otherwise null. */
export const partnerOf = (state: GameState, seat: number): number | null =>
  state.rules.teams && state.seats.length === 4 ? (seat + 2) % 4 : null;

/** Whether `a` and `b` are the same player or partners. */
export const sameSide = (state: GameState, a: number, b: number): boolean => a === b || partnerOf(state, a) === b;

/** The seat whose pieces the next move moves: the actor's own, or with teams and all of those home, their partner's. */
export function movingSeat(state: GameState): number {
  const player = actor(state);
  const partner = partnerOf(state, player);
  return partner !== null && hasFinished(state.seats[player]) ? partner : player;
}

/** The seats that won, once the game is over: one, or two partners. */
export const winners = (state: GameState): number[] =>
  state.phase === 'ended' ? state.finishOrder.slice(0, state.rules.teams ? 2 : 1) : [];

/** Where `seat` came, 1 for first, or null before then. Partners share a place, so it's 1 or 2 with teams. */
export function placeOf(state: GameState, seat: number): number | null {
  const i = state.finishOrder.indexOf(seat);
  if (i < 0) return null;
  return state.rules.teams ? Math.floor(i / 2) + 1 : i + 1;
}

/** Stats at the start of a game. */
export const emptyStats = (): SeatStats => ({
  rolls: 0,
  sixes: 0,
  kicks: 0,
  kicked: 0,
  missedKicks: 0,
  piecesHome: 0,
});

/** Keeps a reputation within ±{@link PERSONALITY_LIMIT}. */
export const clampReputation = (r: number): number =>
  Math.max(-PERSONALITY_LIMIT, Math.min(PERSONALITY_LIMIT, r));

/** What a new player can be given. The rest starts at the beginning of a game. */
export interface SeatOptions {
  id: string;
  name: string;
  /** 0 to 3, different for each player. */
  colour: number;
  avatar?: number;
  look?: string;
}

/** A person, with every piece in base. */
export const newSeat = ({ id, name, colour, avatar = 0, look }: SeatOptions): Seat => ({
  id,
  name,
  avatar,
  ...(look ? { look } : {}),
  colour,
  isAi: false,
  personality: 'averageJoe',
  reputation: 0,
  pieces: [Progress.base, Progress.base, Progress.base, Progress.base],
  stats: emptyStats(),
});

/** A computer player, starting with its personality's reputation. */
export const aiSeat = ({ personality = 'averageJoe', ...options }: SeatOptions & { personality?: Personality }): Seat => ({
  ...newSeat(options),
  isAi: true,
  personality,
  reputation: BASELINE[personality],
});

/** Whether every piece is home. */
export const hasFinished = (seat: Seat): boolean => seat.pieces.every((p) => p === Progress.home);

/** Whether any piece is out of base and not yet home. */
export const hasPiecesInPlay = (seat: Seat): boolean => seat.pieces.some(isInPlay);

/** Total steps travelled: 0 at the start, 4 x 57 when finished. */
export const totalProgress = (seat: Seat): number =>
  seat.pieces.reduce((sum, p) => {
    const e = effective(p);
    return sum + (e < 0 ? 0 : e + 1);
  }, 0);

/** The personality a seat plays with under `rules`. */
export const effectivePersonality = (seat: Seat, rules: RuleSet): Personality =>
  rules.adaptiveAi ? personalityFromReputation(seat.reputation) : seat.personality;

/** Indices of the seats still playing. */
export function activeSeats(state: GameState): number[] {
  const out: number[] = [];
  for (let i = 0; i < state.seats.length; i++) if (!state.finishOrder.includes(i)) out.push(i);
  return out;
}

/**
 * Reads a saved state. Fills in what some databases drop (empty arrays, nulls)
 * and anything added since it was saved, so it reads back as it was written.
 */
export function normalizeState(raw: unknown): GameState {
  const json = (raw ?? {}) as Partial<GameState> & { seats?: Partial<Seat>[] };
  const seats = (json.seats ?? []).map((s) => ({
    id: s.id ?? '',
    name: s.name ?? '',
    avatar: s.avatar ?? 0,
    ...(s.look ? { look: s.look } : {}),
    colour: s.colour ?? 0,
    isAi: s.isAi ?? false,
    personality: s.personality ?? 'averageJoe',
    reputation: s.reputation ?? 0,
    pieces: [...(s.pieces ?? [])],
    stats: { ...emptyStats(), ...(s.stats ?? {}) },
  }));
  const state: GameState = {
    v: json.v ?? 1,
    // A game stored before one of these rules carries on without it.
    rules: { ...DEFAULT_RULES, bankSixes: false, wallsStopOwn: false, ...(json.rules ?? {}) },
    seats,
    turn: json.turn ?? 0,
    phase: json.phase ?? 'roll',
    die: json.die ?? null,
    consecutiveSixes: json.consecutiveSixes ?? 0,
    finishOrder: [...(json.finishOrder ?? [])],
    seq: json.seq ?? 0,
  };
  if (json.labour && Object.keys(json.labour).length > 0) state.labour = { ...json.labour };
  if (json.mover !== undefined && json.mover !== null) state.mover = json.mover;
  if (json.bank && json.bank.length > 0) state.bank = [...json.bank];
  if (json.benched && Object.keys(json.benched).length > 0) {
    state.benched = Object.fromEntries(Object.entries(json.benched).map(([k, v]) => [k, [...v]]));
  }
  return state;
}
