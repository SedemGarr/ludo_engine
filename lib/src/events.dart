import 'moves.dart';

/// What happened, in order. The UI plays these back as animations and
/// sounds; the server stores the latest batch for clients to replay.
sealed class GameEvent {
  const GameEvent();

  Map<String, Object?> toJson();

  factory GameEvent.fromJson(Map<String, Object?> json) {
    int i(String key) => json[key] as int;
    return switch (json['type']) {
      'rolled' => Rolled(
        seat: i('seat'),
        value: i('value'),
        assisted: json['assisted'] as bool? ?? false,
      ),
      'noMoves' => NoMoves(seat: i('seat')),
      'forfeited' => Forfeited(seat: i('seat')),
      'moved' => Moved(
        seat: i('seat'),
        piece: i('piece'),
        from: i('from'),
        to: i('to'),
        hops: List<int>.unmodifiable(json['hops'] as List<Object?>? ?? const []),
        backward: json['backward'] as bool? ?? false,
      ),
      'captured' => Captured(by: i('by'), victim: PieceRef(i('seat'), i('piece')), from: i('from')),
      'reachedHome' => ReachedHome(seat: i('seat'), piece: i('piece')),
      'playerFinished' => PlayerFinished(seat: i('seat'), place: i('place')),
      'passed' => Passed(seat: i('seat')),
      'turnChanged' => TurnChanged(seat: i('seat'), extraTurn: json['extraTurn'] as bool? ?? false),
      'gameEnded' => GameEnded(
        finishOrder: List<int>.unmodifiable(json['finishOrder'] as List<Object?>),
      ),
      final type => throw FormatException('Unknown event type: $type'),
    };
  }
}

final class Rolled extends GameEvent {
  final int seat;
  final int value;
  final bool assisted;

  const Rolled({required this.seat, required this.value, this.assisted = false});

  @override
  Map<String, Object?> toJson() => {
    'type': 'rolled',
    'seat': seat,
    'value': value,
    'assisted': assisted,
  };
}

final class NoMoves extends GameEvent {
  final int seat;

  const NoMoves({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'noMoves', 'seat': seat};
}

/// Third six in a row, with the forfeit rule on.
final class Forfeited extends GameEvent {
  final int seat;

  const Forfeited({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'forfeited', 'seat': seat};
}

final class Moved extends GameEvent {
  final int seat;
  final int piece;
  final int from;
  final int to;

  /// Grid cells visited one step at a time, for hop animations.
  final List<int> hops;
  final bool backward;

  const Moved({
    required this.seat,
    required this.piece,
    required this.from,
    required this.to,
    required this.hops,
    this.backward = false,
  });

  @override
  Map<String, Object?> toJson() => {
    'type': 'moved',
    'seat': seat,
    'piece': piece,
    'from': from,
    'to': to,
    'hops': hops,
    'backward': backward,
  };
}

final class Captured extends GameEvent {
  final int by;
  final PieceRef victim;

  /// The victim's progress before going back to base.
  final int from;

  const Captured({required this.by, required this.victim, required this.from});

  @override
  Map<String, Object?> toJson() => {
    'type': 'captured',
    'by': by,
    'seat': victim.seat,
    'piece': victim.piece,
    'from': from,
  };
}

final class ReachedHome extends GameEvent {
  final int seat;
  final int piece;

  const ReachedHome({required this.seat, required this.piece});

  @override
  Map<String, Object?> toJson() => {'type': 'reachedHome', 'seat': seat, 'piece': piece};
}

final class PlayerFinished extends GameEvent {
  final int seat;

  /// 1 for first.
  final int place;

  const PlayerFinished({required this.seat, required this.place});

  @override
  Map<String, Object?> toJson() => {'type': 'playerFinished', 'seat': seat, 'place': place};
}

final class Passed extends GameEvent {
  final int seat;

  const Passed({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'passed', 'seat': seat};
}

final class TurnChanged extends GameEvent {
  final int seat;

  /// The same player goes again (a six, or a house rule).
  final bool extraTurn;

  const TurnChanged({required this.seat, this.extraTurn = false});

  @override
  Map<String, Object?> toJson() => {'type': 'turnChanged', 'seat': seat, 'extraTurn': extraTurn};
}

final class GameEnded extends GameEvent {
  final List<int> finishOrder;

  const GameEnded({required this.finishOrder});

  @override
  Map<String, Object?> toJson() => {'type': 'gameEnded', 'finishOrder': finishOrder};
}
