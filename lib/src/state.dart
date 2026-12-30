import 'geometry.dart';
import 'json.dart';
import 'rules.dart';

/// How a computer player treats other players' pieces. See [AiPlayer].
enum Personality {
  /// Never captures, except when bringing a piece out lands on someone.
  pacifist(4),

  /// Weighs captures like any other move.
  averageJoe(0),

  /// Goes out of its way to capture, especially whoever is winning.
  vicious(-4);

  /// Reputation a computer player starts with.
  final int baseline;

  /// A personality starting at [baseline] reputation.
  const Personality(this.baseline);

  /// Reputation at or beyond which a player turns [pacifist] (positive) or
  /// [vicious] (negative), with [RuleSet.adaptiveAi].
  static const int threshold = 3;

  /// Reputation never goes beyond this, either way.
  static const int limit = 6;

  /// Kicking lowers reputation, passing up a kick raises it.
  static Personality fromReputation(int reputation) {
    if (reputation <= -threshold) return vicious;
    if (reputation >= threshold) return pacifist;
    return averageJoe;
  }
}

/// Where the current turn has got to.
enum Phase {
  /// The current player rolls next.
  roll,

  /// The current player moves (or passes) with [GameState.die].
  move,

  /// The game is over.
  ended,
}

/// What a player has done so far this game.
final class SeatStats {
  /// Times they rolled.
  final int rolls;

  /// Sixes they rolled.
  final int sixes;

  /// Opponents' pieces they captured.
  final int kicks;

  /// Of their pieces captured by others.
  final int kicked;

  /// Captures they could have made and didn't.
  final int missedKicks;

  /// Pieces they brought home.
  final int piecesHome;

  /// Stats, all zero by default.
  const SeatStats({
    this.rolls = 0,
    this.sixes = 0,
    this.kicks = 0,
    this.kicked = 0,
    this.missedKicks = 0,
    this.piecesHome = 0,
  });

  /// These stats with the given ones changed.
  SeatStats copyWith({
    int? rolls,
    int? sixes,
    int? kicks,
    int? kicked,
    int? missedKicks,
    int? piecesHome,
  }) => SeatStats(
    rolls: rolls ?? this.rolls,
    sixes: sixes ?? this.sixes,
    kicks: kicks ?? this.kicks,
    kicked: kicked ?? this.kicked,
    missedKicks: missedKicks ?? this.missedKicks,
    piecesHome: piecesHome ?? this.piecesHome,
  );

  /// These stats as JSON.
  Map<String, Object?> toJson() => {
    'rolls': rolls,
    'sixes': sixes,
    'kicks': kicks,
    'kicked': kicked,
    'missedKicks': missedKicks,
    'piecesHome': piecesHome,
  };

  /// Reads stats written by [toJson]. Missing counts are zero.
  factory SeatStats.fromJson(Map<String, Object?> json) => SeatStats(
    rolls: readInt(json, 'rolls', or: 0, min: 0),
    sixes: readInt(json, 'sixes', or: 0, min: 0),
    kicks: readInt(json, 'kicks', or: 0, min: 0),
    kicked: readInt(json, 'kicked', or: 0, min: 0),
    missedKicks: readInt(json, 'missedKicks', or: 0, min: 0),
    piecesHome: readInt(json, 'piecesHome', or: 0, min: 0),
  );
}

/// One player in the game. [id], [name], [avatar] and [look] are carried for the UI
/// and the server; the rules never look at them.
final class Seat {
  /// Who this is to the app or server, e.g. a user id. Unique in the game.
  final String id;

  /// The name to show.
  final String name;

  /// An avatar code for the UI.
  final int avatar;

  /// Another avatar code for the UI, as text, for avatar formats a number
  /// can't hold; empty if there isn't one. Written only when set, and
  /// ignored by readers that predate it, so apps can keep [avatar] for
  /// those.
  final String look;

  /// 0 to 3. Sets where the seat's pieces start and its turn order.
  final int colour;

  /// Played by the computer.
  final bool isAi;

  /// The computer's personality, when [RuleSet.adaptiveAi] is off. With it on,
  /// [reputation] decides; see [effectivePersonality].
  final Personality personality;

