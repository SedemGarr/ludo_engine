/** Where dice and the computer players' choices come from. Pass your own to control them. */
export interface LudoRng {
  /** A uniform integer from 0 up to, but not including, `max`. */
  nextInt(max: number): number;
}

/** mulberry32, bit-identical to SeededRng in the Dart engine: the same seed plays the same game. */
export class SeededRng implements LudoRng {
  #state: number;

  constructor(seed: number) {
    this.#state = seed >>> 0;
  }

  /** The generator's current state. A SeededRng made from it carries on where this one is. */
  get state(): number {
    return this.#state;
  }

  /** The next number in the sequence, from 0 to 2^32 - 1. */
  nextUint32(): number {
    this.#state = (this.#state + 0x6d2b79f5) >>> 0;
    let t = this.#state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return (t ^ (t >>> 14)) >>> 0;
  }

  nextInt(max: number): number {
    return this.nextUint32() % max;
  }
}

/** Unpredictable rolls, from the Web Crypto API. Use this for real games, above all on a server. */
export const cryptoRng: LudoRng = {
  nextInt(max) {
    // Draws again from the uneven end of the range, so no number is favoured.
    const limit = 2 ** 32 - (2 ** 32 % max);
    const draw = new Uint32Array(1);
    do crypto.getRandomValues(draw);
    while (draw[0] >= limit);
    return draw[0] % max;
  },
};
