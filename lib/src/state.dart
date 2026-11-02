import 'geometry.dart';
import 'rules.dart';

enum Personality {
  pacifist(4),
  averageJoe(0),
  vicious(-4);

  /// Reputation a computer player starts with.
  final int baseline;

  const Personality(this.baseline);

  static const int threshold = 3;
  static const int limit = 6;

  /// Kicking lowers reputation, passing up a kick raises it.
  static Personality fromReputation(int reputation) {
    if (reputation <= -threshold) return vicious;
    if (reputation >= threshold) return pacifist;
    return averageJoe;
  }
}

enum Phase { roll, move, ended }

final class SeatStats {
  final int rolls;
  final int sixes;
  final int kicks;
  final int kicked;
  final int missedKicks;
  final int piecesHome;

  const SeatStats({
    this.rolls = 0,
    this.sixes = 0,
    this.kicks = 0,
    this.kicked = 0,
    this.missedKicks = 0,
    this.piecesHome = 0,
  });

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

  Map<String, Object?> toJson() => {
    'rolls': rolls,
    'sixes': sixes,
    'kicks': kicks,
    'kicked': kicked,
    'missedKicks': missedKicks,
    'piecesHome': piecesHome,
  };

  factory SeatStats.fromJson(Map<String, Object?> json) => SeatStats(
    rolls: json['rolls'] as int? ?? 0,
    sixes: json['sixes'] as int? ?? 0,
    kicks: json['kicks'] as int? ?? 0,
    kicked: json['kicked'] as int? ?? 0,
    missedKicks: json['missedKicks'] as int? ?? 0,
    piecesHome: json['piecesHome'] as int? ?? 0,
  );
}

/// One player in the game. [id], [name] and [avatar] are carried for the UI
/// and the server; the rules never look at them.
final class Seat {
  final String id;
  final String name;
  final int avatar;
  final int colour;
  final bool isAi;
  final Personality personality;
  final int reputation;
  final List<int> pieces;
  final SeatStats stats;

  const Seat({
    required this.id,
    required this.name,
    required this.colour,
    this.avatar = 0,
    this.isAi = false,
    this.personality = Personality.averageJoe,
    this.reputation = 0,
    this.pieces = const [Progress.base, Progress.base, Progress.base, Progress.base],
    this.stats = const SeatStats(),
  });

  factory Seat.ai({
    required String id,
    required String name,
    required int colour,
    required Personality personality,
    int avatar = 0,
  }) => Seat(
    id: id,
    name: name,
    colour: colour,
    avatar: avatar,
    isAi: true,
    personality: personality,
    reputation: personality.baseline,
  );

  bool get hasFinished => pieces.every((p) => p == Progress.home);

  bool get hasPiecesInPlay => pieces.any(Progress.isInPlay);

  /// Total steps travelled, 0 at the start, 4 × 57 when finished.
  int get totalProgress => pieces.fold(0, (sum, p) => sum + (p == Progress.base ? 0 : p + 1));

  Personality effectivePersonality(RuleSet rules) =>
      rules.adaptiveAi ? Personality.fromReputation(reputation) : personality;

  Seat copyWith({
    String? id,
    String? name,
    int? avatar,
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
    isAi: isAi ?? this.isAi,
    personality: personality ?? this.personality,
    reputation: (reputation ?? this.reputation).clamp(-Personality.limit, Personality.limit),
    pieces: pieces ?? this.pieces,
    stats: stats ?? this.stats,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'avatar': avatar,
    'colour': colour,
    'isAi': isAi,
    'personality': personality.name,
    'reputation': reputation,
    'pieces': pieces,
    'stats': stats.toJson(),
  };

  factory Seat.fromJson(Map<String, Object?> json) => Seat(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    avatar: json['avatar'] as int? ?? 0,
    colour: json['colour'] as int,
    isAi: json['isAi'] as bool? ?? false,
    personality: Personality.values.byName(
      json['personality'] as String? ?? Personality.averageJoe.name,
    ),
    reputation: json['reputation'] as int? ?? 0,
    pieces: List<int>.unmodifiable(json['pieces'] as List<Object?>),
    stats: SeatStats.fromJson(
      (json['stats'] as Map<Object?, Object?>? ?? const {}).cast<String, Object?>(),
    ),
  );
}

/// Everything the rules need to know about a game in progress. Immutable:
/// [Engine.apply] returns a new state.
final class GameState {
  static const int schemaVersion = 1;

  final RuleSet rules;

  /// In turn order (by colour).
  final List<Seat> seats;

  /// Index into [seats] of the player to act.
  final int turn;
  final Phase phase;

  /// The roll waiting to be used, during [Phase.move].
  final int? die;
  final int consecutiveSixes;

  /// Seat indices in the order they finished. Complete once [Phase.ended].
  final List<int> finishOrder;

  /// Bumped on every action, so the server can reject stale ones.
  final int seq;

  const GameState({
    required this.rules,
    required this.seats,
    this.turn = 0,
    this.phase = Phase.roll,
    this.die,
    this.consecutiveSixes = 0,
    this.finishOrder = const [],
    this.seq = 0,
  });

  Seat get current => seats[turn];

  bool get isOver => phase == Phase.ended;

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

  GameState copyWith({
    RuleSet? rules,
    List<Seat>? seats,
    int? turn,
    Phase? phase,
    int? Function()? die,
    int? consecutiveSixes,
    List<int>? finishOrder,
    int? seq,
  }) => GameState(
    rules: rules ?? this.rules,
    seats: seats ?? this.seats,
    turn: turn ?? this.turn,
    phase: phase ?? this.phase,
    die: die != null ? die() : this.die,
    consecutiveSixes: consecutiveSixes ?? this.consecutiveSixes,
    finishOrder: finishOrder ?? this.finishOrder,
    seq: seq ?? this.seq,
  );

  GameState replaceSeat(int index, Seat seat) => copyWith(seats: [...seats]..[index] = seat);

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
  };

  factory GameState.fromJson(Map<String, Object?> json) => GameState(
    rules: RuleSet.fromJson((json['rules'] as Map<Object?, Object?>).cast<String, Object?>()),
    seats: [
      for (final s in json['seats'] as List<Object?>)
        Seat.fromJson((s as Map<Object?, Object?>).cast<String, Object?>()),
    ],
    turn: json['turn'] as int? ?? 0,
    phase: Phase.values.byName(json['phase'] as String? ?? 'roll'),
    die: json['die'] as int?,
    consecutiveSixes: json['consecutiveSixes'] as int? ?? 0,
    finishOrder: List<int>.unmodifiable(json['finishOrder'] as List<Object?>? ?? const []),
    seq: json['seq'] as int? ?? 0,
  );
}