  /// Goes down with every capture and up with every capture passed up,
  /// between -[Personality.limit] and [Personality.limit].
  final int reputation;

  /// Each piece's progress (see [Progress]), four of them.
  final List<int> pieces;

  /// What this player has done so far.
  final SeatStats stats;

  /// A player, with every piece in base unless [pieces] says otherwise.
  const Seat({
    required this.id,
    required this.name,
    required this.colour,
    this.avatar = 0,
    this.look = '',
    this.isAi = false,
    this.personality = Personality.averageJoe,
    this.reputation = 0,
    this.pieces = const [Progress.base, Progress.base, Progress.base, Progress.base],
    this.stats = const SeatStats(),
  });

  /// A computer player, starting with its personality's reputation.
  factory Seat.ai({
    required String id,
    required String name,
    required int colour,
    required Personality personality,
    int avatar = 0,
    String look = '',
  }) => Seat(
    id: id,
    name: name,
    colour: colour,
    avatar: avatar,
    look: look,
    isAi: true,
    personality: personality,
    reputation: personality.baseline,
  );

  /// Whether every piece is home.
  bool get hasFinished => pieces.every((p) => p == Progress.home);

  /// Whether any piece is out of base and not yet home.
  bool get hasPiecesInPlay => pieces.any(Progress.isInPlay);

  /// Total steps travelled, 0 at the start, 4 × 57 when finished.
  int get totalProgress => pieces.fold(0, (sum, p) {
    final e = Progress.effective(p);
    return sum + (e < 0 ? 0 : e + 1);
  });

  /// The personality this seat plays with under [rules]: from [reputation]
  /// with [RuleSet.adaptiveAi], otherwise [personality].
  Personality effectivePersonality(RuleSet rules) =>
      rules.adaptiveAi ? Personality.fromReputation(reputation) : personality;

  /// This seat with the given fields changed. [reputation] is kept within
  /// ±[Personality.limit].
  Seat copyWith({
    String? id,
    String? name,
    int? avatar,
    String? look,
    bool? isAi,
    Personality? personality,
    int? reputation,
    List<int>? pieces,
    SeatStats? stats,
  }) => Seat(
    id: id ?? this.id,
    name: name ?? this.name,
    colour: colour,
    avatar: avatar ?? this.avatar,
    look: look ?? this.look,
    isAi: isAi ?? this.isAi,
    personality: personality ?? this.personality,
    reputation: (reputation ?? this.reputation).clamp(-Personality.limit, Personality.limit),
    pieces: pieces ?? this.pieces,
    stats: stats ?? this.stats,
  );

  /// This seat as JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'avatar': avatar,
    if (look.isNotEmpty) 'look': look,
    'colour': colour,
    'isAi': isAi,
    'personality': personality.name,
    'reputation': reputation,
    'pieces': pieces,
    'stats': stats.toJson(),
  };

  /// Reads a seat written by [toJson]. Throws a [FormatException] if it can't
  /// be played: a colour or a piece off the board, say.
  factory Seat.fromJson(Map<String, Object?> json) {
    final pieces = asInts(json['pieces'], 'pieces');
    if (pieces.length != BoardGeometry.piecesPerSeat || !pieces.every(Progress.isValid)) {
      throw FormatException('pieces should be four places on the board: $pieces');
    }
    return Seat(
      id: readString(json, 'id'),
      name: readString(json, 'name', or: ''),
      avatar: readInt(json, 'avatar', or: 0),
      look: readString(json, 'look', or: ''),
      colour: readInt(json, 'colour', min: 0, max: BoardGeometry.colours - 1),
      isAi: readBool(json, 'isAi', or: false),
      personality: readEnum(json, 'personality', Personality.values, or: Personality.averageJoe),
      reputation: readInt(json, 'reputation', or: 0),
      pieces: pieces,
      stats: SeatStats.fromJson(asObject(json['stats'] ?? const <String, Object?>{}, 'stats')),
    );
  }
}

/// Everything the rules need to know about a game in progress. Immutable:
/// [Engine.apply] returns a new state.
final class GameState {
  /// The JSON format's version, written as `v` by [toJson].
  static const int schemaVersion = 1;

  /// The house rules for this game.
  final RuleSet rules;

  /// In turn order (by colour).
  final List<Seat> seats;

