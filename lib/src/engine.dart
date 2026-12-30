import 'actions.dart';
import 'events.dart';
import 'geometry.dart';
import 'moves.dart';
import 'rng.dart';
import 'rules.dart';
import 'state.dart';

/// What [Engine.apply] returns: the next state and what led to it.
final class StepResult {
  /// The state after the action.
  final GameState state;

  /// What happened, in order. Play these back to animate the turn.
  final List<GameEvent> events;

  /// A result of [state] reached through [events].
  const StepResult(this.state, this.events);
}

/// The rules. Every method is a pure function of its arguments: states are
/// never changed in place, and the same state, action and dice always give
/// the same result.
abstract final class Engine {
  /// A fresh game. Seats are put in turn order (by colour).
  static GameState newGame({required RuleSet rules, required List<Seat> seats, int firstTurn = 0}) {
    if (seats.length < 2 || seats.length > BoardGeometry.colours) {
      throw ArgumentError.value(seats.length, 'seats', 'needs 2 to 4 players');
    }
    final colours = seats.map((s) => s.colour).toSet();
    if (colours.length != seats.length || colours.any((c) => c < 0 || c >= BoardGeometry.colours)) {
      throw ArgumentError.value(seats, 'seats', 'colours must be distinct, 0–3');
    }
    if (rules.teams && seats.length != 4) {
      throw ArgumentError.value(seats.length, 'seats', 'two against two needs 4 players');
    }
    final ordered = [...seats]..sort((a, b) => a.colour.compareTo(b.colour));
    return GameState(
      rules: rules,
      seats: List.unmodifiable(ordered),
      turn: firstTurn % ordered.length,
    );
  }

  /// A seat whose player left is played by the computer from now on.
  static GameState aiTakeover(
    GameState state,
    int seat, {
    Personality personality = Personality.averageJoe,
  }) => state.replaceSeat(
    seat,
    state.seats[seat].copyWith(
      isAi: true,
      personality: personality,
      reputation: personality.baseline,
    ),
  );

  /// Moves the current player could make with any of the rolls they hold.
  static List<LegalMove> currentMoves(GameState state) =>
      state.phase == Phase.move ? _movesWith(state, state.dice) : const [];

  /// The moves with any of [dice], leaving out a benched piece's (see
  /// [GameState.benched]) with a roll it held when it kicked.
  static List<LegalMove> _movesWith(GameState state, List<int> dice) => [
    for (final roll in {...dice})
      for (final m in legalMoves(state, roll))
        if (_free(state, dice, m)) m,
  ];

  static bool _free(GameState state, List<int> dice, LegalMove m) {
    if (state.mover != null) return true;
    final held = state.benched[m.piece];
    if (held == null) return true;
    int count(List<int> rolls) => rolls.where((r) => r == m.roll).length;
    return count(dice) > count(held);
  }

  /// [benched] after [piece] spends [roll]: a roll a benched piece held is
  /// gone, so it isn't held any more.
  static Map<int, List<int>> _spend(Map<int, List<int>> benched, int piece, int roll) {
    final out = <int, List<int>>{};
    for (final e in benched.entries) {
      final rolls = [...e.value];
      if (e.key != piece) rolls.remove(roll);
      if (rolls.isNotEmpty) out[e.key] = List.unmodifiable(rolls);
    }
    return out;
  }

  /// Plays [action] on [state] and returns the next state with the events
  /// that describe it. [rng] supplies the die for a roll.
  ///
  /// Throws [IllegalActionException] if the game is over, the action is out
  /// of turn or phase, or the move isn't legal. The state's [GameState.seq]
  /// goes up by one with every action.
  static StepResult apply(GameState state, GameAction action, LudoRng rng) {
    if (state.isOver) throw const IllegalActionException('The game is over');
    // Rolls come from the seat whose turn it is; moves from whoever uses
    // the die, which with a labourer's roll is their boss.
    if (action.seat != state.actor) {
      throw IllegalActionException('Seat ${action.seat} acted when seat ${state.actor} should');
    }
    final events = <GameEvent>[];
    final next = switch (action) {
      RollAction() => _roll(state, rng, events),
      MoveAction() => _move(state, action, events),
      PassAction() => _pass(state, events),
    };
    return StepResult(next.copyWith(seq: state.seq + 1), events);
  }

