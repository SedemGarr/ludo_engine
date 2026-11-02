/// What a player asks to do. [seat] is checked against whose turn it is.
sealed class GameAction {
  final int seat;

  const GameAction(this.seat);

  Map<String, Object?> toJson();

  factory GameAction.fromJson(Map<String, Object?> json) {
    final seat = json['seat'] as int;
    return switch (json['type']) {
      'roll' => RollAction(seat),
      'move' => MoveAction(seat, piece: json['piece'] as int, to: json['to'] as int),
      'pass' => PassAction(seat),
      final type => throw FormatException('Unknown action type: $type'),
    };
  }
}

final class RollAction extends GameAction {
  const RollAction(super.seat);

  @override
  Map<String, Object?> toJson() => {'type': 'roll', 'seat': seat};
}

/// Move [piece] to progress [to]. A piece can have both a forward move and a
/// backward capture for the same roll, so the target picks between them.
final class MoveAction extends GameAction {
  final int piece;
  final int to;

  const MoveAction(super.seat, {required this.piece, required this.to});

  @override
  Map<String, Object?> toJson() => {'type': 'move', 'seat': seat, 'piece': piece, 'to': to};
}

final class PassAction extends GameAction {
  const PassAction(super.seat);

  @override
  Map<String, Object?> toJson() => {'type': 'pass', 'seat': seat};
}

final class IllegalActionException implements Exception {
  final String message;

  const IllegalActionException(this.message);

  @override
  String toString() => 'IllegalActionException: $message';
}
