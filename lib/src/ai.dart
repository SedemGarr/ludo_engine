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

  /// With [RuleSet.labourers]: kicking an opponent's last piece in play, so
  /// their rolls are yours until they throw a six.
  final int labour;

  /// When planning, with [RuleSet.labourers]: per threat to your own last
  /// piece in play.
  final int lastPiece;

  /// A move that earns another roll ([RuleSet.extraTurnOnCapture],
  /// [RuleSet.extraTurnOnHome]).
  final int extraTurn;

  /// When planning: per opponent piece that could capture one of yours where
  /// the plan leaves it, for a cautious player. Off (0) by default:
  /// [foresight] weighs danger better.
  final int exposed;

  /// When planning: per 10 steps an opponent's next roll could be expected
  /// to take off you, playing out every roll of each.
  final int foresight;

  /// How strongly a casual pick leans to the better moves: each move's share
  /// is its score over the worst one's, to this power (1 to 3).
  final int casualPower;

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
    this.risk = 0,
    this.farDanger = 0,
    this.options = 4,
    this.block = 3,
    this.homeBlock = 6,
    this.runner = 0,
    this.spreader = 0,
    this.labour = 20,
    this.lastPiece = 4,
    this.extraTurn = 8,
    this.exposed = 0,
    this.foresight = 15,
    this.casualPower = 2,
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
    'labour': labour,
    'lastPiece': lastPiece,
    'extraTurn': extraTurn,
    'exposed': exposed,
    'foresight': foresight,
    'casualPower': casualPower,
  };

  /// Reads weights written by [toJson]. Keys that are missing or aren't numbers
  /// keep their defaults and unknown ones are ignored, so a partial set from Remote Config is fine.
  factory AiWeights.fromJson(Map<String, Object?> json) {
    const d = AiWeights();
    int read(String key, int fallback) => switch (json[key]) {
      final num n when n.isFinite => n.toInt(),
      _ => fallback,
    };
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
      labour: read('labour', d.labour),
      lastPiece: read('lastPiece', d.lastPiece),
      extraTurn: read('extraTurn', d.extraTurn),
      exposed: read('exposed', d.exposed),
      foresight: read('foresight', d.foresight),
      casualPower: read('casualPower', d.casualPower),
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

    return pickCasually(rank(state, weights: weights), rng, weights: weights);
  }

  /// One of [candidates], best first as [rank] gives them: better ones more
  /// often, but any of them sometimes ([AiWeights.casualFloor],
  /// [AiWeights.casualPower]). Null if there are none.
  static LegalMove? pickCasually(
    List<ScoredMove> candidates,
    LudoRng rng, {
    AiWeights weights = const AiWeights(),
  }) {
    if (candidates.isEmpty) return null;
    final lowest = candidates.last.score;
    int share(ScoredMove c) {
      final lead = c.score - lowest + weights.casualFloor;
      return switch (weights.casualPower) {
        <= 1 => lead,
        2 => lead * lead,
        _ => lead * lead * lead,
      };
    }

    final shares = [for (final c in candidates) share(c)];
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
    final options = _filter(Engine.currentMoves(state), personality);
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

  /// A pacifist only makes kicks it can't avoid: an opponent sitting on its
  /// start cell. Everyone else weighs kicks against their other moves.
  static List<LegalMove> _filter(List<LegalMove> moves, Personality personality) =>
      personality != Personality.pacifist
      ? moves
      : [
          for (final m in moves)
            if (!m.isCapture || m.kind == MoveKind.leaveBase) m,
        ];

  /// The opponent furthest ahead, who non-pacifists like to knock back.
  static int? _leader(GameState state) {
    int? leader;
    var best = -1;
    for (final i in state.activeSeats) {
      if (state.sameSide(i, state.movingSeat) || state.seats[i].hasFinished) continue;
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
    final seat = state.seats[state.movingSeat];
    final rules = state.rules;
    var s = _gain(state, m, personality, target, w);

    final field = _Field(state);
    final ring = BoardGeometry.ringIndex(seat.colour, m.to);
    if (_joinsOwn(state, m.piece, m.to)) {
      if (ring != null) s += w.wall;
    } else {
      s -= w.danger * field.threats(state.movingSeat, m.to);
    }
    if (m.from != Progress.base && !_joinsOwn(state, m.piece, m.from)) {
      s += w.escape * field.threats(state.movingSeat, m.from);
    }

    if (rules.safeSquares && ring != null && BoardGeometry.isSafeRing(ring)) {
      s += w.safeSquare;
    }
    return s;
  }

  /// What [m] gains there and then, whatever the danger where it lands.
  static int _gain(
    GameState state,
    LegalMove m,
    Personality personality,
    int? target,
    AiWeights w,
  ) {
    final seat = state.seats[state.movingSeat];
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

    if (rules.labourers && personality != Personality.pacifist) {
      for (final v in {for (final c in m.captures) c.seat}) {
        final kicked = m.captures.where((c) => c.seat == v).length;
        final out = state.seats[v].pieces.where(Progress.isInPlay).length;
        if (kicked == out && !state.labour.containsKey(v)) s += w.labour;
      }
    }
    // A labourer's roll never earns another.
    if (state.mover == null &&
        ((rules.extraTurnOnCapture && m.isCapture) || (rules.extraTurnOnHome && m.reachesHome))) {
      s += w.extraTurn;
    }
    return s;
  }

  /// Whether [piece] at [progress] shares a cell with another of its own.
  static bool _joinsOwn(GameState state, int piece, int progress) {
    final me = state.seats[state.movingSeat];
    final cell = BoardGeometry.cellOf(me.colour, progress);
    for (var i = 0; i < me.pieces.length; i++) {
      if (i == piece || !Progress.isInPlay(me.pieces[i])) continue;
      if (BoardGeometry.cellOf(me.colour, me.pieces[i]) == cell) return true;
    }
    return false;
  }

  /// Opponent pieces that could capture the [GameState.movingSeat]'s piece at
  /// [progress] on their next roll, by whatever kicks the rules allow. Walls
  /// in their way count.
  static int threats(GameState state, int progress) =>
      _Field(state).threats(state.movingSeat, progress);

  /// The move that starts the best plan for every roll in hand, or null to
  /// pass. A plan is worth what each of its moves gains, scored as [score]
  /// does, plus how much better it leaves the board: which pieces are in
  /// danger, walled or safe once it's all played (squares only passed through
  /// between rolls don't count), and [shape]. The best few are then judged by
  /// what opponents could do next ([AiWeights.foresight]). Between equal plans
  /// it moves the piece furthest along. [rng] isn't used; it's there for the API.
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
    final seat = state.movingSeat;
    final mood = personality ?? state.current.effectivePersonality(state.rules);
    final aim = target ?? _leader(state);
    List<LegalMove> options(GameState s) => _filter([
      for (final m in Engine.currentMoves(s))
        if (allow == null || allow(m)) m,
    ], mood);
    int worth(GameState s) => shape(s, seat, weights) + _standing(s, seat, weights);
    final before = worth(state);

    var budget = _planBudget;
    (int, GameState) line(GameState s, int depth) {
      // An extra roll is already in the score; plan on with the rolls kept.
      if (s.phase == Phase.roll && s.turn == state.turn && s.bank.isNotEmpty) {
        s = s.copyWith(
          phase: Phase.move,
          die: () => s.bank.last,
          bank: s.bank.sublist(0, s.bank.length - 1),
        );
      }
      if (depth == 0 || s.phase != Phase.move || s.movingSeat != seat || s.turn != state.turn) {
        return (worth(s) - before, s);
      }
      final moves = options(s);
      if (moves.isEmpty || budget <= 0) return (worth(s) - before, s);
      (int, GameState)? best;
      for (final m in moves) {
        budget--;
        final (rest, end) = line(_play(s, m), depth - 1);
        final v = _gain(s, m, mood, aim, weights) + rest;
        if (best == null || v > best.$1) best = (v, end);
      }
      return best!;
    }

    final first = options(state);
    if (first.isEmpty) return null;
    if (first.length == 1) return first.single;
    final lines = [for (final m in first) line(_play(state, m), _planDepth - 1)];
    final scores = [
      for (final (i, m) in first.indexed) _gain(state, m, mood, aim, weights) + lines[i].$1,
    ];
    if (weights.foresight != 0) {
      for (var i = 0; i < scores.length; i++) {
        scores[i] -= _expectedLoss(lines[i].$2, seat) * weights.foresight ~/ 60;
      }
    }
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
      if (state.sameSide(s, seat)) continue;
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

  static GameState _play(GameState s, LegalMove m) => Engine.apply(
    s,
    MoveAction(s.actor, piece: m.piece, to: m.to, roll: m.roll),
    const _NoDice(),
  ).state;

  /// Where [seat]'s pieces stand in [state]: walled, safe or in danger, by the
  /// same weights as [score].
  static int _standing(GameState state, int seat, AiWeights w) {
    final me = state.seats[seat];
    final field = _Field(state);
    var s = 0;
    final cells = <int>{};
    for (final p in me.pieces) {
      if (!Progress.isInPlay(p)) continue;
      final cell = BoardGeometry.cellOf(me.colour, p);
      final ring = BoardGeometry.ringIndex(me.colour, p);
      if (!cells.add(cell) && ring != null) s += w.wall;
      if (w.exposed != 0) s -= w.exposed * field.threats(seat, p);
      if (state.rules.safeSquares && ring != null && BoardGeometry.isSafeRing(ring)) {
        s += w.safeSquare;
      }
    }
    return s;
  }

  /// Steps [seat] stands to lose to each opponent's next roll, if they play
  /// their worst: the sum over every opponent and every value of the die, so
  /// six times the expected loss.
  static int _expectedLoss(GameState state, int seat) {
    final me = state.seats[seat];
    final out = me.pieces.where(Progress.isInPlay).length;
    final field = _Field(state);
    var total = 0;
    for (var o = 0; o < state.seats.length; o++) {
      if (state.sameSide(o, seat) || state.seats[o].hasFinished || state.labour.containsKey(o)) {
        continue;
      }
      // Most can't kick anything: no need to play their rolls out. Threats
      // leave out raiders.
      if (!state.seats[o].pieces.any(Progress.isRaid) &&
          !me.pieces.any((p) => field.threats(seat, p, from: o) > 0)) {
        continue;
      }
      final theirs = state.copyWith(turn: o, mover: () => null);
      for (var roll = 1; roll <= 6; roll++) {
        var worst = 0;
        for (final m in legalMoves(theirs, roll)) {
          var loss = 0, lost = 0;
          for (final v in m.captures) {
            if (v.seat != seat) continue;
            lost++;
            loss += Progress.effective(me.pieces[v.piece]) + 1;
          }
          if (state.rules.labourers && lost > 0 && lost == out) loss += 15;
          if (loss > worst) worst = loss;
        }
        total += worst;
      }
    }
    return total;
  }

  /// What [seat]'s board in [state] is worth beyond what [score] counts move
  /// by move: walls that hold opponents up ([AiWeights.block],
  /// [AiWeights.homeBlock]), the extra risk to pieces far along
  /// ([AiWeights.risk]), and style ([AiWeights.runner],
  /// [AiWeights.spreader]). Used by [plan].
  static int shape(GameState state, int seat, AiWeights w) {
    final me = state.seats[seat];
    final rules = state.rules;
    var s = 0;
    final field = _Field(state);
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

    // Working out threats is most of the cost, so only if they'd count.
    final guarded = w.risk != 0 || (rules.labourers && out == 1 && w.lastPiece != 0);
    final walls = <int>{};
    for (final p in me.pieces) {
      final ring = BoardGeometry.ringIndex(me.colour, p);
      if (ring == null) {
        if (!guarded || !Progress.isInPlay(p)) continue;
        final threats = field.threats(seat, p);
        s -= threats * 6 * (Progress.effective(p) + 1) * w.risk ~/ 60;
        if (rules.labourers && out == 1) s -= threats * w.lastPiece;
        continue;
      }
      final walled = rules.stacking && (cells[BoardGeometry.cellOf(me.colour, p)] ?? 0) > 1;
      if (walled) {
        walls.add(ring);
        continue;
      }
      final far = rules.bankSixes ? _farThreats(state, seat, p) : 0;
      s -= far * w.farDanger;
      if (!guarded) continue;
      final threats = field.threats(seat, p);
      s -= (threats * 6 + far) * (Progress.effective(p) + 1) * w.risk ~/ 60;
      if (rules.labourers && out == 1) s -= threats * w.lastPiece;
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
        if (state.sameSide(o, seat)) continue;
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

/// The board by cell, for working out who could kick what.
final class _Field {
  final GameState state;

  /// Per cell, a bit for each seat with a piece there, and with two or more.
  final _here = List<int>.filled(BoardGeometry.cellCount, 0);
  final _walls = List<int>.filled(BoardGeometry.cellCount, 0);

  _Field(this.state) {
    for (var s = 0; s < state.seats.length; s++) {
      final seat = state.seats[s];
      for (final p in seat.pieces) {
        if (!Progress.isInPlay(p)) continue;
        final cell = BoardGeometry.cellOf(seat.colour, p);
        if (_here[cell] & 1 << s != 0) _walls[cell] |= 1 << s;
        _here[cell] |= 1 << s;
      }
    }
  }

  /// Whether somebody's wall on [cell] stops [seat] landing there.
  bool _stops(int seat, int cell) =>
      state.rules.stacking && _walls[cell] & ~(1 << seat | _partner(seat)) != 0;

  /// The bit for [seat]'s partner, whose walls let it through.
  int _partner(int seat) => switch (state.partnerOf(seat)) {
    final int p => 1 << p,
    null => 0,
  };

  /// Whether a wall on [cell], its own included, stops [seat] going past.
  bool _bars(int seat, int cell) =>
      state.rules.stacking &&
      (state.rules.wallsStopOwn ? _walls[cell] & ~_partner(seat) != 0 : _stops(seat, cell));

  /// Opponent pieces that could kick [seat]'s piece at [progress] with one
  /// roll, or only those of the seat [from].
  int threats(int seat, int progress, {int? from}) {
    if (!Progress.isInPlay(progress)) return 0;
    final rules = state.rules;
    final colour = state.seats[seat].colour;
    final cell = BoardGeometry.cellOf(colour, progress);
    final ring = BoardGeometry.ringIndex(colour, progress);
    if (ring == null) return rules.homeKicks ? _inColumn(seat, progress, cell, from) : 0;
    if (rules.safeSquares && BoardGeometry.isSafeRing(ring)) return 0;

    // The cell a side kick comes from, unless something stands between.
    int? across;
    if (rules.sideKicks) {
      if (BoardGeometry.across(cell) case (final other, final between) when _here[between] == 0) {
        across = BoardGeometry.ring.indexOf(other);
      }
    }
    var count = 0;
    for (var e = 0; e < state.seats.length; e++) {
      if (state.sameSide(e, seat) || (from != null && e != from) || _stops(e, cell)) continue;
      final enemy = state.seats[e];
      final side = across != null && _slides(enemy.colour, across) ? across : null;
      for (final p in enemy.pieces) {
        if (_reaches(e, enemy.colour, p, ring) ||
            (side != null && _reaches(e, enemy.colour, p, side))) {
          count++;
        }
      }
    }
    return count;
  }

  /// Whether a [colour] piece landing on [ring] may slide across from there.
  static bool _slides(int colour, int ring) {
    const len = BoardGeometry.ringLength;
    final at = (ring - BoardGeometry.startRing(colour) + len) % len;
    return BoardGeometry.slideAcross(colour, at > Progress.lastRing ? at - len : at) != null;
  }

  /// Whether [seat]'s piece at [p] can land on [ring] with one roll.
  bool _reaches(int seat, int colour, int p, int ring) {
    const len = BoardGeometry.ringLength;
    if (p == Progress.base) {
      return ring == BoardGeometry.startRing(colour) && !_stops(seat, BoardGeometry.ring[ring]);
    }
    final from = BoardGeometry.ringIndex(colour, p);
    if (from == null) return false;
    bool clear(int steps, int way) {
      for (var i = 1; i <= steps; i++) {
        final cell = BoardGeometry.ring[(from + i * way + len) % len];
        if (i < steps ? _bars(seat, cell) : _stops(seat, cell)) return false;
      }
      return true;
    }

    final ahead = (ring - from + len) % len;
    if (ahead >= 1 && ahead <= 6 && p + ahead <= Progress.lastRing && clear(ahead, 1)) return true;
    final behind = (from - ring + len) % len;
    return state.rules.backwardCaptures && behind >= 1 && behind <= 6 && clear(behind, -1);
  }

  /// [threats] to a piece in a home column, its own or one it's raiding.
  int _inColumn(int seat, int progress, int cell, int? from) {
    final colour = state.seats[seat].colour;
    final raid = Progress.isRaid(progress);
    final lane = raid ? BoardGeometry.raidLane(colour, progress) : colour;
    final depth = raid ? Progress.raidDepth(progress) : progress - Progress.lastRing;
    var count = 0;
    for (var e = 0; e < state.seats.length; e++) {
      if (state.sameSide(e, seat) || (from != null && e != from) || _stops(e, cell)) continue;
      final enemy = state.seats[e];
      for (final p in enemy.pieces) {
        if (!Progress.isInPlay(p) || Progress.isRaid(p)) continue;
        final int to, steps;
        if (enemy.colour == lane) {
          to = Progress.lastRing + depth;
          steps = to - p;
        } else {
          if (!Progress.isOnRing(p)) continue;
          final entry = BoardGeometry.entryAhead(enemy.colour, lane, p);
          if (entry == null) continue;
          to = Progress.raid(entry, depth);
          steps = entry - p + depth;
        }
        if (steps < 1 || steps > 6) continue;
        final path = BoardGeometry.hops(enemy.colour, p, to);
        if (_stops(e, path.last) || path.take(path.length - 1).any((c) => _bars(e, c))) continue;
        count++;
      }
    }
    return count;
  }
}

/// Moves never roll: planning plays them with this, which refuses to.
final class _NoDice implements LudoRng {
  const _NoDice();

  @override
  int nextInt(int max) => throw StateError('A move rolled a die');
}
