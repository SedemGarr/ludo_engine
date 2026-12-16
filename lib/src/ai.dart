import 'actions.dart';
import 'engine.dart';
import 'geometry.dart';
import 'moves.dart';
import 'rng.dart';
import 'state.dart';

/// How much the computer values each feature of a move. Integers only, so
/// the Dart and TypeScript engines score moves identically. Tunable through
/// Remote Config ([AiWeights.fromJson] ignores unknown and missing keys).
final class AiWeights {
  /// Per step of progress gained (negative for a backward move).
  final int progress;

  /// Bringing a piece out of base.
  final int leaveBase;

  /// Extra for leaving base when no other piece is in play.
  final int leaveBaseWhenEmpty;

  /// Bringing a piece home.
  final int home;

  /// Entering the home stretch, where nobody can capture you.
  final int enterStretch;

  /// A capture, to a [Personality.pacifist] (negative: it would rather not).
  final int capturePacifist;

  /// A capture, to a [Personality.averageJoe].
  final int captureAverage;

  /// A capture, to a [Personality.vicious].
  final int captureVicious;

  /// Capturing the opponent who's furthest ahead.
  final int target;

  /// Per 10 steps the captured piece had travelled.
  final int victimProgress;

  /// Per opponent piece that could capture you where you land.
  final int danger;

  /// Per opponent piece threatening the cell you leave.
  final int escape;

  /// Landing on a safe square (with [RuleSet.safeSquares]).
  final int safeSquare;

  /// Landing on an own piece to make a wall (with [RuleSet.stacking]).
  final int wall;

  /// Added to every option in casual mode so weak moves still get picked
  /// sometimes. Higher means more random.
  final int casualFloor;

  // Tuned with tool/tune.dart: ~84% against a random mover, ~70% against
  // the first version of these weights (leaveBase 10, danger 8, escape 6).
  /// Weights for scoring moves. The defaults are tuned; change one to
  /// experiment.
  const AiWeights({
    this.progress = 2,
    this.leaveBase = 20,
    this.leaveBaseWhenEmpty = 6,
    this.home = 18,
    this.enterStretch = 6,
    this.capturePacifist = -30,
    this.captureAverage = 10,
    this.captureVicious = 22,
    this.target = 8,
    this.victimProgress = 3,
    this.danger = 3,
    this.escape = 2,
    this.safeSquare = 5,
    this.wall = 4,
    this.casualFloor = 4,
  });

  /// These weights as JSON, keyed by field name.
  Map<String, int> toJson() => {
    'progress': progress,
    'leaveBase': leaveBase,
    'leaveBaseWhenEmpty': leaveBaseWhenEmpty,
    'home': home,
    'enterStretch': enterStretch,
    'capturePacifist': capturePacifist,
    'captureAverage': captureAverage,
    'captureVicious': captureVicious,
    'target': target,
    'victimProgress': victimProgress,
    'danger': danger,
    'escape': escape,
    'safeSquare': safeSquare,
    'wall': wall,
    'casualFloor': casualFloor,
  };

  /// Reads weights written by [toJson]. Missing keys keep their defaults and
  /// unknown ones are ignored, so a partial set from Remote Config is fine.
  factory AiWeights.fromJson(Map<String, Object?> json) {
    const d = AiWeights();
    int read(String key, int fallback) => (json[key] as num?)?.toInt() ?? fallback;
    return AiWeights(
      progress: read('progress', d.progress),
      leaveBase: read('leaveBase', d.leaveBase),
      leaveBaseWhenEmpty: read('leaveBaseWhenEmpty', d.leaveBaseWhenEmpty),
      home: read('home', d.home),
      enterStretch: read('enterStretch', d.enterStretch),
      capturePacifist: read('capturePacifist', d.capturePacifist),
      captureAverage: read('captureAverage', d.captureAverage),
      captureVicious: read('captureVicious', d.captureVicious),
      target: read('target', d.target),
      victimProgress: read('victimProgress', d.victimProgress),
      danger: read('danger', d.danger),
      escape: read('escape', d.escape),
      safeSquare: read('safeSquare', d.safeSquare),
      wall: read('wall', d.wall),
      casualFloor: read('casualFloor', d.casualFloor),
    );
  }

  /// What a capture is worth to a player of personality [p].
  int captureFor(Personality p) => switch (p) {
    Personality.pacifist => capturePacifist,
    Personality.averageJoe => captureAverage,
    Personality.vicious => captureVicious,
  };
}

/// A legal move with the computer's score for it. Higher is better.
final class ScoredMove {
  /// The move.
  final LegalMove move;

  /// What it's worth to the current player, by [AiWeights].
  final int score;

  /// [move], worth [score].
  const ScoredMove(this.move, this.score);

  @override
  String toString() => 'ScoredMove($move, $score)';
}

/// The computer players: what they choose, and why.
abstract final class AiPlayer {
  /// The computer's action for the current seat.
  static GameAction decide(GameState state, LudoRng rng, {AiWeights weights = const AiWeights()}) {
    final seat = state.actor;
    if (state.phase == Phase.roll) return RollAction(seat);
    final move = chooseMove(state, rng, weights: weights);
    return move == null
        ? PassAction(seat)
        : MoveAction(seat, piece: move.piece, to: move.to, roll: move.roll);
  }

  /// The move to play, or null to pass.
  static LegalMove? chooseMove(
    GameState state,
    LudoRng rng, {
    AiWeights weights = const AiWeights(),
  }) {
    final candidates = rank(state, weights: weights);
    if (candidates.isEmpty) return null;

    if (state.rules.hardcoreAi) {
      final best = candidates.first.score;
      final ties = candidates.where((c) => c.score == best).toList();
      return ties.length == 1 ? ties.single.move : ties[rng.nextInt(ties.length)].move;
    }

    final lowest = candidates.last.score;
    final shares = [for (final c in candidates) c.score - lowest + weights.casualFloor];
    var pick = rng.nextInt(shares.fold(0, (a, b) => a + b));
    for (var i = 0; i < candidates.length; i++) {
      pick -= shares[i];
      if (pick < 0) return candidates[i].move;
    }
    return candidates.last.move;
  }

