/// Where everything sits on the 15×15 board.
///
/// Cells are grid indices (`row * 15 + col`). Colours are numbered in the
/// order pieces travel round the ring: 0 top-left, 1 bottom-left,
/// 2 bottom-right, 3 top-right. Turn order follows the same order.
///
/// A piece's position is its *progress* along its own path:
/// - [Progress.base]: waiting in base
/// - [Progress.behindStart]: the ring cell just behind its start, which its
///   path never visits going forwards (only reachable by a backward capture)
/// - 0–50: on the ring, 0 being its start cell
/// - 51–55: its home stretch
/// - [Progress.home]: finished
abstract final class Progress {
  static const int base = -100;
  static const int behindStart = -1;
  static const int lastRing = 50;
  static const int firstStretch = 51;
  static const int home = 56;

  static bool isOnRing(int p) => p >= behindStart && p <= lastRing;
  static bool isInPlay(int p) => p >= behindStart && p < home;
}

abstract final class BoardGeometry {
  static const int gridSize = 15;
  static const int cellCount = gridSize * gridSize;
  static const int ringLength = 52;
  static const int colours = 4;
  static const int piecesPerSeat = 4;
  static const int ringOffsetPerColour = 13;

  /// The shared ring, starting at colour 0's start cell, in travel order.
  static const List<int> ring = [
    21, 36, 51, 66, 81, 95, 94, 93, 92, 91, 90, 105, 120, //
    121, 122, 123, 124, 125, 141, 156, 171, 186, 201, 216, 217, 218, //
    203, 188, 173, 158, 143, 129, 130, 131, 132, 133, 134, 119, 104, //
    103, 102, 101, 100, 99, 83, 68, 53, 38, 23, 8, 7, 6, //
  ];

  static const List<List<int>> stretches = [
    [22, 37, 52, 67, 82],
    [106, 107, 108, 109, 110],
    [202, 187, 172, 157, 142],
    [118, 117, 116, 115, 114],
  ];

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

  static int startRing(int colour) => colour * ringOffsetPerColour;

  /// Ring index for a progress value, or null when the piece is off the ring.
  static int? ringIndex(int colour, int progress) {
    if (progress == Progress.behindStart) {
      return (startRing(colour) + ringLength - 1) % ringLength;
    }
    if (progress >= 0 && progress <= Progress.lastRing) {
      return (startRing(colour) + progress) % ringLength;
    }
    return null;
  }

  /// The grid cell a piece stands on. Base pieces use their own base slot.
  static int cellOf(int colour, int progress, {int piece = 0}) {
    if (progress == Progress.base) return baseSlots[colour][piece];
    if (progress == Progress.home) return homes[colour];
    if (progress >= Progress.firstStretch) {
      return stretches[colour][progress - Progress.firstStretch];
    }
    return ring[ringIndex(colour, progress)!];
  }

  /// The progress a backward move lands on, given the virtual target
  /// `from - steps`. Crossing behind the start wraps to the end of the lap.
  static int resolveBackward(int virtualProgress) {
    if (virtualProgress >= Progress.behindStart) return virtualProgress;
    return ringLength + virtualProgress;
  }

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
    if (!backward) {
      for (var p = from + 1; p <= to; p++) {
        cells.add(cellOf(colour, p));
      }
      return cells;
    }
    // Backward. `to` may have wrapped past the start to the end of the lap.
    final steps = to <= from ? from - to : from - (to - ringLength);
    for (var i = 1; i <= steps; i++) {
      cells.add(cellOf(colour, resolveBackward(from - i)));
    }
    return cells;
  }
}
