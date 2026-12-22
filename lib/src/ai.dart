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

  /// When planning: per opponent piece up to six cells behind a wall, which
  /// it can't get past.
  final int block;

  /// When planning: a wall on the last six cells before an opponent's home
  /// column, while they have pieces out to stop.
  final int homeBlock;

  /// When planning: per threat to a piece, per 10 steps it has come, so a
  /// piece far along is guarded more than one just out. A threat from far
  /// off (see [farDanger]) counts a sixth as much: it's about as likely.
  final int risk;

  /// When planning, with [RuleSet.bankSixes]: per opponent piece 7 to 12
  /// cells behind, which can reach with a six and then the rest (about a
  /// sixth as likely as one within six). Off (0) by default: it measured
  /// worse, as small weights override the better tie-break ([plan]).
  final int farDanger;

  /// When planning, with [RuleSet.exactRollHome]: per value of the die (1 to
  /// 6) that some piece could use next turn, so the endgame keeps its
  /// options open instead of waiting on one number.
  final int options;

  /// When planning: per step of the furthest piece still on its way, for a
  /// player who runs one piece home at a time. Off (0) by default.
  final int runner;

  /// When planning: per piece out and on its way, for a player who brings
  /// everyone out. Off (0) by default.
  final int spreader;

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
    this.risk = 2,
    this.farDanger = 0,
    this.options = 4,
    this.block = 3,
    this.homeBlock = 6,
    this.runner = 0,
    this.spreader = 0,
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
    'risk': risk,
    'farDanger': farDanger,
    'options': options,
    'block': block,
    'homeBlock': homeBlock,
    'runner': runner,
    'spreader': spreader,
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
      risk: read('risk', d.risk),
      farDanger: read('farDanger', d.farDanger),
      options: read('options', d.options),
      block: read('block', d.block),
      homeBlock: read('homeBlock', d.homeBlock),
      runner: read('runner', d.runner),
      spreader: read('spreader', d.spreader),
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
    // At its hardest it plans the whole hand, judging the board it leaves.
    if (state.rules.hardcoreAi) return plan(state, rng, weights: weights);

    final candidates = rank(state, weights: weights);
    if (candidates.isEmpty) return null;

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
  static int threats(GameState state, int progress) => _threatsTo(state, state.actor, progress);

  static int _threatsTo(GameState state, int seat, int progress) {
    final me = state.seats[seat];
    final ring = BoardGeometry.ringIndex(me.colour, progress);
    if (ring == null) return 0;
    final rules = state.rules;
    if (rules.safeSquares && BoardGeometry.isSafeRing(ring)) return 0;

    const len = BoardGeometry.ringLength;
    var count = 0;
    for (var s = 0; s < state.seats.length; s++) {
      if (s == seat) continue;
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

  /// The move that starts the best plan for every roll in hand, or null to
  /// pass. A plan is worth what [score] gives each of its moves, as the board
  /// stands when it's played, plus how much better it leaves the things
  /// [score] can't see ([shape]): walls holding opponents up, a far-along
  /// piece left exposed, and a player's style. Between equal plans it moves the
  /// piece furthest along. [rng] isn't used; it's there for the API.
  ///
  /// [personality] defaults to the seat's own and [target] to the leader.
  /// [allow], if given, rules moves out at every step of a plan.
  static LegalMove? plan(
    GameState state,
    LudoRng rng, {
    AiWeights weights = const AiWeights(),
    Personality? personality,
    int? target,
    bool Function(LegalMove)? allow,
  }) {
    final seat = state.actor;
    final mood = personality ?? state.current.effectivePersonality(state.rules);
    final aim = target ?? _leader(state);
    List<LegalMove> options(GameState s) => [
      for (final m in _filter(Engine.currentMoves(s), mood, s.rules.hardcoreAi))
        if (allow == null || allow(m)) m,
    ];
    final before = shape(state, seat, weights);

    var budget = _planBudget;
    int line(GameState s, int depth) {
      if (depth == 0 || s.phase != Phase.move || s.actor != seat || s.turn != state.turn) {
        return shape(s, seat, weights) - before;
      }
      final moves = options(s);
      if (moves.isEmpty || budget <= 0) return shape(s, seat, weights) - before;
      int? best;
      for (final m in moves) {
        budget--;
        final v = score(s, m, mood, aim, weights) + line(_play(s, seat, m), depth - 1);
        if (best == null || v > best) best = v;
      }
      return best!;
    }

    final first = options(state);
    if (first.isEmpty) return null;
    final scores = [
      for (final m in first)
        score(state, m, mood, aim, weights) + line(_play(state, seat, m), _planDepth - 1),
    ];
    // Between equal plans, the one that moves the piece furthest along:
    // pushing a leader on wins far more games than a coin toss does.
    var pick = 0;
    for (var i = 1; i < first.length; i++) {
      final better =
          scores[i] > scores[pick] ||
          (scores[i] == scores[pick] && _along(first[i]) > _along(first[pick]));
      if (better) pick = i;
    }
    return first[pick];
  }

  /// Opponent pieces 7 to 12 cells behind [seat]'s piece at [progress],
  /// whose way round passes it: a six and then the rest reaches it.
  static int _farThreats(GameState state, int seat, int progress) {
    final me = state.seats[seat];
    final ring = BoardGeometry.ringIndex(me.colour, progress);
    if (ring == null) return 0;
    if (state.rules.safeSquares && BoardGeometry.isSafeRing(ring)) return 0;
    const len = BoardGeometry.ringLength;
    var count = 0;
    for (var s = 0; s < state.seats.length; s++) {
      if (s == seat) continue;
      final enemy = state.seats[s];
      for (final q in enemy.pieces) {
        final theirs = BoardGeometry.ringIndex(enemy.colour, q);
        if (theirs == null) continue;
        final ahead = (ring - theirs + len) % len;
        if (ahead >= 7 && ahead <= 12 && q + ahead <= Progress.lastRing) count++;
      }
    }
    return count;
  }

  /// How far along the piece a move starts from is, base last.
  static int _along(LegalMove m) =>
      m.from == Progress.base ? Progress.base : Progress.effective(m.from);

  /// Rolls a plan looks ahead through, at most, and moves it tries in all.
  static const _planDepth = 4;
  static const _planBudget = 600;

  static GameState _play(GameState s, int seat, LegalMove m) => Engine.apply(
    s,
    MoveAction(seat, piece: m.piece, to: m.to, roll: m.roll),
    const _NoDice(),
  ).state;

  /// What [seat]'s board in [state] is worth beyond what [score] counts move
  /// by move: walls that hold opponents up ([AiWeights.block],
  /// [AiWeights.homeBlock]), the extra risk to pieces far along
  /// ([AiWeights.risk]), and style ([AiWeights.runner],
  /// [AiWeights.spreader]). Used by [plan].
  static int shape(GameState state, int seat, AiWeights w) {
    final me = state.seats[seat];
    final rules = state.rules;
    var s = 0;
    var out = 0;
    int? lead;
    final cells = <int, int>{};
    for (final p in me.pieces) {
      if (p == Progress.base || p == Progress.home) continue;
      out++;
      final at = Progress.effective(p);
      if (lead == null || at > lead) lead = at;
      if (BoardGeometry.ringIndex(me.colour, p) != null) {
        final cell = BoardGeometry.cellOf(me.colour, p);
        cells[cell] = (cells[cell] ?? 0) + 1;
      }
    }
    s += out * w.spreader + (lead ?? 0) * w.runner;

    final walls = <int>{};
    for (final p in me.pieces) {
      final ring = BoardGeometry.ringIndex(me.colour, p);
      if (ring == null) continue;
      final walled = rules.stacking && (cells[BoardGeometry.cellOf(me.colour, p)] ?? 0) > 1;
      if (walled) {
        walls.add(ring);
        continue;
      }
      final far = rules.bankSixes ? _farThreats(state, seat, p) : 0;
      s -= far * w.farDanger;
      if (w.risk != 0) {
        final odds = _threatsTo(state, seat, p) * 6 + far;
        s -= odds * (Progress.effective(p) + 1) * w.risk ~/ 60;
      }
    }

    if (rules.exactRollHome && w.options != 0) {
      var usable = 0;
      for (var v = 1; v <= 6; v++) {
        for (final p in me.pieces) {
          final ok = p == Progress.base
              ? v == 6
              : p != Progress.home && (Progress.isRaid(p) || p + v <= Progress.home);
          if (ok) {
            usable++;
            break;
          }
        }
      }
      s += usable * w.options;
    }

    const len = BoardGeometry.ringLength;
    for (final wall in walls) {
      for (var o = 0; o < state.seats.length; o++) {
        if (o == seat) continue;
        final enemy = state.seats[o];
        var holding = false;
        for (final q in enemy.pieces) {
          final theirs = BoardGeometry.ringIndex(enemy.colour, q);
          if (theirs == null) continue;
          holding = true;
          final gap = (wall - theirs + len) % len;
          if (gap >= 1 && gap <= 6 && q + gap <= Progress.lastRing) s += w.block;
        }
        // Their progress at the wall's cell: the last six before their column.
        final atWall = (wall - BoardGeometry.startRing(enemy.colour) + len) % len;
        if (holding && atWall > Progress.lastRing - 6 && atWall <= Progress.lastRing) {
          s += w.homeBlock;
        }
      }
    }
    return s;
  }
}

/// Moves never roll: planning plays them with this, which refuses to.
final class _NoDice implements LudoRng {
  const _NoDice();

  @override
  int nextInt(int max) => throw StateError('A move rolled a die');
}
