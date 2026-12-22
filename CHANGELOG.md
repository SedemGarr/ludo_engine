## 0.5.0

- **Change:** a piece that kicks can't spend the rolls still in hand on itself. Rolled a 6 and a 2, moved six to kick, and the 2 goes to another piece or is lost; to use both on one piece, walk past instead. Rolls made after the kick, such as the next roll when sixes are moved one at a time, are its to use. `GameState.benched` maps each such piece to the rolls it can't use; it's written to JSON only when set, and older states play on without it.

## 0.4.1

- `Seat.look`: an optional avatar code as text, beside `avatar`. Written to JSON only when set; older readers ignore it.
- `Seat.fromJson` reads an `avatar` stored as a whole double, as JSON from JavaScript can give.

## 0.4.0

- **Change:** stacked pieces are a wall. With `stacking` on, two or more pieces of a colour on a cell can't be landed on, passed or kicked by anyone else, forwards, backwards, from across the arm, in a home stretch or out of base. Your own pieces go through. `stacking` is now **on by default**.
- **New:** `RuleSet.bankSixes`, **on by default**. A six is kept and the die rolled again before anything moves; the rolls are then spent in any order on any pieces. `GameState.bank` holds the rolls made before `die`, and `GameState.dice` lists them all. `LegalMove.roll` and the optional `MoveAction.roll` say which one a move spends. A new event, `RollAgain`, marks a roll added to those in hand, and `Moved.roll` the one a move spent. States saved before 0.4 carry on without the rule.
- **Change:** a backward capture two or more cells behind its own start lands at the end of the lap again, with the home stretch ahead, undoing a 0.2.0 change. One cell behind is past the turn, so that piece still goes all the way round.
- **Change:** a capture still open to another roll in hand isn't counted as missed.
- `AiWeights.wall`: the computer likes making walls.
- Fixtures regenerated, with a `one_by_one` set for playing without the new rules.

## 0.3.0

- **Change:** a side kick now slides the kicker across the arm onto the kicked piece's cell. `LegalMove.to` and `Moved.to` are where it ends up; the new `LegalMove.landing` is where the roll took it, and `Moved.hops` ends with the slide. In its own arm, kicking from its start lane over to the end of its lap is a shortcut home; kicking from the end of its lap over to its start lane isn't allowed.
- **Fix:** labourers freed together are freed in seat order, matching the TypeScript port.
- Ghana fixtures regenerated.

## 0.2.0

- **Fix:** a backward capture across a piece's own start no longer wraps to the end of its lap. Progress now counts down past `Progress.behindStart` to `Progress.furthestBehind`, and the piece has to go all the way round again. Before, a piece one step out could kick backward and skip almost a whole lap.
- **Fix:** pieces in their home stretch can no longer move backward out of it onto the ring to capture.
- **Fix:** an own piece blocks a move by the cell it stands on, so a piece behind its start and one near the end of its lap can't share a cell.
- **New:** three Ghanaian house rules in `RuleSet`, all off by default:
  - `sideKicks`: landing on a ring cell also kicks the opponent straight across the arm, unless a piece stands on the cell between. `Captured.side` marks these.
  - `homeKicks`: an exact roll can turn into an opponent's home stretch to kick a piece there. The raider stands at `Progress.raid(entry, depth)`, walks back out the way it came, and can be kicked by the owner.
  - `labourers`: kick an opponent's last piece in play and they work for you. Their rolls are yours to move with until they throw a six, which they keep. A boss can have several labourers; labour ends when either side finishes. New events `LabourStarted`, `LabourRoll` and `LabourEnded`.
- `GameState.labour`, `GameState.mover` and `GameState.actor`: moves and passes come from `actor`, rolls from `turn`. JSON writes the new keys only when they're in use.
- `BoardGeometry.resolveBackward` is deprecated; it now returns its argument.
- Fixtures regenerated.

## 0.1.0

- First release: the rules engine and computer players behind Simple Ludo.
- `Engine` plays turns as pure functions from a `GameState` and a `GameAction` to the next state and its `GameEvent`s.
- Twelve house rules in `RuleSet`.
- `AiPlayer` with pacifist, average and vicious personalities, adaptive reputations and tunable integer `AiWeights`.
- `SeededRng` for reproducible games, and JSON for every state, action and event.
