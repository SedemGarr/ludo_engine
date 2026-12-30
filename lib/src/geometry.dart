/// Where everything sits on the 15×15 board.
///
/// Cells are grid indices (`row * 15 + col`). Colours are numbered in the
/// order pieces travel round the ring: 0 top-left, 1 bottom-left,
/// 2 bottom-right, 3 top-right. Turn order follows the same order.
///
/// A piece's position is its *progress* along its own path:
/// - [Progress.base]: waiting in base
/// - [Progress.behindStart]: the ring cell just behind its start, reached only
///   by a backward capture. It is past the turn to the home stretch, so a
///   piece there goes all the way round. Further back than that, a backward
///   capture lands at the end of the lap ([BoardGeometry.resolveBackward]).
///   Games saved by 0.2 and 0.3 can hold pieces further behind, down to
///   [Progress.furthestBehind]
/// - 0–50: on the ring, 0 being its start cell
/// - 51–55: its home stretch
/// - [Progress.home]: finished
/// - [Progress.raid] values: in another colour's home stretch, after a home
///   kick ([RuleSet.homeKicks])
abstract final class Progress {
  /// Waiting in base, until a six brings it out.
  static const int base = -100;

  /// The ring cell just behind the start, reachable only backwards.
  static const int behindStart = -1;

  /// The furthest a piece can be behind its start: one cell short of a
  /// whole lap behind it. Backward captures can chain this far.
  static const int furthestBehind = -(BoardGeometry.ringLength - 1);

  /// The last ring cell before the home stretch.
  static const int lastRing = 50;

  /// The first cell of the home stretch, where nobody can capture it.
  static const int firstStretch = 51;

  /// Home: the piece has finished.
  static const int home = 56;

  static const int _raidBase = 1000;

  /// In another colour's home stretch, [depth] cells in (1 to 5), having
  /// turned in from progress [entry] on the ring, where it will come back out.
  static int raid(int entry, int depth) => _raidBase + (entry - furthestBehind) * 10 + depth;

  /// Whether progress [p] is in another colour's home stretch.
  static bool isRaid(int p) => p >= _raidBase;

  /// For a [raid] value: the ring progress it turned in from.
  static int raidEntry(int p) => (p - _raidBase) ~/ 10 + furthestBehind;

  /// For a [raid] value: how many cells into the stretch it is.
  static int raidDepth(int p) => (p - _raidBase) % 10;

  /// How far along its path a piece effectively is: a raider counts as being
  /// back at its entrance less the steps it must walk out.
  static int effective(int p) => isRaid(p) ? raidEntry(p) - raidDepth(p) : p;

  /// Whether progress [p] is on the shared ring, where pieces can meet.
  static bool isOnRing(int p) => p >= furthestBehind && p <= lastRing;

  /// Whether [p] is a progress a piece can have.
  static bool isValid(int p) =>
      p == base ||
      (p >= furthestBehind && p <= home) ||
      (isRaid(p) && isOnRing(raidEntry(p)) && raidDepth(p) >= 1 && raidDepth(p) <= 5);

  /// Whether progress [p] is out of base and not yet home.
  static bool isInPlay(int p) => isRaid(p) || (p >= furthestBehind && p < home);
}

/// The board's layout: the shared ring, each colour's home stretch, base
/// slots and centre, as grid cells. For drawing and animating; the rules
/// only need [ringLength], [ringOffsetPerColour] and [isSafeRing].
abstract final class BoardGeometry {
  /// Cells along each side of the square grid.
  static const int gridSize = 15;

  /// Cells in the whole grid.
  static const int cellCount = gridSize * gridSize;

  /// Cells in the shared ring.
  static const int ringLength = 52;

  /// Colours, and so the most players in a game.
  static const int colours = 4;

  /// Pieces each player has.
  static const int piecesPerSeat = 4;

  /// Ring cells between one colour's start and the next.
  static const int ringOffsetPerColour = 13;

  /// The shared ring, starting at colour 0's start cell, in travel order.
  static const List<int> ring = [
    21, 36, 51, 66, 81, 95, 94, 93, 92, 91, 90, 105, 120, //
    121, 122, 123, 124, 125, 141, 156, 171, 186, 201, 216, 217, 218, //
    203, 188, 173, 158, 143, 129, 130, 131, 132, 133, 134, 119, 104, //
    103, 102, 101, 100, 99, 83, 68, 53, 38, 23, 8, 7, 6, //
  ];

  /// Each colour's home stretch, five cells from the ring towards the centre.
  static const List<List<int>> stretches = [
    [22, 37, 52, 67, 82],
    [106, 107, 108, 109, 110],
    [202, 187, 172, 157, 142],
    [118, 117, 116, 115, 114],
  ];

  /// The cell where each colour's finished pieces are drawn.
  static const List<int> homes = [97, 111, 127, 113];

  /// Where each colour's four pieces wait in base.
  static const List<List<int>> baseSlots = [
    [16, 19, 61, 64],
    [151, 154, 196, 199],
    [160, 163, 205, 208],
    [25, 28, 70, 73],
  ];

  /// Top-left grid cell (row, col) of each colour's 6×6 base area.
  static const List<(int, int)> baseOrigins = [(0, 0), (9, 0), (9, 9), (0, 9)];

  /// The ring index of [colour]'s start cell.
  static int startRing(int colour) => colour * ringOffsetPerColour;

  /// Ring index for a progress value, or null when the piece is off the ring.
  static int? ringIndex(int colour, int progress) {
    if (!Progress.isOnRing(progress)) return null;
    return (startRing(colour) + progress + ringLength) % ringLength;
  }