  /// Index into [seats] of the player to act.
  final int turn;

  /// Whether the current player rolls next or moves.
  final Phase phase;

  /// The latest roll waiting to be used, during [Phase.move].
  final int? die;

  /// Rolls made before [die] and not yet spent, with [RuleSet.bankSixes].
  /// Not empty in [Phase.roll] when the player is adding to them.
  final List<int> bank;

  /// Sixes the current player has rolled in a row this turn.
  final int consecutiveSixes;

  /// Seat indices in the order they finished. Complete once [Phase.ended].
  /// With [RuleSet.teams], empty until then: the winning pair, then the other.
  final List<int> finishOrder;

  /// Bumped on every action, so the server can reject stale ones.
  final int seq;

  /// With [RuleSet.labourers]: each labourer's seat, mapped to the seat they
  /// work for. Their rolls go to that seat until they roll a six.
  final Map<int, int> labour;

  /// During [Phase.move], the seat using a labourer's roll, when it isn't
  /// [turn]'s own. See [actor].
  final int? mover;

  /// Pieces of [turn]'s seat that kicked this turn, each mapped to the rolls
  /// that were still in hand when it did. A piece can't spend those on
  /// itself: after a kick, the rest of those rolls go to other pieces. Rolls
  /// made after the kick are its to use.
  final Map<int, List<int>> benched;

  /// A game state. Start a game with [Engine.newGame] rather than this.
  const GameState({
    required this.rules,
    required this.seats,
    this.turn = 0,
    this.phase = Phase.roll,
    this.die,
    this.bank = const [],
    this.consecutiveSixes = 0,
    this.finishOrder = const [],
    this.seq = 0,
    this.labour = const {},
    this.mover,
    this.benched = const {},
  });

  /// Every roll in hand, oldest first: [bank], then [die].
  List<int> get dice => [...bank, ?die];

  /// The seat to act now: [turn], except when it moves with a labourer's
  /// roll. Moves and passes come from this seat.
  int get actor => mover ?? turn;

  /// The seat opposite [seat], who plays with them, with [RuleSet.teams].
  /// Otherwise null.
  int? partnerOf(int seat) => rules.teams && seats.length == 4 ? (seat + 2) % 4 : null;

  /// Whether [a] and [b] are the same player or partners.
  bool sameSide(int a, int b) => a == b || partnerOf(a) == b;

  /// The seat whose pieces the next move moves: [actor]'s own, or with
  /// [RuleSet.teams] and all of those home, their partner's.
  int get movingSeat {
    final partner = partnerOf(actor);
    return partner != null && current.hasFinished ? partner : actor;
  }

  /// The seats that won, once the game [isOver]: one, or two partners.
  Set<int> get winners => isOver ? finishOrder.take(rules.teams ? 2 : 1).toSet() : const {};

  /// Where [seat] came, 1 for first, or null before then. Partners share a
  /// place, so it's 1 or 2 with [RuleSet.teams].
  int? placeOf(int seat) {
    final i = finishOrder.indexOf(seat);
    if (i < 0) return null;
    return rules.teams ? i ~/ 2 + 1 : i + 1;
  }

  /// The player to act ([actor]).
  Seat get current => seats[actor];

  /// Whether the game has ended.
  bool get isOver => phase == Phase.ended;

  /// The index of the seat with [Seat.id] [id], or null.
  int? seatIndexOf(String id) {
    final i = seats.indexWhere((s) => s.id == id);
    return i < 0 ? null : i;
  }

  /// Seats still playing.
  Iterable<int> get activeSeats sync* {
    for (var i = 0; i < seats.length; i++) {
      if (!finishOrder.contains(i)) yield i;
    }
  }

  /// This state with the given fields changed. Pass `die: () => null` to
  /// clear the die.
  GameState copyWith({
    RuleSet? rules,
    List<Seat>? seats,
    int? turn,
    Phase? phase,
    int? Function()? die,
    List<int>? bank,
    int? consecutiveSixes,
    List<int>? finishOrder,
    int? seq,
    Map<int, int>? labour,
    int? Function()? mover,
    Map<int, List<int>>? benched,
  }) => GameState(
    rules: rules ?? this.rules,
    seats: seats ?? this.seats,
    turn: turn ?? this.turn,
    phase: phase ?? this.phase,
    die: die != null ? die() : this.die,
    bank: bank ?? this.bank,
    consecutiveSixes: consecutiveSixes ?? this.consecutiveSixes,
    finishOrder: finishOrder ?? this.finishOrder,
    seq: seq ?? this.seq,
    labour: labour ?? this.labour,
    mover: mover != null ? mover() : this.mover,
    benched: benched ?? this.benched,
  );

