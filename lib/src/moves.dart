import 'geometry.dart';
import 'json.dart';
import 'state.dart';

/// How a [LegalMove] moves its piece: out of base onto its start square,
/// forward along the track, or backward to capture (with
/// [RuleSet.backwardCaptures]).
enum MoveKind {
  /// Out of base onto the start square, with a six.
  leaveBase,

  /// Forward along the track.
  forward,

  /// Backward, to capture.
  backward,
}

/// A piece of a given seat.
final class PieceRef {
  /// Index into [GameState.seats].
  final int seat;

  /// Which of the seat's pieces, 0 to 3.
  final int piece;

  /// [seat]'s piece number [piece].
  const PieceRef(this.seat, this.piece);

  @override
  bool operator ==(Object other) => other is PieceRef && other.seat == seat && other.piece == piece;

  @override
  int get hashCode => Object.hash(seat, piece);

  @override
  String toString() => 'PieceRef($seat, $piece)';

  /// This reference as JSON.
  Map<String, Object?> toJson() => {'seat': seat, 'piece': piece};

  /// Reads a reference written by [toJson]. Throws a [FormatException] if it
  /// can't be.
  factory PieceRef.fromJson(Map<String, Object?> json) =>
      PieceRef(readInt(json, 'seat'), readInt(json, 'piece'));
}

/// A move the current player may make with a roll. Pass its [piece], [to] and
/// [roll] in a [MoveAction] to play it.
final class LegalMove {
  /// The roll this move spends, 1 to 6.
  final int roll;

  /// Which of the player's pieces moves, 0 to 3.
  final int piece;

  /// The piece's progress before the move ([Progress.base] when leaving base).
  final int from;

  /// The piece's progress after the move. After a side kick
  /// ([RuleSet.sideKicks]) that is the kicked piece's cell, across the arm
  /// from [landing].
  final int to;

  /// Where the roll lands the piece, before any side-kick slide across the
  /// arm. After a backward move behind the start, it counts down past 0 to
  /// the same cell as [to]. The same as [to] for every other move.
  int get landing => _landing ?? to;
  final int? _landing;

  /// Out of base, forward or backward.
  final MoveKind kind;

  /// Opponents' pieces sent back to base by this move. Empty for most moves.
  final List<PieceRef> captures;

  /// Of [captures], those kicked from across the arm ([RuleSet.sideKicks]).
  final List<PieceRef> sideKicks;

  /// A move of [piece] from [from] to [to].
  const LegalMove({
    required this.roll,
    required this.piece,
    required this.from,
    required this.to,
    required this.kind,
    this.captures = const [],
    this.sideKicks = const [],
    int? landing,
  }) : _landing = landing;

  /// Whether the move captures anything.
  bool get isCapture => captures.isNotEmpty;

  /// Whether the move brings the piece home.
  bool get reachesHome => to == Progress.home;

  /// Whether the piece moves backward (always to capture).
  bool get isBackward => kind == MoveKind.backward;

  /// Whether the piece turns into another colour's home stretch to kick
  /// ([RuleSet.homeKicks]).
  bool get isHomeKick => Progress.isRaid(to) && !Progress.isRaid(from);

  @override
  String toString() =>
      'LegalMove(piece $piece: $from → $to, ${kind.name}'
      '${isCapture ? ', captures $captures' : ''})';
}

/// Pieces in play, by the grid cell they stand on.
Map<int, List<PieceRef>> _occupants(GameState state) {
  final occupants = <int, List<PieceRef>>{};
  for (var s = 0; s < state.seats.length; s++) {
    final seat = state.seats[s];
    for (var p = 0; p < seat.pieces.length; p++) {
      final progress = seat.pieces[p];
      if (!Progress.isInPlay(progress)) continue;
      (occupants[BoardGeometry.cellOf(seat.colour, progress)] ??= []).add(PieceRef(s, p));
    }
  }
  return occupants;
}

/// Cells with walls, two or more pieces of a player with [RuleSet.stacking]:
/// `theirs`, which [seatIndex] may not land on or pass, and `own`, which its
/// other pieces may land on but not pass, with [RuleSet.wallsStopOwn].
({Set<int> theirs, Set<int> own}) _walls(
  GameState state,
  Map<int, List<PieceRef>> occupants,
  int seatIndex,
) {
  if (!state.rules.stacking) return (theirs: const {}, own: const {});
  final theirs = <int>{};
  final own = <int>{};
  for (final MapEntry(key: cell, value: refs) in occupants.entries) {
    for (var s = 0; s < state.seats.length; s++) {
      if (s == seatIndex && !state.rules.wallsStopOwn) continue;
      if (s == state.partnerOf(seatIndex)) continue;
      if (refs.where((r) => r.seat == s).length > 1) (s == seatIndex ? own : theirs).add(cell);
    }
  }
  return (theirs: theirs, own: own);
}

