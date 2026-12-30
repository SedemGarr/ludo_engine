import 'json.dart';

/// What a player asks to do. [seat] is checked against whose turn it is.
sealed class GameAction {
  /// Index into [GameState.seats] of the player acting.
  final int seat;

  /// An action by [seat].
  const GameAction(this.seat);

  /// This action as JSON, for sending to a server.
  Map<String, Object?> toJson();

  /// Reads an action written by [toJson].
  ///
  /// Throws a [FormatException] for an unknown `type`, or a field that's
  /// missing or isn't a whole number. Whether the action is legal is for
  /// [Engine.apply] to say.
  factory GameAction.fromJson(Map<String, Object?> json) {
    final seat = readInt(json, 'seat');
    return switch (json['type']) {
      'roll' => RollAction(seat),
      'move' => MoveAction(
        seat,
        piece: readInt(json, 'piece'),
        to: readInt(json, 'to'),
        roll: readIntOrNull(json, 'roll'),
      ),
      'pass' => PassAction(seat),
      final type => throw FormatException('Unknown action type: $type'),
    };
  }
}

/// Roll the die. Only allowed in [Phase.roll].
final class RollAction extends GameAction {
  /// [seat] rolls.
  const RollAction(super.seat);

  @override
  Map<String, Object?> toJson() => {'type': 'roll', 'seat': seat};
}

/// Move [piece] to progress [to]. A piece can have both a forward move and a
/// backward capture for the same roll, so the target picks between them.
final class MoveAction extends GameAction {
  /// Which of the seat's four pieces, 0 to 3.
  final int piece;

  /// The progress the piece ends on, as in [LegalMove.to].
  final int to;

  /// Which of the rolls in hand to spend, as in [LegalMove.roll]. Null spends
  /// the first one that makes the move.
  final int? roll;

  /// [seat] moves [piece] to [to].
  const MoveAction(super.seat, {required this.piece, required this.to, this.roll});

  @override
  Map<String, Object?> toJson() => {
    'type': 'move',
    'seat': seat,
    'piece': piece,
    'to': to,
    if (roll != null) 'roll': roll,
  };
}

/// Give up the rest of the turn, and any rolls not yet spent. Only allowed in [Phase.move], when a move
/// is possible but the player would rather not.
final class PassAction extends GameAction {
  /// [seat] passes.
  const PassAction(super.seat);

  @override
  Map<String, Object?> toJson() => {'type': 'pass', 'seat': seat};
}

/// Thrown by [Engine.apply] for an action out of turn, out of phase or
/// against the rules. The state is unchanged.
final class IllegalActionException implements Exception {
  /// What was wrong with the action.
  final String message;

  /// An illegal action, explained by [message].
  const IllegalActionException(this.message);

  @override
  String toString() => 'IllegalActionException: $message';
}
