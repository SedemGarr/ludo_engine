// Port of lib/src/moves.dart: the one place move legality is decided.
import {
  COLOURS,
  Progress,
  RING,
  across,
  cellOf,
  entryAhead,
  hops,
  isInPlay,
  isOnRing,
  isRaid,
  isSafeRing,
  raid,
  raidDepth,
  raidEntry,
  resolveBackward,
  ringIndex,
  slideAcross,
} from './geometry.js';
import { type GameState, movingSeat, partnerOf, sameSide } from './state.js';

/** Out of base onto the start square, forward along the track, or backward to capture. */
export type MoveKind = 'leaveBase' | 'forward' | 'backward';

/** A piece of a given seat. */
export interface PieceRef {
  /** Index into {@link GameState.seats}. */
  seat: number;
  /** Which of the seat's pieces, 0 to 3. */
  piece: number;
}

/** A move the player to act may make. Put its `piece`, `to` and `roll` in a move action to play it. */
export interface LegalMove {
  /** The roll this move spends. */
  roll: number;
  /** Which of the player's pieces moves, 0 to 3. */
  piece: number;
  /** The piece's progress before the move. */
  from: number;
  /** Where the piece ends up: after a side kick, the kicked piece's cell across the arm from `landing`. */
  to: number;
  /** Where the roll lands the piece, before any side-kick slide. The same as `to` for every other move. */
  landing: number;
  kind: MoveKind;
  /** Opponents' pieces sent back to base. Empty for most moves. */
  captures: PieceRef[];
  /** Of `captures`, those kicked from across the arm. */
  sideKicks: PieceRef[];
}

/** Whether the move captures anything. */
export const isCapture = (m: LegalMove): boolean => m.captures.length > 0;
/** Whether the move brings the piece home. */
export const reachesHome = (m: LegalMove): boolean => m.to === Progress.home;
/** Whether the piece turns into another colour's home stretch to kick. */
export const isHomeKick = (m: LegalMove): boolean => isRaid(m.to) && !isRaid(m.from);

function occupants(state: GameState): Map<number, PieceRef[]> {
  const byCell = new Map<number, PieceRef[]>();
  state.seats.forEach((seat, s) => {
    seat.pieces.forEach((progress, p) => {
      if (!isInPlay(progress)) return;
      const cell = cellOf(seat.colour, progress);
      const list = byCell.get(cell) ?? [];
      list.push({ seat: s, piece: p });
      byCell.set(cell, list);
    });
  });
  return byCell;
}

/**
 * Cells with walls, two or more pieces of a player, with stacking: `theirs`, which `seatIndex` may not
 * land on or pass, and `own`, which its other pieces may land on but not pass, with wallsStopOwn.
 */
function wallCells(
  state: GameState,
  byCell: Map<number, PieceRef[]>,
  seatIndex: number,
): { theirs: Set<number>; own: Set<number> } {
  const theirs = new Set<number>();
  const own = new Set<number>();
  if (!state.rules.stacking) return { theirs, own };
  for (const [cell, refs] of byCell) {
    for (let s = 0; s < state.seats.length; s++) {
      if (s === seatIndex && !state.rules.wallsStopOwn) continue;
      if (s === partnerOf(state, seatIndex)) continue;
      if (refs.filter((r) => r.seat === s).length > 1) (s === seatIndex ? own : theirs).add(cell);
    }
  }
  return { theirs, own };
}