  /// The ring index where [colour]'s home stretch turns off the ring.
  static int stretchEntry(int colour) => (startRing(colour) + Progress.lastRing) % ringLength;

  /// The progress, on [colour]'s path, of the cell where [lane]'s home
  /// stretch turns off, at or after [from]. Null if [colour]'s piece at
  /// [from] won't pass it before its own stretch.
  static int? entryAhead(int colour, int lane, int from) {
    if (lane == colour) return null;
    final ahead = (stretchEntry(lane) - startRing(colour) + ringLength) % ringLength;
    for (final entry in [ahead - ringLength, ahead]) {
      if (entry >= from && entry <= Progress.lastRing) return entry;
    }
    return null;
  }

  /// Whose home stretch a [colour] piece at raid progress [p] is in.
  static int raidLane(int colour, int p) {
    final ring = ringIndex(colour, Progress.raidEntry(p))!;
    return ((ring - Progress.lastRing + ringLength) % ringLength) ~/ ringOffsetPerColour;
  }

  /// For [RuleSet.sideKicks]: the cell straight across the arm from [cell],
  /// and the cell between them, or null when [cell] isn't in an outer lane.
  static (int across, int between)? across(int cell) {
    final row = cell ~/ gridSize, col = cell % gridSize;
    final inArmRows = row <= 5 || row >= 9;
    final inArmCols = col <= 5 || col >= 9;
    if ((col == 6 || col == 8) && inArmRows) {
      return (row * gridSize + 14 - col, row * gridSize + 7);
    }
    if ((row == 6 || row == 8) && inArmCols) {
      return ((14 - row) * gridSize + col, 7 * gridSize + col);
    }
    return null;
  }

  /// For [RuleSet.sideKicks]: the progress a [colour] piece at ring progress
  /// [progress] slides to after kicking straight across the arm, or null when
  /// it can't side-kick from there.
  ///
  /// In other colours' arms it slides straight across, staying on its lap.
  /// In its own arm, kicking from its start lane over to the end of its lap
  /// is a shortcut: it lands near its home stretch. Kicking the other way,
  /// from the end of its lap over to its start lane, isn't allowed.
  static int? slideAcross(int colour, int progress) {
    final at = ringIndex(colour, progress);
    if (at == null) return null;
    final pair = across(ring[at]);
    if (pair == null) return null;
    // Both cells as steps from this colour's start, 0 to 51.
    int fromStart(int ringIndex) => (ringIndex - startRing(colour) + ringLength) % ringLength;
    final here = fromStart(at);
    final there = fromStart(ring.indexOf(pair.$1));
    // Its own arm: the start lane runs from the cell behind its start
    // (51) through 4, the end of its lap from 44 to 49.
    if (here >= 44 && here <= 49) return null;
    if (here == ringLength - 1 || here <= 4) return there;
    return progress + there - here;
  }

  /// The grid cell a piece stands on. Base pieces use their own base slot.
  static int cellOf(int colour, int progress, {int piece = 0}) {
    if (progress == Progress.base) return baseSlots[colour][piece];
    if (progress == Progress.home) return homes[colour];
    if (Progress.isRaid(progress)) {
      return stretches[raidLane(colour, progress)][Progress.raidDepth(progress) - 1];
    }
    if (progress >= Progress.firstStretch) {
      return stretches[colour][progress - Progress.firstStretch];
    }
    return ring[ringIndex(colour, progress)!];
  }

  /// The progress a backward move lands on, given `from - steps`. Two or more
  /// cells behind the start is the end of the lap, with the home stretch just
  /// ahead. One behind is past the turn, so it stays [Progress.behindStart].
  static int resolveBackward(int virtualProgress) =>
      virtualProgress < Progress.behindStart ? virtualProgress + ringLength : virtualProgress;

  /// Safe squares (when the rule is on): every start cell and the cell
  /// eight steps after it.
  static bool isSafeRing(int ringIndex) {
    final offset = ringIndex % ringOffsetPerColour;
    return offset == 0 || offset == 8;
  }

  /// Grid cells visited step by step from `from` to `to`, excluding `from`.
  static List<int> hops(int colour, int from, int to, {bool backward = false}) {
    if (from == Progress.base) return [cellOf(colour, 0)];
    final cells = <int>[];
    if (Progress.isRaid(from)) {
      // Walking back out of someone's home stretch, then on along the ring.
      final lane = stretches[raidLane(colour, from)];
      final stop = Progress.isRaid(to) ? Progress.raidDepth(to) : 0;
      for (var d = Progress.raidDepth(from) - 1; d >= stop; d--) {
        cells.add(d == 0 ? cellOf(colour, Progress.raidEntry(from)) : lane[d - 1]);
      }
      if (!Progress.isRaid(to)) {
        for (var p = Progress.raidEntry(from) + 1; p <= to; p++) {
          cells.add(cellOf(colour, p));
        }
      }
      return cells;
    }
    if (Progress.isRaid(to)) {
      // Along the ring to the entrance, then into their stretch.
      for (var p = from + 1; p <= Progress.raidEntry(to); p++) {
        cells.add(cellOf(colour, p));
      }
      final lane = stretches[raidLane(colour, to)];
      for (var d = 1; d <= Progress.raidDepth(to); d++) {
        cells.add(lane[d - 1]);
      }
      return cells;
    }
    if (!backward) {
      for (var p = from + 1; p <= to; p++) {
        cells.add(cellOf(colour, p));
      }
      return cells;
    }
    for (var p = from - 1; p >= to; p--) {
      cells.add(cellOf(colour, p));
    }
    return cells;
  }
}
