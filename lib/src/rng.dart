/// Randomness the engine and AI draw from. Injected so games replay exactly.
abstract interface class LudoRng {
  /// A uniform integer in `[0, max)`.
  int nextInt(int max);
}

/// mulberry32: small, fast, and bit-identical to the TypeScript port, so
/// shared fixtures produce the same rolls in both engines.
final class SeededRng implements LudoRng {
  int _state;

  SeededRng(int seed) : _state = seed & 0xFFFFFFFF;

  int get state => _state;

  static int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;

  int nextUint32() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _imul(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  @override
  int nextInt(int max) => nextUint32() % max;
}
