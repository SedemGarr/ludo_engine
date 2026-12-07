## Unreleased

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