/** Every move the player to act may make with `roll`, with the pieces of `movingSeat`. For all the rolls in hand, see `currentMoves`. */
export function legalMoves(state: GameState, roll: number): LegalMove[] {
  const rules = state.rules;
  const seatIndex = movingSeat(state);
  const seat = state.seats[seatIndex];
  const colour = seat.colour;
  const byCell = occupants(state);
  const { theirs: walls, own: ownWalls } = wallCells(state, byCell, seatIndex);
  const moves: LegalMove[] = [];
  // Stopping where the roll lands instead of a side kick that slides back.
  const declined: LegalMove[] = [];

  const opponentsOn = (cell: number): PieceRef[] => (byCell.get(cell) ?? []).filter((r) => !sameSide(state, seatIndex, r.seat));

  const landing = (
    to: number,
    movingPiece: number,
  ): { all: PieceRef[]; side: PieceRef[]; to: number } | null => {
    if (to === Progress.home) return { all: [], side: [], to };
    const cell = cellOf(colour, to);
    const here = byCell.get(cell) ?? [];
    if (
      !rules.stacking &&
      here.some((r) => sameSide(state, seatIndex, r.seat) && !(r.seat === seatIndex && r.piece === movingPiece))
    ) {
      return null;
    }

    const ring = ringIndex(colour, to);
    if (ring === null) return { all: rules.homeKicks ? opponentsOn(cell) : [], side: [], to };
    const all: PieceRef[] = [];
    if (!(rules.safeSquares && isSafeRing(ring))) all.push(...opponentsOn(cell));

    const side: PieceRef[] = [];
    let end = to;
    if (rules.sideKicks) {
      const pair = across(cell);
      if (pair !== null) {
        const [other, between] = pair;
        const blocked = (byCell.get(between) ?? []).some((r) => !(r.seat === seatIndex && r.piece === movingPiece));
        const otherRing = RING.indexOf(other);
        const safe = rules.safeSquares && isSafeRing(otherRing);
        const victims = opponentsOn(other);
        // The kicker slides across onto the victim's cell, where the rules allow it.
        const slide = slideAcross(colour, to);
        if (!blocked && !safe && !walls.has(other) && victims.length > 0 && slide !== null) {
          side.push(...victims);
          end = slide;
        }
      }
    }
    return { all: [...all, ...side], side, to: end };
  };

  const add = (
    piece: number,
    from: number,
    to: number,
    kind: MoveKind,
    onlyToKick = false,
    walkedTo = to,
  ): void => {
    if (walls.size > 0 || ownWalls.size > 0) {
      const path = hops(colour, from, walkedTo, kind === 'backward');
      if (path.some((c) => walls.has(c)) || path.slice(0, -1).some((c) => ownWalls.has(c))) return;
    }
    const result = landing(to, piece);
    if (result === null || (onlyToKick && result.all.length === 0)) return;
    moves.push({
      roll,
      piece,
      from,
      to: result.to,
      landing: walkedTo,
      kind,
      captures: result.all,
      sideKicks: result.side,
    });
    // Sliding across the arm can lose ground, so then it's the player's choice.
    if (result.side.length === 0 || result.to >= to) return;
    const direct = result.all.filter((r) => !result.side.includes(r));
    if (onlyToKick && direct.length === 0) return;
    declined.push({ roll, piece, from, to, landing: walkedTo, kind, captures: direct, sideKicks: [] });
  };

  for (let p = 0; p < seat.pieces.length; p++) {
    const from = seat.pieces[p];

    if (from === Progress.base) {
      if (roll === 6) add(p, from, 0, 'leaveBase');
      continue;
    }
    if (from === Progress.home) continue;

    if (isRaid(from)) {
      const depth = raidDepth(from);
      const entry = raidEntry(from);
      add(p, from, roll < depth ? raid(entry, depth - roll) : entry + roll - depth, 'forward');
      continue;
    }

    let to = from + roll;
    if (to > Progress.home && !rules.exactRollHome) to = Progress.home;
    if (to <= Progress.home) add(p, from, to, 'forward');

    if (!isOnRing(from)) continue;

    // Backward only from the ring, never out of the home stretch.
    if (rules.backwardCaptures) {
      const back = from - roll;
      if (isOnRing(back)) add(p, from, resolveBackward(back), 'backward', true, back);
    }

    if (rules.homeKicks) {
      for (let lane = 0; lane < COLOURS; lane++) {
        const entry = entryAhead(colour, lane, from);
        if (entry === null) continue;
        const depth = roll - (entry - from);
        if (depth < 1 || depth > Progress.home - Progress.firstStretch) continue;
        add(p, from, raid(entry, depth), 'forward', true);
      }
    }
  }
  // A move is known by its piece, roll and `to`, so a real one that ends on
  // the same cell stands for both.
  return [...moves, ...declined.filter((d) => !moves.some((m) => m.piece === d.piece && m.to === d.to))];
}
