import 'geometry.dart';
import 'state.dart';

enum MoveKind { leaveBase, forward, backward }

/// A piece of a given seat.
final class PieceRef {
  final int seat;
  final int piece;

  const PieceRef(this.seat, this.piece);

  @override
  bool operator ==(Object other) => other is PieceRef && other.seat == seat && other.piece == piece;

  @override
  int get hashCode => Object.hash(seat, piece);

  @override
  String toString() => 'PieceRef($seat, $piece)';

  Map<String, Object?> toJson() => {'seat': seat, 'piece': piece};

  factory PieceRef.fromJson(Map<String, Object?> json) =>
      PieceRef(json['seat'] as int, json['piece'] as int);
}

final class LegalMove {
  final int piece;
  final int from;
  final int to;
  final MoveKind kind;
  final List<PieceRef> captures;

  const LegalMove({
    required this.piece,
    required this.from,
    required this.to,
    required this.kind,
    this.captures = const [],
  });

  bool get isCapture => captures.isNotEmpty;
  bool get reachesHome => to == Progress.home;
  bool get isBackward => kind == MoveKind.backward;

  @override
  String toString() =>
      'LegalMove(piece $piece: $from → $to, ${kind.name}'
      '${isCapture ? ', captures $captures' : ''})';
}

/// Pieces of other seats standing on each ring cell.
Map<int, List<PieceRef>> _ringOccupants(GameState state) {
  final occupants = <int, List<PieceRef>>{};
  for (var s = 0; s < state.seats.length; s++) {
    final seat = state.seats[s];
    for (var p = 0; p < seat.pieces.length; p++) {
      final ring = BoardGeometry.ringIndex(seat.colour, seat.pieces[p]);
      if (ring != null) (occupants[ring] ??= []).add(PieceRef(s, p));
    }
  }
  return occupants;
}

/// Every move the current player may make with [roll]. The one place move
/// legality is decided.
List<LegalMove> legalMoves(GameState state, int roll) {
  final rules = state.rules;
  final seatIndex = state.turn;
  final seat = state.current;
  final occupants = _ringOccupants(state);
  final moves = <LegalMove>[];

  /// Captures at [progress], or null if the move is blocked by an own piece.
  List<PieceRef>? landing(int progress, int movingPiece) {
    if (progress == Progress.home) return const [];
    for (var p = 0; p < seat.pieces.length; p++) {
      if (p != movingPiece && seat.pieces[p] == progress && !rules.stacking) {
        return null;
      }
    }
    final ring = BoardGeometry.ringIndex(seat.colour, progress);
    if (ring == null) return const [];
    if (rules.safeSquares && BoardGeometry.isSafeRing(ring)) return const [];
    return [
      for (final ref in occupants[ring] ?? const <PieceRef>[])
        if (ref.seat != seatIndex) ref,
    ];
  }

  for (var p = 0; p < seat.pieces.length; p++) {
    final from = seat.pieces[p];

    if (from == Progress.base) {
      if (roll != 6) continue;
      final captures = landing(0, p);
      if (captures != null) {
        moves.add(
          LegalMove(piece: p, from: from, to: 0, kind: MoveKind.leaveBase, captures: captures),
        );
      }
      continue;
    }
    if (from == Progress.home) continue;

    var to = from + roll;
    if (to > Progress.home && !rules.exactRollHome) to = Progress.home;
    if (to <= Progress.home) {
      final captures = landing(to, p);
      if (captures != null) {
        moves.add(
          LegalMove(piece: p, from: from, to: to, kind: MoveKind.forward, captures: captures),
        );
      }
    }

    if (rules.backwardCaptures) {
      final back = BoardGeometry.resolveBackward(from - roll);
      // Only onto the ring: nobody else can be in this seat's home stretch.
      if (Progress.isOnRing(back)) {
        final captures = landing(back, p);
        if (captures != null && captures.isNotEmpty) {
          moves.add(
            LegalMove(piece: p, from: from, to: back, kind: MoveKind.backward, captures: captures),
          );
        }
      }
    }
  }
  return moves;
}