  static GameState _roll(GameState state, LudoRng rng, List<GameEvent> events) {
    if (state.phase != Phase.roll) {
      throw const IllegalActionException('Move or pass before rolling again');
    }
    final rules = state.rules;
    final seat = state.current;
    final boss = rules.labourers ? state.labour[state.turn] : null;
    final moving = state.seats[state.movingSeat];
    // A labourer has to earn their own six: no catch-up help. Nor is there any
    // for a player whose start is blocked: a six they can't use would earn
    // another, for ever.
    final assisted =
        (rules.startAssist && seat.stats.rolls == 0) ||
        (rules.catchUpAssist &&
            boss == null &&
            state.bank.isEmpty &&
            !moving.hasPiecesInPlay &&
            moving.pieces.contains(Progress.base) &&
            legalMoves(state, 6).isNotEmpty);
    final value = assisted ? 6 : rng.nextInt(6) + 1;
    final sixes = value == 6 ? state.consecutiveSixes + 1 : 0;

    var next = state
        .replaceSeat(
          state.turn,
          seat.copyWith(
            stats: seat.stats.copyWith(
              rolls: seat.stats.rolls + 1,
              sixes: seat.stats.sixes + (value == 6 ? 1 : 0),
            ),
          ),
        )
        .copyWith(consecutiveSixes: sixes);
    events.add(Rolled(seat: state.turn, value: value, assisted: assisted));

    if (rules.threeSixesForfeit && sixes >= 3) {
      events.add(Forfeited(seat: state.turn));
      return _endTurn(next, events, extra: false);
    }
    // [boss] is null with rolls in hand: a labourer's first six frees them.
    if (boss != null) {
      if (value == 6) {
        // Free, and the six is theirs to use.
        next = next.copyWith(labour: Map.unmodifiable({...next.labour}..remove(state.turn)));
        events.add(LabourEnded(labourer: state.turn, boss: boss));
      } else {
        events.add(LabourRoll(labourer: state.turn, boss: boss, value: value));
        final working = next.copyWith(mover: () => boss);
        if (legalMoves(working, value).isEmpty) {
          events.add(NoMoves(seat: boss));
          return _endTurn(next, events, extra: false);
        }
        return working.copyWith(phase: Phase.move, die: () => value);
      }
    }
    if (rules.bankSixes && value == 6) {
      events.add(RollAgain(seat: state.turn));
      return next.copyWith(bank: List.unmodifiable([...state.bank, value]));
    }
    if (_movesWith(next, [...state.bank, value]).isEmpty) {
      events.add(NoMoves(seat: state.turn));
      return _endTurn(next, events, extra: value == 6);
    }
    next = next.copyWith(phase: Phase.move, die: () => value);
    return next;
  }

