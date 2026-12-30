## 0.9.1

- **Fix:** `catchUpAssist` could hold up a game for ever. With `bankSixes` and `threeSixesForfeit` off, a player with nothing in play and their start blocked was given sixes they couldn't use, each earning another. The six now comes only when it can bring a piece out; otherwise the die decides.
- **Fix:** `SeededRng` gives the same numbers compiled to JavaScript as it does everywhere else. Before, a seeded game on the web was a different game. CI runs the tests both ways.
- **Change:** every `fromJson` throws a `FormatException` for malformed input, where most threw a `TypeError`. `GameState.fromJson` and `Seat.fromJson` also refuse what can't be played (a colour, piece, die or turn out of range) and states saved by a newer version of the format. `AiWeights.fromJson` ignores values that aren't numbers.
- **Fix:** `GameState.seats` can't be changed in place after an action or a load, as it already couldn't in a new game.
- **New:** `Progress.isValid`.
- The tests play random mixes of house rules. Fixtures have a new `teams_catch_up` set; the others are unchanged.

## 0.9.0

- **New:** two against two, `RuleSet.teams`, off by default and for four players. Partners sit opposite each other. They can't kick each other, share squares, and go through each other's walls (two pieces of different partners don't make one). A player with every piece home moves their partner's with their rolls: moves still come from `actor`, and `movingSeat` says whose pieces they move. The first pair to bring all eight home wins and ends the game.
- **New:** `movingSeat`, `partnerOf`, `sameSide`, `winners` and `placeOf` on a game state. `winners` and `placeOf` work for every game; use them rather than the first of `finishOrder`.
- With `teams`, `finishOrder` stays empty until the end, `Moved` and `Captured` name the seat whose piece moved, and kicks count for the player who rolled.
- The computer never aims at a partner, or counts them as a danger.
- Fixtures regenerated, with three `teams` sets. Games without teams play as before.

## 0.8.0

- **Change:** a wall stops its own player too. Their other pieces can land on it, to join it, but not pass it, forwards, backwards or in the home column. `RuleSet.wallsStopOwn`, **on by default**; it does nothing with `stacking` off. States saved before 0.8 carry on without it.
- **Change:** the computer counts those walls when it judges who could kick a piece.
- Fixtures regenerated, with an `own_walls_open` set for playing without the new rule.

## 0.7.0

- **Change:** a side kick that would slide the piece backwards is now a choice. `legalMoves` also offers the same move without the slide: it stops at `LegalMove.landing` and kicks only what stands there. Side kicks that gain ground are unchanged.
- **Change:** a piece that kicks on its way out of base is benched like any other kicker (0.6.0 let it move on): the other rolls in hand go to other pieces.
- **Change:** the computer understands the house rules it plays by. `AiPlayer.threats` counts side kicks, home kicks and walls in the way; `AiWeights.labour` values making a labourer of someone, `lastPiece` guards your own last piece, and `extraTurn` values a move that earns another roll.
- **Change:** `AiPlayer.plan` judges where the whole hand leaves the board, not squares only passed through, and plays out every opponent's next roll (`AiWeights.foresight`). One such player against three of 0.6's wins 28.0% of games by Ghana rules and 29.6% by the usual ones (2500 games each, an even share is 25%). `risk` is now off by default; `exposed` is for a cautious style.
- **Change:** a vicious player with `hardcoreAi` weighs its kicks rather than always taking one.
- **Change:** the casual pick leans more to the better moves (`AiWeights.casualPower`, 2; 1 is as before). One against three of 0.6's wins 34% by Ghana rules. `AiPlayer.pickCasually` is public.
- `tool/arena.dart` plays one set of weights against another on every core.
- Fixtures regenerated.

## 0.6.0

- **New:** `AiPlayer.plan` plays the whole hand. It tries every order and piece for the rolls in hand and plays the first move of the best plan, so it holds a kick back for its last roll rather than lose a roll to it. Each move is scored as `AiPlayer.score` scores it, and the plan adds what that can't see (`AiPlayer.shape`): walls that hold opponents up, a wall across an opponent's way home, and the extra risk to a piece far along. Between equal plans it moves the piece furthest along. `personality`, `target` and `allow` let a caller give it its own style.
- **Change:** with `hardcoreAi`, computer players plan (above). Against the one-move AI over thousands of seeded games it wins 58% of two-player games and 31% of four-player games (an even share is 25%) with sixes kept, and breaks even with one six at a time. Ordinary computer players are unchanged.
- **New:** `AiWeights.risk`, `block` and `homeBlock` for planning, and `runner` (push one piece home) and `spreader` (bring everyone out), off by default, for players with a style.
- **New:** planning weighs danger by its odds: with `bankSixes`, an opponent 7 to 12 cells behind (a six and then the rest) counts a sixth as much as one within six in `risk`, and `AiWeights.farDanger` (off by default; it measured worse) can add more. With `exactRollHome`, `AiWeights.options` rewards keeping die values usable, so the endgame doesn't wait on one number.
- A piece that kicks on its way out of base, on its own start square, isn't benched: it can spend the other rolls in hand.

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
