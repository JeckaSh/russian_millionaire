import '../../data/repositories/bely_board_repository.dart';
import '../../data/repositories/moscow_board_repository.dart';
import 'board_tile.dart';
import 'event_card.dart';
import 'game_board_map.dart';

enum BoardCategory {
  classic,
  custom,
}

class CustomBoardMap {
  const CustomBoardMap({
    required this.id,
    required this.cityTitle,
    required this.regionSubtitle,
    this.styleKeywords = '',
    this.baseTemplateId = GameBoardId.bely,
    this.customTileNames = const <int, String>{},
    this.customChanceCards = const <EventCard>[],
    this.customChestCards = const <EventCard>[],
    this.chanceDeckTitle,
    this.chestDeckTitle,
    this.generatedByAi = false,
    this.updatedAtMs = 0,
  });

  factory CustomBoardMap.fromJson(Map<String, dynamic> json) {
    final rawNames =
        json['customTileNames'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final parsedNames = <int, String>{};
    for (final entry in rawNames.entries) {
      final idx = int.tryParse(entry.key);
      final name = entry.value.toString().trim();
      if (idx != null && name.isNotEmpty) {
        parsedNames[idx] = name;
      }
    }

    final rawChance =
        json['customChanceCards'] as List<dynamic>? ?? const <dynamic>[];
    final parsedChance = rawChance
        .whereType<Map<String, dynamic>>()
        .map(EventCard.fromJson)
        .toList(growable: false);

    final rawChest =
        json['customChestCards'] as List<dynamic>? ?? const <dynamic>[];
    final parsedChest = rawChest
        .whereType<Map<String, dynamic>>()
        .map(EventCard.fromJson)
        .toList(growable: false);

    final rawChanceTitle = (json['chanceDeckTitle'] as String?)?.trim();
    final rawChestTitle = (json['chestDeckTitle'] as String?)?.trim();

    return CustomBoardMap(
      id: (json['id'] as String?) ?? '',
      cityTitle: (json['cityTitle'] as String?)?.trim().isNotEmpty == true
          ? (json['cityTitle'] as String).trim()
          : 'Мой город',
      regionSubtitle:
          (json['regionSubtitle'] as String?)?.trim().isNotEmpty == true
              ? (json['regionSubtitle'] as String).trim()
              : 'Пользовательское поле • 40 клеток',
      styleKeywords: (json['styleKeywords'] as String?)?.trim() ?? '',
      baseTemplateId: GameBoardId.fromCode(json['baseTemplateId'] as String?),
      customTileNames: parsedNames,
      customChanceCards: parsedChance,
      customChestCards: parsedChest,
      chanceDeckTitle:
          rawChanceTitle != null && rawChanceTitle.isNotEmpty ? rawChanceTitle : null,
      chestDeckTitle:
          rawChestTitle != null && rawChestTitle.isNotEmpty ? rawChestTitle : null,
      generatedByAi: (json['generatedByAi'] as bool?) ?? false,
      updatedAtMs: (json['updatedAtMs'] as int?) ?? 0,
    );
  }

  final String id;
  final String cityTitle;
  final String regionSubtitle;
  final String styleKeywords;
  final GameBoardId baseTemplateId;
  final Map<int, String> customTileNames;
  final List<EventCard> customChanceCards;
  final List<EventCard> customChestCards;
  final String? chanceDeckTitle;
  final String? chestDeckTitle;
  final bool generatedByAi;
  final int updatedAtMs;

  String get effectiveChanceDeckTitle =>
      chanceDeckTitle != null && chanceDeckTitle!.trim().isNotEmpty
          ? chanceDeckTitle!.trim()
          : 'Новости «$cityTitle»';

  String get effectiveChestDeckTitle =>
      chestDeckTitle != null && chestDeckTitle!.trim().isNotEmpty
          ? chestDeckTitle!.trim()
          : 'Фонд «$cityTitle»';

  List<BoardTile> get baseTiles => baseTemplateId == GameBoardId.moscow
      ? MoscowBoardRepository.tiles
      : BelyBoardRepository.tiles;

  List<BoardTile> buildTiles() {
    final source = baseTiles;
    return List<BoardTile>.generate(source.length, (i) {
      final base = source[i];
      String? customName = customTileNames[i]?.trim();
      String? customHistory;

      if (customName == null || customName.isEmpty) {
        if (base.type == TileType.chance) {
          customName = effectiveChanceDeckTitle;
          customHistory = 'Карточки событий колоды «$customName».';
        } else if (base.type == TileType.chest) {
          customName = effectiveChestDeckTitle;
          customHistory = 'Карточки событий колоды «$customName».';
        }
      }

      if (customName == null || customName.isEmpty) {
        return base;
      }
      return BoardTile(
        index: base.index,
        name: customName,
        shortName: _abbreviateForBoard(customName),
        type: base.type,
        historyNote: customHistory ?? base.historyNote,
        group: base.group,
        price: base.price,
        houseCost: base.houseCost,
        rents: base.rents,
        taxAmount: base.taxAmount,
      );
    }, growable: false);
  }

  static String _abbreviateForBoard(String name) {
    final cleaned = name.trim();
    if (cleaned.length <= 16) return cleaned;
    return '${cleaned.substring(0, 15)}…';
  }

  CustomBoardMap copyWith({
    String? id,
    String? cityTitle,
    String? regionSubtitle,
    String? styleKeywords,
    GameBoardId? baseTemplateId,
    Map<int, String>? customTileNames,
    List<EventCard>? customChanceCards,
    List<EventCard>? customChestCards,
    String? chanceDeckTitle,
    String? chestDeckTitle,
    bool? generatedByAi,
    int? updatedAtMs,
  }) {
    return CustomBoardMap(
      id: id ?? this.id,
      cityTitle: cityTitle ?? this.cityTitle,
      regionSubtitle: regionSubtitle ?? this.regionSubtitle,
      styleKeywords: styleKeywords ?? this.styleKeywords,
      baseTemplateId: baseTemplateId ?? this.baseTemplateId,
      customTileNames: customTileNames ?? this.customTileNames,
      customChanceCards: customChanceCards ?? this.customChanceCards,
      customChestCards: customChestCards ?? this.customChestCards,
      chanceDeckTitle: chanceDeckTitle ?? this.chanceDeckTitle,
      chestDeckTitle: chestDeckTitle ?? this.chestDeckTitle,
      generatedByAi: generatedByAi ?? this.generatedByAi,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'cityTitle': cityTitle,
        'regionSubtitle': regionSubtitle,
        'styleKeywords': styleKeywords,
        'baseTemplateId': baseTemplateId.code,
        'customTileNames': <String, String>{
          for (final entry in customTileNames.entries)
            entry.key.toString(): entry.value,
        },
        'customChanceCards': customChanceCards
            .map((c) => c.toJson())
            .toList(growable: false),
        'customChestCards': customChestCards
            .map((c) => c.toJson())
            .toList(growable: false),
        if (chanceDeckTitle != null) 'chanceDeckTitle': chanceDeckTitle,
        if (chestDeckTitle != null) 'chestDeckTitle': chestDeckTitle,
        'generatedByAi': generatedByAi,
        'updatedAtMs': updatedAtMs,
      };
}
