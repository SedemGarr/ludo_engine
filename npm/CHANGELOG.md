# Changelog

Minor versions match the [ludo_engine](https://pub.dev/packages/ludo_engine) Dart package: 0.4.x of either plays by the same rules.

## 0.9.1

- **Fix:** `catchUpAssist` could hold up a game for ever. With `bankSixes` and `threeSixesForfeit` off, a player with nothing in play and their start blocked was given sixes they couldn't use, each earning another. The six now comes only when it can bring a piece out; otherwise the die decides.
- **Change:** `normalizeState` throws a `RangeError` for a state that can't be played (a colour, piece, die or turn out of range), or that a newer version of the format saved. `SCHEMA_VERSION` and `isValidProgress` are new.
- Fixtures have a new `teams_catch_up` set.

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

- As ludo_engine 0.7.0: a side kick that would slide the piece backwards can be declined, a piece that kicks on its way out of base is benched for the rest of the rolls in hand. The computer weighs labourers, extra rolls, side kicks, home kicks and walls; `plan` judges the board the whole hand leaves and plays out opponents' next rolls; the casual pick leans more to the better moves (`pickCasually`, `casualPower`).

## 0.6.0

- As ludo_engine 0.6.0: `plan` plays the whole hand, and `hardcoreAi` computer players use it. `shape`, the planning weights `risk`, `farDanger`, `options`, `block`, `homeBlock`, `runner` and `spreader`, and `PlanOptions` are new.
- A piece that kicks on its way out of base isn't benched.

## 0.5.0

- As ludo_engine 0.5.0: a piece that kicks can't spend the rolls still in hand on itself. `GameState.benched` holds those pieces and rolls, and is absent when empty.

## 0.4.1

- First release: the rules and computer players of ludo_engine 0.4.1, in TypeScript.