  static GameState _move(GameState state, MoveAction action, List<GameEvent> events) {
    if (state.phase != Phase.move) {
      throw const IllegalActionException('Roll before moving');
    }
    final options = currentMoves(state);
    final chosen = options
        .where(
          (m) =>
              m.piece == action.piece &&
              m.to == action.to &&
              (action.roll == null || m.roll == action.roll),
        )
        .firstOrNull;
    if (chosen == null) {
      throw IllegalActionException(
        'Piece ${action.piece} cannot move to ${action.to} with ${action.roll ?? state.dice}',
      );
    }

    final player = state.actor;
    // Whose piece moves: a partner's, once the player's own are home.
    final seatIndex = state.movingSeat;
    final seat = state.seats[seatIndex];
    final labouring = state.mover != null;
    final kicks = chosen.captures.length;
    final pieces = [...seat.pieces]..[chosen.piece] = chosen.to;
    final reachedHome = chosen.reachesHome;

    var next = state.replaceSeat(
      seatIndex,
      seat.copyWith(
        pieces: List.unmodifiable(pieces),
        stats: seat.stats.copyWith(piecesHome: seat.stats.piecesHome + (reachedHome ? 1 : 0)),
      ),
    );
    if (kicks > 0) {
      final kicker = next.seats[player];
      next = next.replaceSeat(
        player,
        kicker.copyWith(
          reputation: kicker.reputation - kicks,
          stats: kicker.stats.copyWith(kicks: kicker.stats.kicks + kicks),
        ),
      );
    }
    final left = [...state.dice]..remove(chosen.roll);
    if (!labouring) {
      final benched = _spend(state.benched, chosen.piece, chosen.roll);
      // The kicker sits out the rest of the rolls in hand, even one that
      // kicked on its way out of base.
      if (chosen.isCapture && left.isNotEmpty) {
        benched[chosen.piece] = List.unmodifiable(left);
      }
      // The rest of the hand is for the partner's pieces now.
      if (next.movingSeat != seatIndex) benched.clear();
      next = next.copyWith(benched: Map.unmodifiable(benched));
    }
    // Passed up for good, rather than left for a roll still in hand.
    if (!chosen.isCapture &&
        options.any((m) => m.isCapture) &&
        !_movesWith(next, left).any((m) => m.isCapture)) {
      next = next.replaceSeat(player, _missedKick(next.seats[player]));
    }
    events.add(
      Moved(
        seat: seatIndex,
        piece: chosen.piece,
        from: chosen.from,
        to: chosen.to,
        hops: [
          ...BoardGeometry.hops(
            seat.colour,
            chosen.from,
            chosen.landing,
            backward: chosen.isBackward,
          ),
          // A side kick slides across the arm onto the kicked piece's cell.
          if (chosen.sideKicks.isNotEmpty) BoardGeometry.cellOf(seat.colour, chosen.to),
        ],
        backward: chosen.isBackward,
        roll: state.rules.bankSixes ? chosen.roll : null,
      ),
    );

    for (final victim in chosen.captures) {
      final victimSeat = next.seats[victim.seat];
      final from = victimSeat.pieces[victim.piece];
      final victimPieces = [...victimSeat.pieces]..[victim.piece] = Progress.base;
      next = next.replaceSeat(
        victim.seat,
        victimSeat.copyWith(
          pieces: List.unmodifiable(victimPieces),
          // A kicked computer player gets a little meaner.
          reputation: victimSeat.reputation - (next.rules.adaptiveAi && victimSeat.isAi ? 1 : 0),
          stats: victimSeat.stats.copyWith(kicked: victimSeat.stats.kicked + 1),
        ),
      );
      events.add(
        Captured(
          by: seatIndex,
          victim: victim,
          from: from,
          side: chosen.sideKicks.contains(victim),
        ),
      );
    }

    // Kicked out of play entirely: they work for the kicker now.
    if (next.rules.labourers && chosen.isCapture) {
      final labour = {...next.labour};
      for (final victimSeat in {for (final v in chosen.captures) v.seat}) {
        final victim = next.seats[victimSeat];
        if (victim.hasPiecesInPlay || victim.hasFinished || labour.containsKey(victimSeat)) {
          continue;
        }
        labour[victimSeat] = player;
        events.add(LabourStarted(labourer: victimSeat, boss: player));
      }
      next = next.copyWith(labour: Map.unmodifiable(labour));
    }

    if (reachedHome) {
      events.add(ReachedHome(seat: seatIndex, piece: chosen.piece));
    }
    if (next.rules.teams && next.seats[seatIndex].hasFinished) {
      events.add(
        PlayerFinished(seat: seatIndex, place: next.seats.where((s) => s.hasFinished).length),
      );
    } else if (next.seats[seatIndex].hasFinished && !next.finishOrder.contains(seatIndex)) {
      next = next.copyWith(finishOrder: List.unmodifiable([...next.finishOrder, seatIndex]));
      events.add(PlayerFinished(seat: seatIndex, place: next.finishOrder.length));
    }

    final ended = _endIfOver(next, events);
    if (ended != null) return ended;

    final rules = next.rules;
    // A labourer's roll never earns their boss another go.
    final extra =
        !labouring &&
        ((chosen.roll == 6 && !rules.bankSixes) ||
            (rules.extraTurnOnCapture && chosen.isCapture) ||
            (rules.extraTurnOnHome && reachedHome));

    if (left.isEmpty || next.finishOrder.contains(player)) {
      return _endTurn(next, events, extra: extra);
    }
    if (extra) {
      events.add(RollAgain(seat: state.turn));
      return next.copyWith(phase: Phase.roll, die: () => null, bank: List.unmodifiable(left));
    }
    next = next.copyWith(die: () => left.last, bank: List.unmodifiable(left.take(left.length - 1)));
    if (currentMoves(next).isEmpty) {
      events.add(NoMoves(seat: player));
      return _endTurn(next, events, extra: false);
    }
    return next;
  }