  /// The moves this seat's personality would consider, best first. Ties keep
  /// the order [legalMoves] produced them in.
  static List<ScoredMove> rank(GameState state, {AiWeights weights = const AiWeights()}) {
    final personality = state.current.effectivePersonality(state.rules);
    final options = _filter(Engine.currentMoves(state), personality, state.rules.hardcoreAi);
    final target = _leader(state);
    final scored = [
      for (final m in options) ScoredMove(m, score(state, m, personality, target, weights)),
    ];
    // Insertion sort: stable, and identical in the TypeScript port.
    for (var i = 1; i < scored.length; i++) {
      final item = scored[i];
      var j = i - 1;
      while (j >= 0 && scored[j].score < item.score) {
        scored[j + 1] = scored[j];
        j--;
      }
      scored[j + 1] = item;
    }
    return scored;
  }

  static List<LegalMove> _filter(List<LegalMove> moves, Personality personality, bool hardcore) {
    switch (personality) {
      case Personality.pacifist:
        // Only kicks it can't avoid: an opponent sitting on its start cell.
        return [
          for (final m in moves)
            if (!m.isCapture || m.kind == MoveKind.leaveBase) m,
        ];
      case Personality.averageJoe:
        // No filter: it weighs kicks against progress like any other move.
        return moves;
      case Personality.vicious:
        if (!hardcore) return moves;
        final kicks = [
          for (final m in moves)
            if (m.isCapture) m,
        ];
        return kicks.isEmpty ? moves : kicks;
    }
  }

  /// The opponent furthest ahead, who non-pacifists like to knock back.
  static int? _leader(GameState state) {
    int? leader;
    var best = -1;
    for (final i in state.activeSeats) {
      if (i == state.actor) continue;
      final progress = state.seats[i].totalProgress;
      if (progress > best) {
        best = progress;
        leader = i;
      }
    }
    return leader;
  }

  /// What [m] is worth to the current player of [state], who plays as
  /// [personality]. [target] is the opponent they most want to knock back
  /// (usually whoever is winning), or null. Used by [rank]; public so moves
  /// can be explained or tested.
  static int score(
    GameState state,
    LegalMove m,
    Personality personality,
    int? target,
    AiWeights w,
  ) {
    final seat = state.current;
    final rules = state.rules;
    final from = m.from == Progress.base ? Progress.behindStart : Progress.effective(m.from);
    final to = Progress.effective(m.to);
    var s = (to - from) * w.progress;

    if (m.kind == MoveKind.leaveBase) {
      s += w.leaveBase;
      if (!seat.hasPiecesInPlay) s += w.leaveBaseWhenEmpty;
    }
    if (m.reachesHome) {
      s += w.home;
    } else if (to >= Progress.firstStretch && from <= Progress.lastRing) {
      s += w.enterStretch;
    }

    for (final victim in m.captures) {
      s += w.captureFor(personality);
      final victimProgress = Progress.effective(state.seats[victim.seat].pieces[victim.piece]) + 1;
      s += victimProgress * w.victimProgress ~/ 10;
      if (victim.seat == target && personality != Personality.pacifist) {
        s += w.target;
      }
    }

    final ring = BoardGeometry.ringIndex(seat.colour, m.to);
    if (ring != null && _joinsOwn(state, m.piece, m.to)) {
      s += w.wall;
    } else {
      s -= w.danger * threats(state, m.to);
    }
    if (m.from != Progress.base && !_joinsOwn(state, m.piece, m.from)) {
      s += w.escape * threats(state, m.from);
    }

    if (rules.safeSquares && ring != null && BoardGeometry.isSafeRing(ring)) {
      s += w.safeSquare;
    }
    return s;
  }

  /// Whether [piece] at [progress] shares a cell with another of its own.
  static bool _joinsOwn(GameState state, int piece, int progress) {
    final me = state.current;
    final cell = BoardGeometry.cellOf(me.colour, progress);
    for (var i = 0; i < me.pieces.length; i++) {
      if (i == piece || !Progress.isInPlay(me.pieces[i])) continue;
      if (BoardGeometry.cellOf(me.colour, me.pieces[i]) == cell) return true;
    }
    return false;
  }

  /// Opponent pieces that could capture the current seat's piece standing at
  /// [progress] on their next roll.
  static int threats(GameState state, int progress) {
    final me = state.current;
    final ring = BoardGeometry.ringIndex(me.colour, progress);
    if (ring == null) return 0;
    final rules = state.rules;
    if (rules.safeSquares && BoardGeometry.isSafeRing(ring)) return 0;

    const len = BoardGeometry.ringLength;
    var count = 0;
    for (var s = 0; s < state.seats.length; s++) {
      if (s == state.actor) continue;
      final enemy = state.seats[s];
      for (final p in enemy.pieces) {
        if (p == Progress.base) {
          if (ring == BoardGeometry.startRing(enemy.colour)) count++;
          continue;
        }
        final theirs = BoardGeometry.ringIndex(enemy.colour, p);
        if (theirs == null) continue;
        final ahead = (ring - theirs + len) % len;
        if (ahead >= 1 && ahead <= 6 && p + ahead <= Progress.lastRing) {
          count++;
          continue;
        }
        final behind = (theirs - ring + len) % len;
        if (rules.backwardCaptures && behind >= 1 && behind <= 6) count++;
      }
    }
    return count;
  }
}
