// Port of lib/src/geometry.dart: where everything sits on the 15x15 board.
//
// Cells are grid indices (`row * 15 + col`). Colours are numbered in the order
// pieces travel round the ring: 0 top-left, 1 bottom-left, 2 bottom-right,
// 3 top-right.

/** Landmarks along a piece's path. A piece's position is its progress from its own start. */
export const Progress = {
  /** Waiting in base, until a six brings it out. */
  base: -100,
  /** The ring cell just behind the start, reachable only backwards. */
  behindStart: -1,
  /** One cell short of a whole lap behind the start: only in games saved by old versions. */
  furthestBehind: -51,
  /** The last ring cell before the home stretch. */
  lastRing: 50,
  /** The first cell of the home stretch. */
  firstStretch: 51,
  /** Finished. */
  home: 56,
} as const;

const RAID_BASE = 1000;

/** In another colour's home stretch after a home kick: `depth` cells in, turned in from `entry`. */
export const raid = (entry: number, depth: number): number => RAID_BASE + (entry - Progress.furthestBehind) * 10 + depth;
/** Whether progress `p` is in another colour's home stretch. */
export const isRaid = (p: number): boolean => p >= RAID_BASE;
/** For a raid: the ring progress it turned in from. */
export const raidEntry = (p: number): number => Math.trunc((p - RAID_BASE) / 10) + Progress.furthestBehind;
/** For a raid: how many cells into the stretch it is. */
export const raidDepth = (p: number): number => (p - RAID_BASE) % 10;
/** How far along its path a piece effectively is: a raider counts as its entrance less the walk out. */
export const effective = (p: number): number => (isRaid(p) ? raidEntry(p) - raidDepth(p) : p);

/** Whether progress `p` is on the shared ring, where pieces can meet. */
export const isOnRing = (p: number): boolean => p >= Progress.furthestBehind && p <= Progress.lastRing;
/** Whether `p` is a progress a piece can have. */
export const isValidProgress = (p: number): boolean =>
  Number.isInteger(p) &&
  (p === Progress.base ||
    (p >= Progress.furthestBehind && p <= Progress.home) ||
    (isRaid(p) && isOnRing(raidEntry(p)) && raidDepth(p) >= 1 && raidDepth(p) <= 5));
/** Whether progress `p` is out of base and not yet home. */
export const isInPlay = (p: number): boolean =>
  isRaid(p) || (p >= Progress.furthestBehind && p < Progress.home);

/** Cells in the shared ring. */
export const RING_LENGTH = 52;
/** Cells along each side of the board. */
export const GRID_SIZE = 15;
/** Colours, and so the most players in a game. */
export const COLOURS = 4;
/** Ring cells between one colour's start and the next. */
export const RING_OFFSET_PER_COLOUR = 13;

/** The shared ring, starting at colour 0's start cell, in travel order. */
export const RING: readonly number[] = [
  21, 36, 51, 66, 81, 95, 94, 93, 92, 91, 90, 105, 120,
  121, 122, 123, 124, 125, 141, 156, 171, 186, 201, 216, 217, 218,
  203, 188, 173, 158, 143, 129, 130, 131, 132, 133, 134, 119, 104,
  103, 102, 101, 100, 99, 83, 68, 53, 38, 23, 8, 7, 6,
];

/** Each colour's home stretch, five cells from the ring towards the centre. */
export const STRETCHES: readonly (readonly number[])[] = [
  [22, 37, 52, 67, 82],
  [106, 107, 108, 109, 110],
  [202, 187, 172, 157, 142],
  [118, 117, 116, 115, 114],
];

/** The cell where each colour's finished pieces are drawn. */
export const HOMES: readonly number[] = [97, 111, 127, 113];

/** Where each colour's four pieces wait in base. */
export const BASE_SLOTS: readonly (readonly number[])[] = [
  [16, 19, 61, 64],
  [151, 154, 196, 199],
  [160, 163, 205, 208],
  [25, 28, 70, 73],
];

/** The ring index of `colour`'s start cell. */
export const startRing = (colour: number): number => colour * RING_OFFSET_PER_COLOUR;

/** The ring index for a progress value, or null when the piece is off the ring. */
export function ringIndex(colour: number, progress: number): number | null {
  if (!isOnRing(progress)) return null;
  return (startRing(colour) + progress + RING_LENGTH) % RING_LENGTH;
}

/**
 * The progress a backward move lands on, given `from - steps`. Two or more cells behind the start is the
 * end of the lap, with the home stretch just ahead; one behind is past the turn, so it stays there.
 */
export const resolveBackward = (virtual: number): number =>
  virtual < Progress.behindStart ? virtual + RING_LENGTH : virtual;

