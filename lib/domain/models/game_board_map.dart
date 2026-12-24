import 'package:flutter/material.dart';

enum GameBoardId {
  bely('bely'),
  moscow('moscow');

  const GameBoardId(this.code);

  final String code;

  static GameBoardId fromCode(String? raw) {
    for (final id in GameBoardId.values) {
      if (id.code == raw) return id;
    }
    return GameBoardId.bely;
  }
}

class GameBoardPreset {
  const GameBoardPreset({
    required this.id,
    required this.cityTitle,
    required this.shortCityName,
    required this.regionSubtitle,
    required this.description,
    required this.badgeLabel,
    required this.icon,
    required this.isAvailable,
  });

  final GameBoardId id;
  final String cityTitle;
  final String shortCityName;
  final String regionSubtitle;
  final String description;
  final String badgeLabel;
  final IconData icon;
  final bool isAvailable;

  static const GameBoardPreset bely = GameBoardPreset(
    id: GameBoardId.bely,
    cityTitle: 'Город Белый',
    shortCityName: 'Белый',
    regionSubtitle: 'Тверская обл. • 40 клеток',
    description:
        'Река Обша, Мост Патона, Соборная гора и 8 городских кварталов',
    badgeLabel: 'ДОСТУПНО',
    icon: Icons.location_city_rounded,
    isAvailable: true,
  );

  static const GameBoardPreset moscow = GameBoardPreset(
    id: GameBoardId.moscow,
    cityTitle: 'Москва',
    shortCityName: 'Москва',
    regionSubtitle: 'Столица • 40 клеток',
    description:
        'Кремль, Москва-Сити, Арбат, ВДНХ и 8 столичных кварталов',
    badgeLabel: 'ДОСТУПНО',
    icon: Icons.account_balance_rounded,
    isAvailable: true,
  );

  static const List<GameBoardPreset> all = <GameBoardPreset>[
    bely,
    moscow,
  ];

  static GameBoardPreset byId(GameBoardId id) =>
      id == GameBoardId.moscow ? moscow : bely;
}
