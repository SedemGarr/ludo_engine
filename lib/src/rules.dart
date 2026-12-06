/// House rules, chosen by the host when the game is set up.
final class RuleSet {
  /// Start cells and the cell 8 steps after each are safe from capture.
  final bool safeSquares;

  /// A third six in a row ends the turn without a move.
  final bool threeSixesForfeit;

  /// Your own pieces may share a cell.
  final bool stacking;

  /// Reaching home needs the exact number. When off, overshooting lands home.
  final bool exactRollHome;

  /// A piece may move backwards, but only to capture.
  final bool backwardCaptures;

  /// Each player's first roll is a six.
  final bool startAssist;

  /// With no pieces in play, the next roll is a six.
  final bool catchUpAssist;

  /// Capturing a piece earns another roll.
  final bool extraTurnOnCapture;

  /// Bringing a piece home earns another roll.
  final bool extraTurnOnHome;

  /// Computer players' personalities shift with how the game treats them.
  final bool adaptiveAi;

  /// Computer players always take their best move instead of a weighted pick.
  final bool hardcoreAi;

  /// End the game once every human has finished, instead of letting the
  /// computer players play it out.
  final bool endWhenHumansDone;

  /// Ghanaian rule: landing on a cell kicks an opponent standing straight
  /// across the arm, in the lane running the other way, unless a piece
  /// stands on the cell between them.
  final bool sideKicks;

  /// Ghanaian rule: a piece isn't safe in its home stretch. A roll that
  /// would carry you past the stretch's entrance and land exactly on it lets
  /// you turn in and kick it. You then walk back out the way you came.
  final bool homeKicks;

  /// Ghanaian rule: kick an opponent's last piece in play and they work for
  /// you. Until they roll a six, every roll they make is yours to move with.
  final bool labourers;

  /// House rules. The defaults are the commonest way to play.
  const RuleSet({
    this.safeSquares = false,
    this.threeSixesForfeit = false,
    this.stacking = false,
    this.exactRollHome = true,
    this.backwardCaptures = true,
    this.startAssist = true,
    this.catchUpAssist = false,
    this.extraTurnOnCapture = false,
    this.extraTurnOnHome = false,
    this.adaptiveAi = true,
    this.hardcoreAi = false,
    this.endWhenHumansDone = true,
    this.sideKicks = false,
    this.homeKicks = false,
    this.labourers = false,
  });

  /// These rules with the given ones changed.
  RuleSet copyWith({
    bool? safeSquares,
    bool? threeSixesForfeit,
    bool? stacking,
    bool? exactRollHome,
    bool? backwardCaptures,
    bool? startAssist,
    bool? catchUpAssist,
    bool? extraTurnOnCapture,
    bool? extraTurnOnHome,
    bool? adaptiveAi,
    bool? hardcoreAi,
    bool? endWhenHumansDone,
    bool? sideKicks,
    bool? homeKicks,
    bool? labourers,
  }) => RuleSet(
    safeSquares: safeSquares ?? this.safeSquares,
    threeSixesForfeit: threeSixesForfeit ?? this.threeSixesForfeit,
    stacking: stacking ?? this.stacking,
    exactRollHome: exactRollHome ?? this.exactRollHome,
    backwardCaptures: backwardCaptures ?? this.backwardCaptures,
    startAssist: startAssist ?? this.startAssist,
    catchUpAssist: catchUpAssist ?? this.catchUpAssist,
    extraTurnOnCapture: extraTurnOnCapture ?? this.extraTurnOnCapture,
    extraTurnOnHome: extraTurnOnHome ?? this.extraTurnOnHome,
    adaptiveAi: adaptiveAi ?? this.adaptiveAi,
    hardcoreAi: hardcoreAi ?? this.hardcoreAi,
    endWhenHumansDone: endWhenHumansDone ?? this.endWhenHumansDone,
    sideKicks: sideKicks ?? this.sideKicks,
    homeKicks: homeKicks ?? this.homeKicks,
    labourers: labourers ?? this.labourers,
  );

  /// These rules as JSON, keyed by field name.
  Map<String, Object?> toJson() => {
    'safeSquares': safeSquares,
    'threeSixesForfeit': threeSixesForfeit,
    'stacking': stacking,
    'exactRollHome': exactRollHome,
    'backwardCaptures': backwardCaptures,
    'startAssist': startAssist,
    'catchUpAssist': catchUpAssist,
    'extraTurnOnCapture': extraTurnOnCapture,
    'extraTurnOnHome': extraTurnOnHome,
    'adaptiveAi': adaptiveAi,
    'hardcoreAi': hardcoreAi,
    'endWhenHumansDone': endWhenHumansDone,
    'sideKicks': sideKicks,
    'homeKicks': homeKicks,
    'labourers': labourers,
  };

  /// Missing keys fall back to the defaults, so older saves still load.
  factory RuleSet.fromJson(Map<String, Object?> json) {
    const d = RuleSet();
    bool read(String key, bool fallback) => json[key] as bool? ?? fallback;
    return RuleSet(
      safeSquares: read('safeSquares', d.safeSquares),
      threeSixesForfeit: read('threeSixesForfeit', d.threeSixesForfeit),
      stacking: read('stacking', d.stacking),
      exactRollHome: read('exactRollHome', d.exactRollHome),
      backwardCaptures: read('backwardCaptures', d.backwardCaptures),
      startAssist: read('startAssist', d.startAssist),
      catchUpAssist: read('catchUpAssist', d.catchUpAssist),
      extraTurnOnCapture: read('extraTurnOnCapture', d.extraTurnOnCapture),
      extraTurnOnHome: read('extraTurnOnHome', d.extraTurnOnHome),
      adaptiveAi: read('adaptiveAi', d.adaptiveAi),
      hardcoreAi: read('hardcoreAi', d.hardcoreAi),
      endWhenHumansDone: read('endWhenHumansDone', d.endWhenHumansDone),
      sideKicks: read('sideKicks', d.sideKicks),
      homeKicks: read('homeKicks', d.homeKicks),
      labourers: read('labourers', d.labourers),
    );
  }

  @override
  bool operator ==(Object other) => other is RuleSet && _mapEquals(toJson(), other.toJson());

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) =>
    a.length == b.length && a.keys.every((k) => a[k] == b[k]);
