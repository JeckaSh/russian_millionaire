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

  EventCard copyWith({
    String? id,
    DeckType? deck,
    String? title,
    String? description,
    EventEffectType? effectType,
    int? amount,
    int? secondaryAmount,
    int? targetTile,
    bool? passStartBonus,
  }) {
    return EventCard(
      id: id ?? this.id,
      deck: deck ?? this.deck,
      title: title ?? this.title,
      description: description ?? this.description,
      effectType: effectType ?? this.effectType,
      amount: amount ?? this.amount,
      secondaryAmount: secondaryAmount ?? this.secondaryAmount,
      targetTile: targetTile ?? this.targetTile,
      passStartBonus: passStartBonus ?? this.passStartBonus,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'deck': deck.name,
      'title': title,
      'description': description,
      'effectType': effectType.name,
      'amount': amount,
      'secondaryAmount': secondaryAmount,
      'targetTile': targetTile,
      'passStartBonus': passStartBonus,
    };
  }

  factory EventCard.fromJson(Map<String, dynamic> json) {
    final deckName = json['deck'] as String? ?? 'chance';
    final deck = DeckType.values.firstWhere(
      (d) => d.name == deckName,
      orElse: () => DeckType.chance,
    );
    final effectName = json['effectType'] as String? ?? 'cashDelta';
    final effectType = EventEffectType.values.firstWhere(
      (e) => e.name == effectName,
      orElse: () => EventEffectType.cashDelta,
    );
    return EventCard(
      id: json['id'] as String? ?? 'custom_card',
      deck: deck,
      title: json['title'] as String? ?? 'Событие',
      description: json['description'] as String? ?? '',
      effectType: effectType,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      secondaryAmount: (json['secondaryAmount'] as num?)?.toInt() ?? 0,
      targetTile: (json['targetTile'] as num?)?.toInt() ?? 0,
      passStartBonus: json['passStartBonus'] as bool? ?? true,
    );
  }
}
