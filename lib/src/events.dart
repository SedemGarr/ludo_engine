import 'json.dart';
import 'moves.dart';

/// What happened, in order. The UI plays these back as animations and
/// sounds; the server stores the latest batch for clients to replay.
sealed class GameEvent {
  /// An event.
  const GameEvent();

  /// This event as JSON, for sending to players.
  Map<String, Object?> toJson();

  /// Reads an event written by [toJson].
  ///
  /// Throws a [FormatException] for an unknown `type`, or a field that's
  /// missing or of the wrong kind.
  factory GameEvent.fromJson(Map<String, Object?> json) {
    int i(String key) => readInt(json, key);
    return switch (json['type']) {
      'rolled' => Rolled(
        seat: i('seat'),
        value: i('value'),
        assisted: readBool(json, 'assisted', or: false),
      ),
      'rollAgain' => RollAgain(seat: i('seat')),
      'noMoves' => NoMoves(seat: i('seat')),
      'forfeited' => Forfeited(seat: i('seat')),
      'moved' => Moved(
        seat: i('seat'),
        piece: i('piece'),
        from: i('from'),
        to: i('to'),
        hops: readInts(json, 'hops'),
        backward: readBool(json, 'backward', or: false),
        roll: readIntOrNull(json, 'roll'),
      ),
      'captured' => Captured(
        by: i('by'),
        victim: PieceRef(i('seat'), i('piece')),
        from: i('from'),
        side: readBool(json, 'side', or: false),
      ),
      'labourStarted' => LabourStarted(labourer: i('labourer'), boss: i('boss')),
      'labourRoll' => LabourRoll(labourer: i('labourer'), boss: i('boss'), value: i('value')),
      'labourEnded' => LabourEnded(labourer: i('labourer'), boss: i('boss')),
      'reachedHome' => ReachedHome(seat: i('seat'), piece: i('piece')),
      'playerFinished' => PlayerFinished(seat: i('seat'), place: i('place')),
      'passed' => Passed(seat: i('seat')),
      'turnChanged' => TurnChanged(
        seat: i('seat'),
        extraTurn: readBool(json, 'extraTurn', or: false),
      ),
      'gameEnded' => GameEnded(finishOrder: asInts(json['finishOrder'], 'finishOrder')),
      final type => throw FormatException('Unknown event type: $type'),
    };
  }
}

/// A player rolled the die.
final class Rolled extends GameEvent {
  /// Who rolled.
  final int seat;

  /// The number rolled, 1 to 6.
  final int value;

  /// A house rule made it a six ([RuleSet.startAssist] or
  /// [RuleSet.catchUpAssist]), rather than the dice.
  final bool assisted;

  /// [seat] rolled [value].
  const Rolled({required this.seat, required this.value, this.assisted = false});

  @override
  Map<String, Object?> toJson() => {
    'type': 'rolled',
    'seat': seat,
    'value': value,
    'assisted': assisted,
  };
}

/// The player keeps the rolls in hand and rolls again, before spending them:
/// after a six with [RuleSet.bankSixes], or an extra turn earned with rolls
/// still to spend.
final class RollAgain extends GameEvent {
  /// Who rolls.
  final int seat;

  /// [seat] rolls again.
  const RollAgain({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'rollAgain', 'seat': seat};
}

/// The rolls in hand allow no move, so the turn passes on.
final class NoMoves extends GameEvent {
  /// Who rolled.
  final int seat;

  /// [seat] can't move.
  const NoMoves({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'noMoves', 'seat': seat};
}

/// Third six in a row, with the forfeit rule on.
final class Forfeited extends GameEvent {
  /// Who rolled.
  final int seat;

  /// [seat] loses the turn.
  const Forfeited({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'forfeited', 'seat': seat};
}

/// A piece moved.
final class Moved extends GameEvent {
  /// Whose piece.
  final int seat;

  /// Which piece, 0 to 3.
  final int piece;

  /// Its progress before ([Progress.base] when leaving base).
  final int from;

  /// Its progress after.
  final int to;

  /// Grid cells visited one step at a time, for hop animations.
  final List<int> hops;

  /// It moved backward, to capture.
  final bool backward;

  /// The roll it spent, with [RuleSet.bankSixes]; otherwise null, as there is
  /// only one to spend.
  final int? roll;