/** The ring index where `colour`'s home stretch turns off the ring. */
export const stretchEntry = (colour: number): number => (startRing(colour) + Progress.lastRing) % RING_LENGTH;

/** The progress on `colour`'s path where `lane`'s stretch turns off, at or after `from`. */
export function entryAhead(colour: number, lane: number, from: number): number | null {
  if (lane === colour) return null;
  const ahead = (stretchEntry(lane) - startRing(colour) + RING_LENGTH) % RING_LENGTH;
  for (const entry of [ahead - RING_LENGTH, ahead]) {
    if (entry >= from && entry <= Progress.lastRing) return entry;
  }
  return null;
}

/** Whose home stretch a `colour` piece at raid progress `p` is in. */
export function raidLane(colour: number, p: number): number {
  const ring = ringIndex(colour, raidEntry(p))!;
  return Math.trunc(((ring - Progress.lastRing + RING_LENGTH) % RING_LENGTH) / RING_OFFSET_PER_COLOUR);
}

/** For side kicks: the cell straight across the arm, and the cell between, or null. */
export function across(cell: number): [number, number] | null {
  const row = Math.trunc(cell / GRID_SIZE);
  const col = cell % GRID_SIZE;
  const inArmRows = row <= 5 || row >= 9;
  const inArmCols = col <= 5 || col >= 9;
  if ((col === 6 || col === 8) && inArmRows) return [row * GRID_SIZE + 14 - col, row * GRID_SIZE + 7];
  if ((row === 6 || row === 8) && inArmCols) return [(14 - row) * GRID_SIZE + col, 7 * GRID_SIZE + col];
  return null;
}

/**
 * For side kicks: the progress a `colour` piece at ring progress `progress` slides to after kicking
 * straight across the arm, or null when it can't side-kick from there. In other colours' arms it
 * slides straight across, keeping its lap. In its own arm, from its start lane over to the end of
 * its lap is a shortcut home; from the end of its lap over to its start lane isn't allowed.
 */
export function slideAcross(colour: number, progress: number): number | null {
  const at = ringIndex(colour, progress);
  if (at === null) return null;
  const pair = across(RING[at]);
  if (pair === null) return null;
  const fromStart = (ring: number): number => (ring - startRing(colour) + RING_LENGTH) % RING_LENGTH;
  const here = fromStart(at);
  const there = fromStart(RING.indexOf(pair[0]));
  // Its own arm: the start lane runs from the cell behind its start (51) through 4, the end of its lap from 44 to 49.
  if (here >= 44 && here <= 49) return null;
  if (here === RING_LENGTH - 1 || here <= 4) return there;
  return progress + there - here;
}

/** The grid cell a piece stands on. Base pieces use their own base slot. */
export function cellOf(colour: number, progress: number, piece = 0): number {
  if (progress === Progress.base) return BASE_SLOTS[colour][piece];
  if (progress === Progress.home) return HOMES[colour];
  if (isRaid(progress)) return STRETCHES[raidLane(colour, progress)][raidDepth(progress) - 1];
  if (progress >= Progress.firstStretch) return STRETCHES[colour][progress - Progress.firstStretch];
  return RING[ringIndex(colour, progress)!];
}

/** Safe squares, when that rule is on: every start cell and the cell eight steps after it. */
export function isSafeRing(ring: number): boolean {
  const offset = ring % RING_OFFSET_PER_COLOUR;
  return offset === 0 || offset === 8;
}

/** The grid cells visited step by step from `from` to `to`, excluding `from`. */
export function hops(colour: number, from: number, to: number, backward = false): number[] {
  if (from === Progress.base) return [cellOf(colour, 0)];
  const cells: number[] = [];
  if (isRaid(from)) {
    const lane = STRETCHES[raidLane(colour, from)];
    const stop = isRaid(to) ? raidDepth(to) : 0;
    for (let d = raidDepth(from) - 1; d >= stop; d--) {
      cells.push(d === 0 ? cellOf(colour, raidEntry(from)) : lane[d - 1]);
    }
    if (!isRaid(to)) for (let p = raidEntry(from) + 1; p <= to; p++) cells.push(cellOf(colour, p));
    return cells;
  }
  if (isRaid(to)) {
    for (let p = from + 1; p <= raidEntry(to); p++) cells.push(cellOf(colour, p));
    const lane = STRETCHES[raidLane(colour, to)];
    for (let d = 1; d <= raidDepth(to); d++) cells.push(lane[d - 1]);
    return cells;
  }
  if (!backward) {
    for (let p = from + 1; p <= to; p++) cells.push(cellOf(colour, p));
    return cells;
  }
  for (let p = from - 1; p >= to; p--) cells.push(cellOf(colour, p));
  return cells;
}
