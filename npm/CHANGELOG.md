# Changelog

Minor versions match the [ludo_engine](https://pub.dev/packages/ludo_engine) Dart package: 0.4.x of either plays by the same rules.

## 0.7.0

- As ludo_engine 0.7.0: a side kick that would slide the piece backwards can be declined, a piece that kicks on its way out of base is benched for the rest of the rolls in hand. The computer weighs labourers, extra rolls, side kicks, home kicks and walls; `plan` judges the board the whole hand leaves and plays out opponents' next rolls; the casual pick leans more to the better moves (`pickCasually`, `casualPower`).

## 0.6.0

- As ludo_engine 0.6.0: `plan` plays the whole hand, and `hardcoreAi` computer players use it. `shape`, the planning weights `risk`, `farDanger`, `options`, `block`, `homeBlock`, `runner` and `spreader`, and `PlanOptions` are new.
- A piece that kicks on its way out of base isn't benched.

## 0.5.0

- As ludo_engine 0.5.0: a piece that kicks can't spend the rolls still in hand on itself. `GameState.benched` holds those pieces and rolls, and is absent when empty.

## 0.4.1

- First release: the rules and computer players of ludo_engine 0.4.1, in TypeScript.