/// Every move the acting player ([GameState.actor]) may make with [roll], with
/// the pieces of [GameState.movingSeat].
/// The one place move legality is decided.
List<LegalMove> legalMoves(GameState state, int roll) {
  final rules = state.rules;
  final seatIndex = state.movingSeat;
  final seat = state.seats[seatIndex];
  final colour = seat.colour;
  final occupants = _occupants(state);
  final (theirs: walls, own: ownWalls) = _walls(state, occupants, seatIndex);
  final moves = <LegalMove>[];
  // Stopping where the roll lands instead of a side kick that slides back.
  final declined = <LegalMove>[];

  List<PieceRef> opponentsOn(int cell) => [
    for (final ref in occupants[cell] ?? const <PieceRef>[])
      if (!state.sameSide(seatIndex, ref.seat)) ref,
  ];

  /// What landing at [to] kicks, and where the piece ends up (across the
  /// arm after a side kick), or null if an own piece blocks it.
  ({List<PieceRef> all, List<PieceRef> side, int to})? landing(int to, int movingPiece) {
    final none = (all: <PieceRef>[], side: <PieceRef>[], to: to);
    if (to == Progress.home) return none;
    final cell = BoardGeometry.cellOf(colour, to);
    final here = occupants[cell] ?? const <PieceRef>[];
    if (!rules.stacking &&
        here.any(
          (r) =>
              state.sameSide(seatIndex, r.seat) && !(r.seat == seatIndex && r.piece == movingPiece),
        )) {
      return null;
    }

    final ring = BoardGeometry.ringIndex(colour, to);
    if (ring == null) {
      // A stretch cell: only raiders, or the owner's pieces under a raid,
      // can be kicked there, and only with home kicks.
      return rules.homeKicks ? (all: opponentsOn(cell), side: const [], to: to) : none;
    }
    final all = <PieceRef>[];
    if (!(rules.safeSquares && BoardGeometry.isSafeRing(ring))) all.addAll(opponentsOn(cell));

    final side = <PieceRef>[];
    var end = to;
    if (rules.sideKicks) {
      final across = BoardGeometry.across(cell);
      if (across != null) {
        final (other, between) = across;
        final blocked = (occupants[between] ?? const <PieceRef>[]).any(
          (r) => !(r.seat == seatIndex && r.piece == movingPiece),
        );
        final otherRing = BoardGeometry.ring.indexOf(other);
        final safe = rules.safeSquares && BoardGeometry.isSafeRing(otherRing);
        final victims = opponentsOn(other);
        // The kicker slides across onto the victim's cell. Never across its
        // own start into the end of its lap, past its home stretch's turn.
        final slide = BoardGeometry.slideAcross(colour, to);
        if (!blocked && !safe && !walls.contains(other) && victims.isNotEmpty && slide != null) {
          side.addAll(victims);
          end = slide;
        }
      }
    }
    return (all: [...all, ...side], side: side, to: end);
  }

  void add(int piece, int from, int to, MoveKind kind, {bool onlyToKick = false, int? walkedTo}) {
    if (walls.isNotEmpty || ownWalls.isNotEmpty) {
      final path = BoardGeometry.hops(
        colour,
        from,
        walkedTo ?? to,
        backward: kind == MoveKind.backward,
      );
      if (path.any(walls.contains)) return;
      if (path.take(path.length - 1).any(ownWalls.contains)) return;
    }
    final result = landing(to, piece);
    if (result == null || (onlyToKick && result.all.isEmpty)) return;
    moves.add(
      LegalMove(
        roll: roll,
        piece: piece,
        from: from,
        to: result.to,
        landing: walkedTo ?? to,
        kind: kind,
        captures: result.all,
        sideKicks: result.side,
      ),
    );
    // Sliding across the arm can lose ground, so then it's the player's choice.
    if (result.side.isEmpty || result.to >= to) return;
    final direct = [
      for (final ref in result.all)
        if (!result.side.contains(ref)) ref,
    ];
    if (onlyToKick && direct.isEmpty) return;
    declined.add(
      LegalMove(
        roll: roll,
        piece: piece,
        from: from,
        to: to,
        landing: walkedTo ?? to,
        kind: kind,
        captures: direct,
      ),
    );
  }

  for (var p = 0; p < seat.pieces.length; p++) {
    final from = seat.pieces[p];

    if (from == Progress.base) {
      if (roll == 6) add(p, from, 0, MoveKind.leaveBase);
      continue;
    }
    if (from == Progress.home) continue;

    if (Progress.isRaid(from)) {
      // In someone else's stretch: walk back out, then on along the ring.
      final depth = Progress.raidDepth(from);
      final entry = Progress.raidEntry(from);
      add(
        p,
        from,
        roll < depth ? Progress.raid(entry, depth - roll) : entry + roll - depth,
        MoveKind.forward,
      );
      continue;
    }

    var to = from + roll;
    if (to > Progress.home && !rules.exactRollHome) to = Progress.home;
    if (to <= Progress.home) add(p, from, to, MoveKind.forward);

    if (!Progress.isOnRing(from)) continue;

    // Backward only from the ring, never out of the home stretch, and onto
    // the ring: behind the start is the end of the lap, next to home.
    if (rules.backwardCaptures) {
      final back = from - roll;
      if (Progress.isOnRing(back)) {
        add(
          p,
          from,
          BoardGeometry.resolveBackward(back),
          MoveKind.backward,
          onlyToKick: true,
          walkedTo: back,
        );
      }
    }

    // Turning into another colour's stretch, only to kick.
    if (rules.homeKicks) {
      for (var lane = 0; lane < BoardGeometry.colours; lane++) {
        final entry = BoardGeometry.entryAhead(colour, lane, from);
        if (entry == null) continue;
        final depth = roll - (entry - from);
        if (depth < 1 || depth > Progress.home - Progress.firstStretch) continue;
        add(p, from, Progress.raid(entry, depth), MoveKind.forward, onlyToKick: true);
      }
    }
  }
  // A move is known by its piece, roll and [LegalMove.to], so a real one that
  // ends on the same cell stands for both.
  return [
    ...moves,
    for (final d in declined)
      if (!moves.any((m) => m.piece == d.piece && m.to == d.to)) d,
  ];
}
