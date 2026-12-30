import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

// Run in JavaScript too (dart test -p node), where a product of two 32-bit
// numbers is too big to be exact.
void main() {
  const sequences = {
    1: [2693262067, 11749833, 2265367787, 4213581821],
    7: [50271532, 266108690, 4195786334, 3002305430],
    42: [2581720956, 1925393290, 3661312704, 2876485805],
  };
  for (final MapEntry(key: seed, value: numbers) in sequences.entries) {
    test('seed $seed gives the same numbers on every platform', () {
      final rng = SeededRng(seed);
      expect([for (final _ in numbers) rng.nextUint32()], numbers);
    });
  }

  test('a generator made from a state carries on from it', () {
    final rng = SeededRng(9)..nextUint32();
    final copy = SeededRng(rng.state);
    expect(
      [for (var i = 0; i < 50; i++) copy.nextInt(6)],
      [for (var i = 0; i < 50; i++) rng.nextInt(6)],
    );
  });
}
