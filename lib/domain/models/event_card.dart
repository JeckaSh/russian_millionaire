import 'game_board_map.dart';

enum DeckType {
  chance('Газета «Бельская правда»'),
  chest('Администрация города');

  const DeckType(this.title);

  final String title;

  String titleFor(GameBoardId boardId) {
    if (boardId == GameBoardId.moscow) {
      return this == DeckType.chance
          ? 'Газета «Вечерняя Москва»'
          : 'Мэрия Москвы';
    }
    return title;
  }
}

enum EventEffectType {
  cashDelta,
  moveToTile,
  moveRelative,
  goToJail,
  jailFreeCard,
  repairs,
  collectFromEachPlayer,
}

class EventCard {
  const EventCard({
    required this.id,
    required this.deck,
    required this.title,
    required this.description,
    required this.effectType,
    this.amount = 0,
    this.secondaryAmount = 0,
    this.targetTile = 0,
    this.passStartBonus = true,
  });

  final String id;
  final DeckType deck;
  final String title;
  final String description;
  final EventEffectType effectType;
  final int amount;
  final int secondaryAmount;
  final int targetTile;
  final bool passStartBonus;
}