  /// This state with the seat at [index] replaced by [seat].
  GameState replaceSeat(int index, Seat seat) =>
      copyWith(seats: List.unmodifiable([...seats]..[index] = seat));

  /// This state as JSON, for saving or sending.
  Map<String, Object?> toJson() => {
    'v': schemaVersion,
    'rules': rules.toJson(),
    'seats': [for (final s in seats) s.toJson()],
    'turn': turn,
    'phase': phase.name,
    'die': die,
    'consecutiveSixes': consecutiveSixes,
    'finishOrder': finishOrder,
    'seq': seq,
    // Written only when in use, so states without them read as before.
    if (labour.isNotEmpty) 'labour': {for (final e in labour.entries) '${e.key}': e.value},
    if (mover != null) 'mover': mover,
    if (bank.isNotEmpty) 'bank': bank,
    if (benched.isNotEmpty) 'benched': {for (final e in benched.entries) '${e.key}': e.value},
  };

  /// Reads a state written by [toJson].
  ///
  /// Throws a [FormatException] if it was written by a newer version of the
  /// format ([schemaVersion]), or isn't a game that can be played on. That
  /// catches damaged saves, not cheating: keep the real state on the server.
  factory GameState.fromJson(Map<String, Object?> json) {
    final version = readInt(json, 'v', or: schemaVersion, min: 1);
    if (version > schemaVersion) {
      throw FormatException('Saved by a newer version of the format: $version');
    }
    // A game saved before one of these rules carries on without it.
    final rules = RuleSet.fromJson({
      'bankSixes': false,
      'wallsStopOwn': false,
      ...asObject(json['rules'], 'rules'),
    });
    final seats = List<Seat>.unmodifiable([
      for (final s in asList(json['seats'], 'seats')) Seat.fromJson(asObject(s, 'seat')),
    ]);
    if (seats.length < 2 || seats.length > BoardGeometry.colours) {
      throw FormatException('A game needs 2 to 4 seats: ${seats.length}');
    }
    for (var i = 1; i < seats.length; i++) {
      if (seats[i].colour <= seats[i - 1].colour) {
        throw const FormatException('Seats should have different colours, in order');
      }
    }
    if (rules.teams && seats.length != 4) {
      throw FormatException('Two against two needs 4 seats: ${seats.length}');
    }
    final last = seats.length - 1;
    final phase = readEnum(json, 'phase', Phase.values, or: Phase.roll);
    final die = readIntOrNull(json, 'die', min: 1, max: 6);
    if (phase == Phase.move && die == null) throw const FormatException('No die to move with');
    final finishOrder = readInts(json, 'finishOrder', min: 0, max: last);
    if (finishOrder.toSet().length != finishOrder.length) {
      throw FormatException('A seat finished twice: $finishOrder');
    }
    return GameState(
      rules: rules,
      seats: seats,
      turn: readInt(json, 'turn', or: 0, min: 0, max: last),
      phase: phase,
      die: die,
      consecutiveSixes: readInt(json, 'consecutiveSixes', or: 0, min: 0),
      finishOrder: finishOrder,
      seq: readInt(json, 'seq', or: 0, min: 0),
      labour: Map.unmodifiable({
        for (final e in readIndexed(json, 'labour', maxKey: last).entries)
          e.key: asInt(e.value, 'labour', min: 0, max: last),
      }),
      mover: readIntOrNull(json, 'mover', min: 0, max: last),
      bank: readInts(json, 'bank', min: 1, max: 6),
      benched: Map.unmodifiable({
        for (final e in readIndexed(
          json,
          'benched',
          maxKey: BoardGeometry.piecesPerSeat - 1,
        ).entries)
          e.key: asInts(e.value, 'benched', min: 1, max: 6),
      }),
    );
  }
}