  /// [seat]'s [piece] moved from [from] to [to] through [hops].
  const Moved({
    required this.seat,
    required this.piece,
    required this.from,
    required this.to,
    required this.hops,
    this.backward = false,
    this.roll,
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
    if (roll != null) 'roll': roll,
  };
}

/// A piece was sent back to base. Follows the [Moved] that caused it.
final class Captured extends GameEvent {
  /// Who captured it.
  final int by;

  /// The piece sent back.
  final PieceRef victim;

  /// The victim's progress before going back to base.
  final int from;

  /// Kicked from across the arm ([RuleSet.sideKicks]).
  final bool side;

  /// [by] sent [victim], which was at [from], back to base.
  const Captured({required this.by, required this.victim, required this.from, this.side = false});

  @override
  Map<String, Object?> toJson() => {
    'type': 'captured',
    'by': by,
    'seat': victim.seat,
    'piece': victim.piece,
    'from': from,
    'side': side,
  };
}

/// [RuleSet.labourers]: [labourer] lost their last piece in play to [boss]
/// and works for them until they roll a six.
final class LabourStarted extends GameEvent {
  /// Who works.
  final int labourer;

  /// Who they work for.
  final int boss;

  /// [labourer] now works for [boss].
  const LabourStarted({required this.labourer, required this.boss});

  @override
  Map<String, Object?> toJson() => {'type': 'labourStarted', 'labourer': labourer, 'boss': boss};
}

/// A labourer's roll goes to their boss, who moves with it next. Follows the
/// [Rolled].
final class LabourRoll extends GameEvent {
  /// Who rolled.
  final int labourer;

  /// Who gets the roll.
  final int boss;

  /// The number rolled.
  final int value;

  /// [labourer] rolled [value] for [boss].
  const LabourRoll({required this.labourer, required this.boss, required this.value});

  @override
  Map<String, Object?> toJson() => {
    'type': 'labourRoll',
    'labourer': labourer,
    'boss': boss,
    'value': value,
  };
}

/// A labourer is free: they rolled a six, or their boss finished.
final class LabourEnded extends GameEvent {
  /// Who's free.
  final int labourer;

  /// Who they worked for.
  final int boss;

  /// [labourer] no longer works for [boss].
  const LabourEnded({required this.labourer, required this.boss});

  @override
  Map<String, Object?> toJson() => {'type': 'labourEnded', 'labourer': labourer, 'boss': boss};
}

/// A piece reached home.
final class ReachedHome extends GameEvent {
  /// Whose piece.
  final int seat;

  /// Which piece, 0 to 3.
  final int piece;

  /// [seat]'s [piece] is home.
  const ReachedHome({required this.seat, required this.piece});

  @override
  Map<String, Object?> toJson() => {'type': 'reachedHome', 'seat': seat, 'piece': piece};
}

/// A player brought their last piece home.
final class PlayerFinished extends GameEvent {
  /// Who finished.
  final int seat;

  /// 1 for first.
  final int place;

  /// [seat] finished in [place].
  const PlayerFinished({required this.seat, required this.place});

  @override
  Map<String, Object?> toJson() => {'type': 'playerFinished', 'seat': seat, 'place': place};
}

/// A player chose not to move.
final class Passed extends GameEvent {
  /// Who passed.
  final int seat;

  /// [seat] passed.
  const Passed({required this.seat});

  @override
  Map<String, Object?> toJson() => {'type': 'passed', 'seat': seat};
}

/// It's now [seat]'s turn to roll.
final class TurnChanged extends GameEvent {
  /// Whose turn it is.
  final int seat;

  /// The same player goes again (a six, or a house rule).
  final bool extraTurn;

  /// The turn goes to [seat].
  const TurnChanged({required this.seat, this.extraTurn = false});

  @override
  Map<String, Object?> toJson() => {'type': 'turnChanged', 'seat': seat, 'extraTurn': extraTurn};
}

/// The game is over. Always the last event.
final class GameEnded extends GameEvent {
  /// Every seat, winner first.
  final List<int> finishOrder;

  /// The game ended in [finishOrder].
  const GameEnded({required this.finishOrder});

  @override
  Map<String, Object?> toJson() => {'type': 'gameEnded', 'finishOrder': finishOrder};
}
