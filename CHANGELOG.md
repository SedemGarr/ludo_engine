## 0.1.0

- First release: the rules engine and computer players behind Simple Ludo.
- `Engine` plays turns as pure functions from a `GameState` and a `GameAction` to the next state and its `GameEvent`s.
- Twelve house rules in `RuleSet`.
- `AiPlayer` with pacifist, average and vicious personalities, adaptive reputations and tunable integer `AiWeights`.
- `SeededRng` for reproducible games, and JSON for every state, action and event.