  static Seat _missedKick(Seat seat) => seat.copyWith(
    reputation: seat.reputation + 1,
    stats: seat.stats.copyWith(missedKicks: seat.stats.missedKicks + 1),
  );

  static GameState _pass(GameState state, List<GameEvent> events) {
    if (state.phase != Phase.move) {
      throw const IllegalActionException('Nothing to pass: roll first');
    }
    var next = state;
    if (currentMoves(state).any((m) => m.isCapture)) {
      next = state.replaceSeat(state.actor, _missedKick(state.current));
    }
    events.add(Passed(seat: state.actor));
    return _endTurn(
      next,
      events,
      extra: !state.rules.bankSixes && state.die == 6 && state.mover == null,
    );
  }

  static GameState _endTurn(GameState state, List<GameEvent> events, {required bool extra}) {
    var cleared = state.copyWith(
      phase: Phase.roll,
      die: () => null,
      bank: const [],
      mover: () => null,
      benched: const {},
    );
    // Nobody works for someone who's finished, and the finished don't work.
    // Freed in seat order, as the TypeScript port (whose object keys can't
    // keep insertion order) does.
    final freed = [
      for (final e in state.labour.entries)
        if (state.finishOrder.contains(e.value) || state.finishOrder.contains(e.key)) e,
    ]..sort((a, b) => a.key.compareTo(b.key));
    if (freed.isNotEmpty) {
      final labour = {...state.labour};
      for (final e in freed) {
        labour.remove(e.key);
        events.add(LabourEnded(labourer: e.key, boss: e.value));
      }
      cleared = cleared.copyWith(labour: Map.unmodifiable(labour));
    }
    if (extra && !state.finishOrder.contains(state.turn)) {
      events.add(TurnChanged(seat: state.turn, extraTurn: true));
      return cleared;
    }
    final count = state.seats.length;
    var next = state.turn;
    for (var i = 1; i <= count; i++) {
      final candidate = (state.turn + i) % count;
      if (!state.finishOrder.contains(candidate)) {
        next = candidate;
        break;
      }
    }
    events.add(TurnChanged(seat: next));
    return cleared.copyWith(turn: next, consecutiveSixes: 0);
  }

  /// Ends the game when one player is left, or (with the house rule) when no
  /// humans are left playing. The rest are ranked by how far they got.
  /// With [RuleSet.teams] it ends when a pair is home.
  static GameState? _endIfOver(GameState state, List<GameEvent> events) {
    final active = state.activeSeats.toList();
    bool won(int seat) =>
        state.seats[seat].hasFinished && state.seats[state.partnerOf(seat)!].hasFinished;
    if (state.rules.teams) {
      if (!active.any(won)) return null;
    } else {
      final hadHumans = state.seats.any((s) => !s.isAi);
      final humansLeft = active.any((i) => !state.seats[i].isAi);
      final over =
          active.length <= 1 || (state.rules.endWhenHumansDone && hadHumans && !humansLeft);
      if (!over) return null;
    }

    final remaining = [...active]
      ..sort((a, b) {
        if (state.rules.teams && won(a) != won(b)) return won(a) ? -1 : 1;
        final byProgress = state.seats[b].totalProgress.compareTo(state.seats[a].totalProgress);
        return byProgress != 0 ? byProgress : a.compareTo(b);
      });
    final finishOrder = List<int>.unmodifiable([...state.finishOrder, ...remaining]);
    events.add(GameEnded(finishOrder: finishOrder));
    return state.copyWith(
      phase: Phase.ended,
      die: () => null,
      bank: const [],
      benched: const {},
      finishOrder: finishOrder,
    );
  }
}
