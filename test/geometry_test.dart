import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

// The original app's per-colour paths and start back-kick cells. The new
// ring model must reproduce them exactly. Old player 1 = colour 0 (TL),
// 2 = colour 3 (TR), 3 = colour 1 (BL), 4 = colour 2 (BR).
const _oldPaths = {
  0: [
    21,
    36,
    51,
    66,
    81,
    95,
    94,
    93,
    92,
    91,
    90,
    105,
    120,
    121,
    122,
    123,
    124,
    125,
    141,
    156,
    171,
    186,
    201,
    216,
    217,
    218,
    203,
    188,
    173,
    158,
    143,
    129,
    130,
    131,
    132,
    133,
    134,
    119,
    104,
    103,
    102,
    101,
    100,
    99,
    83,
    68,
    53,
    38,
    23,
    8,
    7,
    22,
    37,
    52,
    67,
    82,
    97,
  ],
  3: [
    103,
    102,
    101,
    100,
    99,
    83,
    68,
    53,
    38,
    23,
    8,
    7,
    6,
    21,
    36,
    51,
    66,
    81,
    95,
    94,
    93,
    92,
    91,
    90,
    105,
    120,
    121,
    122,
    123,
    124,
    125,
    141,
    156,
    171,
    186,
    201,
    216,
    217,
    218,
    203,
    188,
    173,
    158,
    143,
    129,
    130,
    131,
    132,
    133,
    134,
    119,
    118,
    117,
    116,
    115,
    114,
    113,
  ],
  1: [
    121,
    122,
    123,
    124,
    125,
    141,
    156,
    171,
    186,
    201,
    216,
    217,
    218,
    203,
    188,
    173,
    158,
    143,
    129,
    130,
    131,
    132,
    133,
    134,
    119,
    104,
    103,
    102,
    101,
    100,
    99,
    83,
    68,
    53,
    38,
    23,
    8,
    7,
    6,
    21,
    36,
    51,
    66,
    81,
    95,
    94,
    93,
    92,
    91,
    90,
    105,
    106,
    107,
    108,
    109,
    110,
    111,
  ],
  2: [
    203,
    188,
    173,
    158,
    143,
    129,
    130,
    131,
    132,
    133,
    134,
    119,
    104,
    103,
    102,
    101,
    100,
    99,
    83,
    68,
    53,
    38,
    23,
    8,
    7,
    6,
    21,
    36,
    51,
    66,
    81,
    95,
    94,
    93,
    92,
    91,
    90,
    105,
    120,
    121,
    122,
    123,
    124,
    125,
    141,
    156,
    171,
    186,
    201,
    216,
    217,
    202,
    187,
    172,
    157,
    142,
    127,
  ],
};

const _oldBackKicks = {
  0: [21, 6, 7, 8, 23, 38, 53],
  3: [103, 104, 119, 134, 133, 132, 131],
  1: [121, 120, 105, 90, 91, 92, 93],
  2: [203, 218, 217, 216, 201, 186, 171],
};

void main() {
  test('ring has 52 distinct cells', () {
    expect(BoardGeometry.ring.toSet(), hasLength(52));
  });

  for (final MapEntry(key: colour, value: path) in _oldPaths.entries) {
    test('colour $colour path matches the original board', () {
      expect(path, hasLength(57));
      expect([for (var p = 0; p <= Progress.home; p++) BoardGeometry.cellOf(colour, p)], path);
    });

    test('colour $colour start back-kick cells match the original board', () {
      final cells = [
        for (var behind = 0; behind <= 6; behind++) BoardGeometry.cellOf(colour, -behind),
      ];
      expect(cells, _oldBackKicks[colour]);
    });
  }

  test('base slots sit inside the right base area', () {
    for (var c = 0; c < 4; c++) {
      final (row0, col0) = BoardGeometry.baseOrigins[c];
      for (final cell in BoardGeometry.baseSlots[c]) {
        final row = cell ~/ 15, col = cell % 15;
        expect(row, inInclusiveRange(row0, row0 + 5));
        expect(col, inInclusiveRange(col0, col0 + 5));
      }
    }
  });

  test('hops step forward one cell at a time', () {
    expect(BoardGeometry.hops(0, 0, 3), [36, 51, 66]);
    expect(BoardGeometry.hops(0, Progress.base, 0), [21]);
    expect(BoardGeometry.hops(0, 54, 56), [82, 97]);
  });

  test('hops backward across the start keep counting down', () {
    // From 2 back 4: 1, 0, behind start, then cell 7 (two behind).
    expect(BoardGeometry.hops(0, 2, -2, backward: true), [36, 21, 6, 7]);
  });

  test('cells behind the start are the cells at the end of the lap', () {
    for (var c = 0; c < 4; c++) {
      for (var behind = 1; behind <= 51; behind++) {
        expect(
          BoardGeometry.ringIndex(c, -behind),
          (BoardGeometry.startRing(c) - behind + 52) % 52,
        );
      }
    }
  });

  test('safe squares are the starts and 8 steps on', () {
    expect(
      [
        for (var r = 0; r < 52; r++)
          if (BoardGeometry.isSafeRing(r)) r,
      ],
      [0, 8, 13, 21, 26, 34, 39, 47],
    );
  });
}
