import 'package:flutter/material.dart';

import 'action_card.dart';

enum BotDifficulty {
  veryEasy('Очень лёгкий', 'Редко торгуется и уступает сделки'),
  easy('Лёгкий', 'Осторожные ставки и мягкая стратегия'),
  normal('Обычный', 'Сбалансированная тактика и торги'),
  hard('Сложный', 'Жёсткие аукционы, блокировка монополий и расчёт');

  const BotDifficulty(this.label, this.description);

  final String label;
  final String description;
}

enum TokenKind {
  car('Авто', Icons.directions_car_filled_rounded),
  business('Бизнес', Icons.business_center_rounded),
  boat('Катер', Icons.directions_boat_filled_rounded),
  gadget('Смартфон', Icons.smartphone_rounded),
  plane('Самолёт', Icons.flight_rounded),
  tycoon('Магнат', Icons.diamond_rounded);

  const TokenKind(this.label, this.icon);

  final String label;
  final IconData icon;
}

class PlayerConfig {
  const PlayerConfig({
    required this.name,
    required this.isBot,
    required this.colorValue,
    required this.token,
    this.difficulty = BotDifficulty.normal,
  });

  final String name;
  final bool isBot;
  final int colorValue;
  final TokenKind token;
  final BotDifficulty difficulty;

  Color get color => Color(colorValue);
}

class Player {
  const Player({
    required this.id,
    required this.name,
    required this.isBot,
    required this.colorValue,
    required this.token,
    this.difficulty = BotDifficulty.normal,
    this.cash = 1500,
    this.position = 0,
    this.inJail = false,
    this.jailTurns = 0,
    this.jailFreeCards = 0,
    this.isBankrupt = false,
    this.hasPassedGoOnce = false,
    this.totalRentCollected = 0,
    this.rentShieldActive = false,
    this.buildDiscountActive = false,
    this.actionCards = const <ActionCardKind>[],
  });

  factory Player.fromJson(Map<String, dynamic> json) {
    final tokenIndex = (json['token'] as int?) ?? 0;
    final diffIndex = (json['difficulty'] as int?) ?? BotDifficulty.normal.index;
    final rawCards = (json['actionCards'] as List<dynamic>?) ?? const <dynamic>[];
    return Player(
      id: json['id'] as String,
      name: json['name'] as String,
      isBot: (json['isBot'] as bool?) ?? false,
      colorValue: json['colorValue'] as int,
      token: TokenKind.values[tokenIndex.clamp(0, TokenKind.values.length - 1)],
      difficulty: BotDifficulty
          .values[diffIndex.clamp(0, BotDifficulty.values.length - 1)],
      cash: (json['cash'] as int?) ?? 1500,
      position: (json['position'] as int?) ?? 0,
      inJail: (json['inJail'] as bool?) ?? false,
      jailTurns: (json['jailTurns'] as int?) ?? 0,
      jailFreeCards: (json['jailFreeCards'] as int?) ?? 0,
      isBankrupt: (json['isBankrupt'] as bool?) ?? false,
      hasPassedGoOnce: (json['hasPassedGoOnce'] as bool?) ?? false,
      totalRentCollected: (json['totalRentCollected'] as int?) ?? 0,
      rentShieldActive: (json['rentShieldActive'] as bool?) ?? false,
      buildDiscountActive: (json['buildDiscountActive'] as bool?) ?? false,
      actionCards: rawCards
          .whereType<int>()
          .map((idx) => ActionCardKind
              .values[idx.clamp(0, ActionCardKind.values.length - 1)])
          .toList(growable: false),
    );
  }

  final String id;
  final String name;
  final bool isBot;
  final int colorValue;
  final TokenKind token;
  final BotDifficulty difficulty;
  final int cash;
  final int position;
  final bool inJail;
  final int jailTurns;
  final int jailFreeCards;
  final bool isBankrupt;
  final bool hasPassedGoOnce;
  final int totalRentCollected;
  final bool rentShieldActive;
  final bool buildDiscountActive;
  final List<ActionCardKind> actionCards;

  Color get color => Color(colorValue);

  Player copyWith({
    String? name,
    BotDifficulty? difficulty,
    int? cash,
    int? position,
    bool? inJail,
    int? jailTurns,
    int? jailFreeCards,
    bool? isBankrupt,
    bool? hasPassedGoOnce,
    int? totalRentCollected,
    bool? rentShieldActive,
    bool? buildDiscountActive,
    List<ActionCardKind>? actionCards,
  }) {
    return Player(
      id: id,
      name: name ?? this.name,
      isBot: isBot,
      colorValue: colorValue,
      token: token,
      difficulty: difficulty ?? this.difficulty,
      cash: cash ?? this.cash,
      position: position ?? this.position,
      inJail: inJail ?? this.inJail,
      jailTurns: jailTurns ?? this.jailTurns,
      jailFreeCards: jailFreeCards ?? this.jailFreeCards,
      isBankrupt: isBankrupt ?? this.isBankrupt,
      hasPassedGoOnce: hasPassedGoOnce ?? this.hasPassedGoOnce,
      totalRentCollected: totalRentCollected ?? this.totalRentCollected,
      rentShieldActive: rentShieldActive ?? this.rentShieldActive,
      buildDiscountActive: buildDiscountActive ?? this.buildDiscountActive,
      actionCards: actionCards ?? this.actionCards,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'isBot': isBot,
        'colorValue': colorValue,
        'token': token.index,
        'difficulty': difficulty.index,
        'cash': cash,
        'position': position,
        'inJail': inJail,
        'jailTurns': jailTurns,
        'jailFreeCards': jailFreeCards,
        'isBankrupt': isBankrupt,
        'hasPassedGoOnce': hasPassedGoOnce,
        'totalRentCollected': totalRentCollected,
        'rentShieldActive': rentShieldActive,
        'buildDiscountActive': buildDiscountActive,
        'actionCards':
            actionCards.map((c) => c.index).toList(growable: false),
      };
}
