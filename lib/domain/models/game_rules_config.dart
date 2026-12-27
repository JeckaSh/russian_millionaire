enum QuickGameMode {
  classic('Классика', 'Обычная партия до последнего платежеспособного игрока'),
  roundLimit('Лимит кругов', 'Побеждает богатейший по итогам заданного числа кругов'),
  fastStart('Быстрый старт', 'Каждый участник сразу получает по 2 случайных участка'),
  firstBankruptcy('До 1-го банкротства', 'Как только один игрок банкротится, побеждает богатейший');

  const QuickGameMode(this.title, this.description);

  final String title;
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
  });

  factory GameRulesConfig.fromJson(Map<String, dynamic> json) {
    final modeIdx = (json['quickMode'] as int?) ?? 0;
    return GameRulesConfig(
      quickMode: QuickGameMode
          .values[modeIdx.clamp(0, QuickGameMode.values.length - 1)],
      roundLimit: ((json['roundLimit'] as int?) ?? 15).clamp(5, 50),
      startingCash: ((json['startingCash'] as int?) ?? 1500).clamp(500, 5000),
      doubleStartLandingBonus:
          (json['doubleStartLandingBonus'] as bool?) ?? false,
      noRentInJail: (json['noRentInJail'] as bool?) ?? false,
      freeParkingJackpot: (json['freeParkingJackpot'] as bool?) ?? false,
    );
  }

  final QuickGameMode quickMode;
  final int roundLimit;
  final int startingCash;
  final bool doubleStartLandingBonus;
  final bool noRentInJail;
  final bool freeParkingJackpot;

  bool get isDefault =>
      quickMode == QuickGameMode.classic &&
      startingCash == 1500 &&
      !doubleStartLandingBonus &&
      !noRentInJail &&
      !freeParkingJackpot;

  GameRulesConfig copyWith({
    QuickGameMode? quickMode,
    int? roundLimit,
    int? startingCash,
    bool? doubleStartLandingBonus,
    bool? noRentInJail,
    bool? freeParkingJackpot,
  }) {
    return GameRulesConfig(
      quickMode: quickMode ?? this.quickMode,
      roundLimit: roundLimit ?? this.roundLimit,
      startingCash: startingCash ?? this.startingCash,
      doubleStartLandingBonus:
          doubleStartLandingBonus ?? this.doubleStartLandingBonus,
      noRentInJail: noRentInJail ?? this.noRentInJail,
      freeParkingJackpot: freeParkingJackpot ?? this.freeParkingJackpot,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'quickMode': quickMode.index,
        'roundLimit': roundLimit,
        'startingCash': startingCash,
        'doubleStartLandingBonus': doubleStartLandingBonus,
        'noRentInJail': noRentInJail,
        'freeParkingJackpot': freeParkingJackpot,
      };
}
