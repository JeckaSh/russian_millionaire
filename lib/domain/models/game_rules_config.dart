enum QuickGameMode {
  classic('Классика', 'Обычная партия до последнего платежеспособного игрока'),
  roundLimit('Лимит кругов', 'Побеждает богатейший по итогам заданного числа кругов'),
  fastStart('Быстрый старт', 'Каждый участник сразу получает по 2 случайных участка'),
  firstBankruptcy('До 1-го банкротства', 'Как только один игрок банкротится, побеждает богатейший'),
  specialGoal('Особая цель', 'Короткая партия Switch: побеждает первый выполнивший цель');

  const QuickGameMode(this.title, this.description);

  final String title;
  final String description;
}

enum SpecialGoalKind {
  firstBusinessCenter(
    'Отельер',
    'Первым построить флагманский Бизнес-центр ★',
  ),
  propertyCount(
    'Агент недвижимости',
    'Первым собрать 8 участков недвижимости',
  ),
  rentCollected(
    'Рантье',
    'Заработать 600 млн суммарной ренты',
  ),
  netWorthTarget(
    'Магнат',
    'Достичь чистого капитала 2500 млн',
  ),
  monopolySets(
    'Градостроитель',
    'Собрать 2 полных цветовых квартала',
  );

  const SpecialGoalKind(this.title, this.description);

  final String title;
  final String description;
}

enum SpeedDieFace {
  one('1', '+1 клетка'),
  three('3', '+3 клетки'),
  bus('Автобус', 'Выбор хода: сумма или один кубик'),
  tycoon('Магнат', 'Перелёт к следующему участку');

  const SpeedDieFace(this.label, this.description);

  final String label;
  final String description;
}

class GameRulesConfig {
  const GameRulesConfig({
    this.quickMode = QuickGameMode.classic,
    this.roundLimit = 15,
    this.startingCash = 1500,
    this.doubleStartLandingBonus = false,
    this.noRentInJail = false,
    this.freeParkingJackpot = false,
    this.speedDieEnabled = false,
    this.actionCardsEnabled = false,
    this.specialGoalKind = SpecialGoalKind.firstBusinessCenter,
    this.snakeEyesBonus = false,
    this.buildWithoutMonopoly = false,
    this.alwaysAuction = false,
  });

  factory GameRulesConfig.fromJson(Map<String, dynamic> json) {
    final modeIdx = (json['quickMode'] as int?) ?? 0;
    final goalIdx = (json['specialGoalKind'] as int?) ?? 0;
    return GameRulesConfig(
      quickMode: QuickGameMode
          .values[modeIdx.clamp(0, QuickGameMode.values.length - 1)],
      roundLimit: ((json['roundLimit'] as int?) ?? 15).clamp(5, 50),
      startingCash: ((json['startingCash'] as int?) ?? 1500).clamp(500, 5000),
      doubleStartLandingBonus:
          (json['doubleStartLandingBonus'] as bool?) ?? false,
      noRentInJail: (json['noRentInJail'] as bool?) ?? false,
      freeParkingJackpot: (json['freeParkingJackpot'] as bool?) ?? false,
      speedDieEnabled: (json['speedDieEnabled'] as bool?) ?? false,
      actionCardsEnabled: (json['actionCardsEnabled'] as bool?) ?? false,
      specialGoalKind: SpecialGoalKind
          .values[goalIdx.clamp(0, SpecialGoalKind.values.length - 1)],
      snakeEyesBonus: (json['snakeEyesBonus'] as bool?) ?? false,
      buildWithoutMonopoly: (json['buildWithoutMonopoly'] as bool?) ?? false,
      alwaysAuction: (json['alwaysAuction'] as bool?) ?? false,
    );
  }

  final QuickGameMode quickMode;
  final int roundLimit;
  final int startingCash;
  final bool doubleStartLandingBonus;
  final bool noRentInJail;
  final bool freeParkingJackpot;
  final bool speedDieEnabled;
  final bool actionCardsEnabled;
  final SpecialGoalKind specialGoalKind;
  final bool snakeEyesBonus;
  final bool buildWithoutMonopoly;
  final bool alwaysAuction;

  bool get isDefault =>
      quickMode == QuickGameMode.classic &&
      startingCash == 1500 &&
      !doubleStartLandingBonus &&
      !noRentInJail &&
      !freeParkingJackpot &&
      !speedDieEnabled &&
      !actionCardsEnabled &&
      !snakeEyesBonus &&
      !buildWithoutMonopoly &&
      !alwaysAuction;

  GameRulesConfig copyWith({
    QuickGameMode? quickMode,
    int? roundLimit,
    int? startingCash,
    bool? doubleStartLandingBonus,
    bool? noRentInJail,
    bool? freeParkingJackpot,
    bool? speedDieEnabled,
    bool? actionCardsEnabled,
    SpecialGoalKind? specialGoalKind,
    bool? snakeEyesBonus,
    bool? buildWithoutMonopoly,
    bool? alwaysAuction,
  }) {
    return GameRulesConfig(
      quickMode: quickMode ?? this.quickMode,
      roundLimit: roundLimit ?? this.roundLimit,
      startingCash: startingCash ?? this.startingCash,
      doubleStartLandingBonus:
          doubleStartLandingBonus ?? this.doubleStartLandingBonus,
      noRentInJail: noRentInJail ?? this.noRentInJail,
      freeParkingJackpot: freeParkingJackpot ?? this.freeParkingJackpot,
      speedDieEnabled: speedDieEnabled ?? this.speedDieEnabled,
      actionCardsEnabled: actionCardsEnabled ?? this.actionCardsEnabled,
      specialGoalKind: specialGoalKind ?? this.specialGoalKind,
      snakeEyesBonus: snakeEyesBonus ?? this.snakeEyesBonus,
      buildWithoutMonopoly: buildWithoutMonopoly ?? this.buildWithoutMonopoly,
      alwaysAuction: alwaysAuction ?? this.alwaysAuction,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'quickMode': quickMode.index,
        'roundLimit': roundLimit,
        'startingCash': startingCash,
        'doubleStartLandingBonus': doubleStartLandingBonus,
        'noRentInJail': noRentInJail,
        'freeParkingJackpot': freeParkingJackpot,
        'speedDieEnabled': speedDieEnabled,
        'actionCardsEnabled': actionCardsEnabled,
        'specialGoalKind': specialGoalKind.index,
        'snakeEyesBonus': snakeEyesBonus,
        'buildWithoutMonopoly': buildWithoutMonopoly,
        'alwaysAuction': alwaysAuction,
      };
}
