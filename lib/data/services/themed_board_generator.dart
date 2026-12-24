import 'dart:convert';

import '../../domain/models/custom_board_map.dart';
import '../../domain/models/event_card.dart';
import '../../domain/models/game_board_map.dart';
import '../repositories/bely_board_repository.dart';
import '../repositories/moscow_board_repository.dart';
import 'ai_http_client.dart' as ai_http;

typedef AiTextFetcher = Future<String?> Function(
  Uri uri,
  Map<String, dynamic> body,
);

enum AiProviderId {
  auto('Авто (все по очереди)'),
  apisfreellm('ApisFreeLLM (free-ai)'),
  pollinations('Pollinations (openai-fast)'),
  llm7('LLM7 (mistral-Nemo)');

  const AiProviderId(this.label);
  final String label;

  static const List<AiProviderId> concreteProviders = <AiProviderId>[
    apisfreellm,
    pollinations,
    llm7,
  ];
}

enum AiAvailabilityStatus {
  checking,
  available,
  unavailable,
}

class AiBoardGenerationResult {
  const AiBoardGenerationResult({
    required this.board,
    required this.usedAi,
    required this.statusMessage,
    this.usedProvider,
  });

  final CustomBoardMap board;
  final bool usedAi;
  final String statusMessage;
  final AiProviderId? usedProvider;
}

class _ThemePreset {
  const _ThemePreset({
    required this.stems,
    required this.cityTitle,
    required this.regionSubtitle,
    required this.streets,
    required this.transports,
    required this.utilities,
  });

  final List<String> stems;
  final String cityTitle;
  final String regionSubtitle;

  /// 22 street names ordered along the board.
  final List<String> streets;

  /// 4 transport hub names.
  final List<String> transports;

  /// 2 utility names.
  final List<String> utilities;
}

/// Offline deterministic generator that creates a 40-tile [CustomBoardMap]
/// styled around the user's keyword(s).
class ThemedBoardGenerator {
  const ThemedBoardGenerator();

  static const List<String> quickStyleSuggestions = <String>[
    'Космос',
    'Киберпанк',
    'Средневековье',
    'Пираты',
    'Курорт',
    'IT-стартап',
    'Спорт',
  ];

  static const List<int> _streetIndices = <int>[
    1, 3,
    6, 8, 9,
    11, 13, 14,
    16, 18, 19,
    21, 23, 24,
    26, 27, 29,
    31, 32, 34,
    37, 39,
  ];
  static const List<int> _transportIndices = <int>[5, 15, 25, 35];
  static const List<int> _utilityIndices = <int>[12, 28];

  static const List<_ThemePreset> _themes = <_ThemePreset>[
    _ThemePreset(
      stems: <String>[
        'космос',
        'галакт',
        'марс',
        'лун',
        'орбит',
        'ракет',
        'звезд',
        'звёзд',
        'планет',
        'space',
        'sci-fi',
      ],
      cityTitle: 'Орбита-Сити',
      regionSubtitle: 'Космический сектор • 40 клеток',
      streets: <String>[
        'Лунный кратер',
        'База «Тишина»',
        'Пояс астероидов',
        'Станция «Фобос»',
        'Кратер Гейла',
        'Теплицы Марса',
        'Орбитальная верфь',
        'Купол «Олимп»',
        'Обсерватория Веги',
        'Кольца Сатурна',
        'Спутник «Титан»',
        'Академия звёзд',
        'Планетарий Альфа',
        'Солнечный парус',
        'Туманность Ориона',
        'Квантовый маяк',
        'Звёздный причал',
        'Галактический хаб',
        'Столица Элизиум',
        'Цитадель Андромеды',
        'Звезда Сириус',
        'Империя Солнца',
      ],
      transports: <String>[
        'Космодром «Восток»',
        'Орбитальный лифт',
        'Гиперврата «Альфа»',
        'Шаттл «Буран»',
      ],
      utilities: <String>[
        'Термоядерный реактор',
        'Подпространственная связь',
      ],
    ),
    _ThemePreset(
      stems: <String>[
        'кибер',
        'неон',
        'будущ',
        'хакер',
        'робот',
        'андроид',
        'техно',
        'cyber',
        'neon',
      ],
      cityTitle: 'Неон-Сити 2099',
      regionSubtitle: 'Киберпанк-мегаполис • 40 клеток',
      streets: <String>[
        'Нижний уровень',
        'Подвал нетраннеров',
        'Рынок микрочипов',
        'Улица Голограмм',
        'Капсульный отель',
        'Клуб «Матрица»',
        'Мастерская имплантов',
        'Сектор Андроидов',
        'Проспект Неона',
        'Квартал «Хром»',
        'Лаборатория ИИ',
        'Серверная «Ядро»',
        'Аркада Виртуала',
        'Доки дронов',
        'Башня «Синдикат»',
        'Биржа нейросети',
        'Неоновый мост',
        'Корпорация «Зенит»',
        'Пентхаус в облаках',
        'Кремниевый шпиль',
        'Вершина Омега',
        'Цитадель «Арасака»',
      ],
      transports: <String>[
        'Маглев-экспресс',
        'Станция Аэротакси',
        'Туннель Гиперпетли',
        'Грузовой дрон-порт',
      ],
      utilities: <String>[
        'Нейросеть 7G',
        'Термоядерная ТЭЦ',
      ],
    ),
    _ThemePreset(
      stems: <String>[
        'средневек',
        'рыцар',
        'замок',
        'фэнтези',
        'маги',
        'волшеб',
        'дракон',
        'королев',
        'меч',
        'эльф',
        'гном',
        'magic',
        'fantasy',
      ],
      cityTitle: 'Королевство Авалон',
      regionSubtitle: 'Магия и рыцари • 40 клеток',
      streets: <String>[
        'Лесная застава',
        'Мельница у брода',
        'Трактир «У гнома»',
        'Кузница мастеров',
        'Ярмарочная площадь',
        'Башня алхимика',
        'Роща друидов',
        'Скрипторий ордена',
        'Улица Гильдий',
        'Ристалище рыцарей',
        'Соборная паперть',
        'Школа чародеев',
        'Хрустальный грот',
        'Замок барона',
        'Серебряный рудник',
        'Королевский сад',
        'Зеркальное озеро',
        'Гнездо дракона',
        'Цитадель паладинов',
        'Золотая сокровищница',
        'Королевский дворец',
        'Тронный зал',
      ],
      transports: <String>[
        'Королевский тракт',
        'Пристань драккаров',
        'Грифонья почта',
        'Магический портал',
      ],
      utilities: <String>[
        'Гильдия магов',
        'Водяное колесо',
      ],
    ),
    _ThemePreset(
      stems: <String>[
        'пират',
        'мор',
        'остров',
        'корабл',
        'сокровищ',
        'бухт',
        'океан',
        'кариб',
        'парус',
        'pirate',
      ],
      cityTitle: 'Архипелаг Тортуга',
      regionSubtitle: 'Пиратские моря • 40 клеток',
      streets: <String>[
        'Рыбацкая лагуна',
        'Старый маяк',
        'Бухта контрабанды',
        'Таверна «Якорь»',
        'Риф сирен',
        'Корабельная верфь',
        'Склад пороха',
        'Мыс «Чёрный флаг»',
        'Пляж черепах',
        'Рынок пряностей',
        'Каньон попугаев',
        'Лагуна жемчуга',
        'Форт «Санта-Крус»',
        'Башня адмирала',
        'Тайник корсара',
        'Остров вулкана',
        'Коралловый атолл',
        'Замок губернатора',
        'Гавань галеонов',
        'Золотой фрегат',
        'Клад Флинта',
        'Остров сокровищ',
      ],
      transports: <String>[
        'Пирс «Тортуга»',
        'Бриг «Ветер»',
        'Галеон «Фортуна»',
        'Флагман «Месть»',
      ],
      utilities: <String>[
        'Маяк и компасы',
        'Пресный источник',
      ],
    ),
    _ThemePreset(
      stems: <String>[
        'курорт',
        'пляж',
        'сочи',
        'крым',
        'гор',
        'отпуск',
        'отель',
        'пальм',
        'солнц',
      ],
      cityTitle: 'Солнечная Ривьера',
      regionSubtitle: 'Курортный берег • 40 клеток',
      streets: <String>[
        'Дикий пляж',
        'Кипарисовая аллея',
        'Набережная пальм',
        'Кафе у прибоя',
        'Аквапарк «Волна»',
        'Фруктовый базар',
        'Дельфинарий',
        'СПА-клуб «Бриз»',
        'Променад у моря',
        'Ботанический парк',
        'Серфинг-спот',
        'Смотровая скала',
        'Горнолыжный склон',
        'Фуникулёр в горы',
        'Винодельня «Юг»',
        'Лазурная марина',
        'Яхт-клуб «Парус»',
        'Олимпийский парк',
        'Вилла «Магнолия»',
        'Курорт «Жемчужина»',
        'Пятизвёздный отель',
        'Королевская ривьера',
      ],
      transports: <String>[
        'Морской вокзал',
        'Канатная дорога',
        'Аэропорт «Южный»',
        'Ласточка-экспресс',
      ],
      utilities: <String>[
        'Солнечная станция',
        'Минеральные воды',
      ],
    ),
    _ThemePreset(
      stems: <String>[
        'ит',
        'айти',
        'стартап',
        'офис',
        'код',
        'програм',
        'крипт',
        'tech',
        'startup',
        'it',
      ],
      cityTitle: 'Технопарк «Долина»',
      regionSubtitle: 'IT и стартапы • 40 клеток',
      streets: <String>[
        'Гараж основателей',
        'Студия фриланса',
        'Кофепоинт 24/7',
        'Коворкинг «Лофт»',
        'Хакатон-арена',
        'Геймдев-студия',
        'Бюро UI-дизайна',
        'Школа программистов',
        'Бизнес-инкубатор',
        'Клауд-серверная',
        'Лаборатория ML',
        'Финтех-квартал',
        'Академия роботов',
        'Биржа блокчейна',
        'Киберспорт-арена',
        'Венчурный фонд',
        'Дата-центр «Облако»',
        'Штаб-квартира «Код»',
        'Кампус единорогов',
        'Башня «Искусств. ИИ»',
        'Гига-Корпорация',
        'Мировой IT-хаб',
      ],
      transports: <String>[
        'Электробус-шаттл',
        'Каршеринг-хаб',
        'Скоростной трамвай',
        'Бизнес-джет терминал',
      ],
      utilities: <String>[
        'Оптоволокно 100G',
        'Облачный энергоузел',
      ],
    ),
    _ThemePreset(
      stems: <String>[
        'спорт',
        'футбол',
        'хоккей',
        'гонк',
        'олимп',
        'стадион',
        'арен',
        'sport',
      ],
      cityTitle: 'Олимп-Арена',
      regionSubtitle: 'Столица спорта • 40 клеток',
      streets: <String>[
        'Дворовое поле',
        'Скейт-парк',
        'Беговой манеж',
        'Теннисный корт',
        'Бассейн «Волна»',
        'Боксёрский клуб',
        'Велотрек «Спринт»',
        'Фитнес-дворец',
        'Баскетбольная арена',
        'Трамплин в горах',
        'Биатлонный центр',
        'Гребной канал',
        'Ледовый дворец',
        'Академия футбола',
        'Картинг-трасса',
        'Яхт-база «Регата»',
        'Олимпийская деревня',
        'Дворец гимнастики',
        'Главный велодром',
        'Автодром «Гран-при»',
        'Национальный стадион',
        'Олимпийский колизей',
      ],
      transports: <String>[
        'Спорт-экспресс',
        'Станция «Стадион»',
        'Фан-шаттл арена',
        'Чартер-терминал',
      ],
      utilities: <String>[
        'Прожекторы арены',
        'Спортивная медицина',
      ],
    ),
  ];

  CustomBoardMap generate({
    required String keywords,
    GameBoardId baseTemplateId = GameBoardId.bely,
    int variant = 0,
    String? existingId,
  }) {
    final cleaned = keywords.trim();
    final lower = cleaned.toLowerCase();
    final preset = _matchPreset(lower);
    final baseTiles = baseTemplateId == GameBoardId.moscow
        ? MoscowBoardRepository.tiles
        : BelyBoardRepository.tiles;

    final Map<int, String> customNames = <int, String>{};
    final String cityTitle;
    final String regionSubtitle;

    if (preset != null) {
      cityTitle = preset.cityTitle;
      regionSubtitle = preset.regionSubtitle;
      final shift = variant % preset.streets.length;
      for (var i = 0; i < _streetIndices.length; i++) {
        final idx = _streetIndices[i];
        customNames[idx] = preset.streets[(i + shift) % preset.streets.length];
      }
      for (var i = 0; i < _transportIndices.length; i++) {
        final idx = _transportIndices[i];
        customNames[idx] =
            preset.transports[(i + variant) % preset.transports.length];
      }
      for (var i = 0; i < _utilityIndices.length; i++) {
        final idx = _utilityIndices[i];
        customNames[idx] =
            preset.utilities[(i + variant) % preset.utilities.length];
      }
    } else {
      final token = _extractPrimaryKeyword(cleaned);
      cityTitle = _capitalize(token);
      regionSubtitle = 'Стиль: $cleaned • 40 клеток';

      final streetPrefixes = <String>[
        'Сквер',
        'Переулок',
        'Тихая аллея',
        'Бульвар',
        'Рынок',
        'Улица',
        'Квартал',
        'Набережная',
        'Проспект',
        'Парк',
        'Галерея',
        'Площадь',
        'Технопарк',
        'Форум',
        'Променад',
        'Атриум',
        'Башня',
        'Резиденция',
        'Бизнес-центр',
        'Палаццо',
        'Триумф',
        'Цитадель',
      ];
      final transportPrefixes = <String>[
        'Вокзал',
        'Порт',
        'Экспресс',
        'Аэрохаб',
      ];
      final utilityPrefixes = <String>[
        'Энергосеть',
        'Инфоканал',
      ];

      final shift = variant % streetPrefixes.length;
      for (var i = 0; i < _streetIndices.length; i++) {
        final idx = _streetIndices[i];
        final prefix = streetPrefixes[(i + shift) % streetPrefixes.length];
        final name = '$prefix «$cityTitle»';
        if (name != baseTiles[idx].name) {
          customNames[idx] = name;
        }
      }
      for (var i = 0; i < _transportIndices.length; i++) {
        final idx = _transportIndices[i];
        final prefix =
            transportPrefixes[(i + variant) % transportPrefixes.length];
        customNames[idx] = '$prefix «$cityTitle»';
      }
      for (var i = 0; i < _utilityIndices.length; i++) {
        final idx = _utilityIndices[i];
        final prefix = utilityPrefixes[(i + variant) % utilityPrefixes.length];
        customNames[idx] = '$prefix «$cityTitle»';
      }
    }

    final deckTitles = _resolveDeckTitles(lower, cityTitle);
    final fallbackChance = _buildLocalFallbackCards(
      deck: DeckType.chance,
      cityTitle: cityTitle,
      keywords: cleaned,
    );
    final fallbackChest = _buildLocalFallbackCards(
      deck: DeckType.chest,
      cityTitle: cityTitle,
      keywords: cleaned,
    );

    return CustomBoardMap(
      id: existingId ?? 'gen_${DateTime.now().microsecondsSinceEpoch}',
      cityTitle: cityTitle,
      regionSubtitle: regionSubtitle,
      styleKeywords: cleaned.isEmpty ? cityTitle : cleaned,
      baseTemplateId: baseTemplateId,
      customTileNames: customNames,
      customChanceCards: fallbackChance,
      customChestCards: fallbackChest,
      chanceDeckTitle: deckTitles.chance,
      chestDeckTitle: deckTitles.chest,
      generatedByAi: false,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Checks whether a concrete AI provider responds without error/CORS block.
  Future<bool> checkProviderAvailability(
    AiProviderId provider, {
    AiTextFetcher? fetcher,
  }) async {
    if (provider == AiProviderId.auto) return false;
    final spec = _providerSpec(
      provider: provider,
      messages: const <Map<String, String>>[
        <String, String>{'role': 'user', 'content': 'ok'},
      ],
      variant: 0,
      maxTokens: 4,
    );
    final fetchFn = fetcher ??
        (uri, body) => ai_http.postJsonText(
              uri,
              body,
              timeout: const Duration(seconds: 7),
            );
    final raw = await fetchFn(spec.uri, spec.body);
    return raw != null && raw.trim().isNotEmpty;
  }

  ({AiProviderId id, String name, Uri uri, Map<String, dynamic> body})
      _providerSpec({
    required AiProviderId provider,
    required List<Map<String, String>> messages,
    required int variant,
    int? maxTokens,
  }) {
    switch (provider) {
      case AiProviderId.apisfreellm:
        return (
          id: AiProviderId.apisfreellm,
          name: 'ApisFreeLLM',
          uri: Uri.parse('https://api.apisfreellm.com/v1/chat/completions'),
          body: <String, dynamic>{
            'model': 'free-ai',
            'messages': messages,
            'max_tokens': ?maxTokens,
          },
        );
      case AiProviderId.pollinations:
        return (
          id: AiProviderId.pollinations,
          name: 'Pollinations',
          uri: Uri.parse('https://text.pollinations.ai/'),
          body: <String, dynamic>{
            'messages': messages,
            'model': 'openai-fast',
            'jsonMode': maxTokens == null,
            'seed': variant + 42,
          },
        );
      case AiProviderId.llm7:
      case AiProviderId.auto:
        return (
          id: AiProviderId.llm7,
          name: 'LLM7',
          uri: Uri.parse('https://api.llm7.io/v1/chat/completions'),
          body: <String, dynamic>{
            'model': 'mistral-Nemo-Instruct-2407',
            'messages': messages,
            'max_tokens': ?maxTokens,
          },
        );
    }
  }

  /// Calls free keyless browser AI providers (or a user-selected provider) to
  /// generate themed property names and custom chance/chest event cards, with
  /// automatic fallback to local generation if offline or if parsing fails.
  Future<AiBoardGenerationResult> generateWithAi({
    required String keywords,
    GameBoardId baseTemplateId = GameBoardId.bely,
    String? existingId,
    int variant = 0,
    AiProviderId selectedProvider = AiProviderId.auto,
    AiTextFetcher? fetcher,
  }) async {
    final fallback = generate(
      keywords: keywords,
      baseTemplateId: baseTemplateId,
      existingId: existingId,
      variant: variant,
    );
    final cleaned = keywords.trim();
    if (cleaned.isEmpty) {
      return AiBoardGenerationResult(
        board: fallback,
        usedAi: false,
        statusMessage: 'Введите ключевые слова — применён локальный шаблон.',
      );
    }

    final prompt = _buildAiPrompt(cleaned, variant);
    final messages = <Map<String, String>>[
      <String, String>{
        'role': 'system',
        'content':
            'Ты генератор игровых полей для экономической настольной игры «Русский Миллионер» (аналог Монополии). Отвечай ТОЛЬКО валидным JSON на русском языке без markdown и пояснений.',
      },
      <String, String>{
        'role': 'user',
        'content': prompt,
      },
    ];

    final targetIds = selectedProvider == AiProviderId.auto
        ? AiProviderId.concreteProviders
        : <AiProviderId>[selectedProvider];
    final providers = targetIds
        .map(
          (id) => _providerSpec(
            provider: id,
            messages: messages,
            variant: variant,
          ),
        )
        .toList(growable: false);

    final fetchFn = fetcher ??
        (uri, body) => ai_http.postJsonText(
              uri,
              body,
              timeout: const Duration(seconds: 20),
            );

    for (final provider in providers) {
      final rawResponse = await fetchFn(provider.uri, provider.body);
      if (rawResponse == null || rawResponse.trim().isEmpty) {
        continue;
      }
      final parsed = _parseAiJson(rawResponse);
      if (parsed == null) {
        continue;
      }

      final merged = _mergeAiResult(
        parsed: parsed,
        fallback: fallback,
        keywords: cleaned,
      );

      return AiBoardGenerationResult(
        board: merged,
        usedAi: true,
        usedProvider: provider.id,
        statusMessage:
            'Поле и карточки событий сгенерированы нейросетью (${provider.name}) по запросу «$cleaned».',
      );
    }

    final failPrefix = selectedProvider == AiProviderId.auto
        ? 'Нейросети сейчас недоступны'
        : 'Выбранная модель «${selectedProvider.label}» сейчас недоступна';
    return AiBoardGenerationResult(
      board: fallback,
      usedAi: false,
      statusMessage: '$failPrefix — применён локальный тематический генератор.',
    );
  }

  String _buildAiPrompt(String keywords, int variant) {
    return '''
Придумай тематическое игровое поле и карточки событий для настольной игры «Русский Миллионер» (валюта — млн ₽) по ключевым словам: "$keywords" (вариант #$variant).

Верни строго один JSON-объект со следующей структурой:
{
  "cityTitle": "Короткое название города/мира (до 24 символов)",
  "regionSubtitle": "Короткий подзаголовок (до 40 символов)",
  "chanceDeckTitle": "Название колоды новостей/шанса (до 28 символов)",
  "chestDeckTitle": "Название колоды фонда/казны (до 28 символов)",
  "streets": ["22 коротких названия улиц/объектов от дешёвых к элитным"],
  "transports": ["4 названия транспортных узлов"],
  "utilities": ["2 названия коммунальных/инфраструктурных служб"],
  "chanceCards": [
    {"title": "Заголовок", "description": "Текст события на 1-2 предложения", "effect": "gain|pay|move|collect|jailFree", "amount": 150}
  ],
  "chestCards": [
    {"title": "Заголовок", "description": "Текст события на 1-2 предложения", "effect": "gain|pay|repairs|collect|jailFree", "amount": 120}
  ]
}

Требования:
- Названия объектов короткие (до 24 символов), атмосферные, на русском языке.
- В chanceCards и chestCards должно быть по 6 разнообразных карточек.
- Для effect="gain", "pay", "collect" указывай amount от 50 до 300 (в млн ₽).
- Для effect="repairs" указывай amount=40 (за филиал).
''';
  }

  Map<String, dynamic>? _parseAiJson(String raw) {
    try {
      var trimmed = raw.trim();
      final decodedFirst = jsonDecode(trimmed);
      if (decodedFirst is Map<String, dynamic>) {
        final choices = decodedFirst['choices'];
        if (choices is List && choices.isNotEmpty) {
          final firstChoice = choices.first;
          if (firstChoice is Map<String, dynamic>) {
            final message = firstChoice['message'];
            if (message is Map<String, dynamic>) {
              final content = message['content']?.toString();
              if (content != null && content.trim().isNotEmpty) {
                trimmed = content.trim();
              }
            }
          }
        } else {
          return decodedFirst;
        }
      }
      return _decodeJsonObjectString(trimmed);
    } catch (_) {
      return _decodeJsonObjectString(raw);
    }
  }

  Map<String, dynamic>? _decodeJsonObjectString(String raw) {
    var text = raw.trim();
    text = text.replaceAll(RegExp(r'^```json\s*', multiLine: true), '');
    text = text.replaceAll(RegExp(r'^```\s*', multiLine: true), '');
    text = text.replaceAll('```', '').trim();
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start == -1 || end <= start) return null;
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  CustomBoardMap _mergeAiResult({
    required Map<String, dynamic> parsed,
    required CustomBoardMap fallback,
    required String keywords,
  }) {
    final names = Map<int, String>.from(fallback.customTileNames);
    final rawStreets = parsed['streets'];
    if (rawStreets is List) {
      for (var i = 0; i < _streetIndices.length && i < rawStreets.length; i++) {
        final candidate = rawStreets[i]?.toString().trim() ?? '';
        if (candidate.isNotEmpty) {
          names[_streetIndices[i]] = _clampText(candidate, 28);
        }
      }
    }
    final rawTransports = parsed['transports'];
    if (rawTransports is List) {
      for (var i = 0;
          i < _transportIndices.length && i < rawTransports.length;
          i++) {
        final candidate = rawTransports[i]?.toString().trim() ?? '';
        if (candidate.isNotEmpty) {
          names[_transportIndices[i]] = _clampText(candidate, 28);
        }
      }
    }
    final rawUtilities = parsed['utilities'];
    if (rawUtilities is List) {
      for (var i = 0;
          i < _utilityIndices.length && i < rawUtilities.length;
          i++) {
        final candidate = rawUtilities[i]?.toString().trim() ?? '';
        if (candidate.isNotEmpty) {
          names[_utilityIndices[i]] = _clampText(candidate, 28);
        }
      }
    }

    final aiCity = parsed['cityTitle']?.toString().trim();
    final aiSubtitle = parsed['regionSubtitle']?.toString().trim();
    final aiChanceTitle = parsed['chanceDeckTitle']?.toString().trim();
    final aiChestTitle = parsed['chestDeckTitle']?.toString().trim();

    final aiChance = _parseAiCards(
      rawList: parsed['chanceCards'],
      deck: DeckType.chance,
      fallback: fallback.customChanceCards,
    );
    final aiChest = _parseAiCards(
      rawList: parsed['chestCards'],
      deck: DeckType.chest,
      fallback: fallback.customChestCards,
    );

    return fallback.copyWith(
      cityTitle:
          aiCity != null && aiCity.isNotEmpty ? _clampText(aiCity, 28) : null,
      regionSubtitle: aiSubtitle != null && aiSubtitle.isNotEmpty
          ? _clampText(aiSubtitle, 46)
          : null,
      styleKeywords: keywords,
      customTileNames: names,
      customChanceCards: aiChance,
      customChestCards: aiChest,
      chanceDeckTitle: aiChanceTitle != null && aiChanceTitle.isNotEmpty
          ? _clampText(aiChanceTitle, 30)
          : fallback.chanceDeckTitle,
      chestDeckTitle: aiChestTitle != null && aiChestTitle.isNotEmpty
          ? _clampText(aiChestTitle, 30)
          : fallback.chestDeckTitle,
      generatedByAi: true,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  List<EventCard> _parseAiCards({
    required dynamic rawList,
    required DeckType deck,
    required List<EventCard> fallback,
  }) {
    if (rawList is! List || rawList.isEmpty) {
      return fallback;
    }
    final result = <EventCard>[];
    for (var i = 0; i < rawList.length && i < 10; i++) {
      final item = rawList[i];
      if (item is! Map) continue;
      final title = item['title']?.toString().trim() ?? '';
      final description = item['description']?.toString().trim() ?? '';
      if (title.isEmpty || description.isEmpty) continue;

      final effectRaw = (item['effect']?.toString().trim() ?? 'gain').toLowerCase();
      final rawAmt = (item['amount'] is num)
          ? (item['amount'] as num).toInt()
          : int.tryParse(item['amount']?.toString() ?? '') ?? 100;
      final clampedAbs = rawAmt.abs().clamp(25, 350);

      EventEffectType effectType;
      int amount = clampedAbs;
      int secondaryAmount = 0;
      int targetTile = 0;

      switch (effectRaw) {
        case 'pay':
          effectType = EventEffectType.cashDelta;
          amount = -clampedAbs;
          break;
        case 'move':
          effectType = EventEffectType.moveToTile;
          targetTile = _streetIndices[(i * 3) % _streetIndices.length];
          amount = 0;
          break;
        case 'collect':
          effectType = EventEffectType.collectFromEachPlayer;
          amount = clampedAbs.clamp(25, 100);
          break;
        case 'repairs':
          effectType = EventEffectType.repairs;
          amount = 35;
          secondaryAmount = 120;
          break;
        case 'jailfree':
        case 'jail_free':
          effectType = EventEffectType.jailFreeCard;
          amount = 0;
          break;
        default:
          effectType = EventEffectType.cashDelta;
          amount = clampedAbs;
          break;
      }

      result.add(
        EventCard(
          id: 'ai_${deck.name}_${i}_${title.hashCode.abs()}',
          deck: deck,
          title: _clampText(title, 36),
          description: _clampText(description, 140),
          effectType: effectType,
          amount: amount,
          secondaryAmount: secondaryAmount,
          targetTile: targetTile,
        ),
      );
    }

    if (result.isEmpty) return fallback;
    return result;
  }

  ({String chance, String chest}) _resolveDeckTitles(
    String lowerKeywords,
    String cityTitle,
  ) {
    if (lowerKeywords.contains('космос') ||
        lowerKeywords.contains('марс') ||
        lowerKeywords.contains('галакт') ||
        lowerKeywords.contains('space')) {
      return (chance: 'Бортовой журнал', chest: 'Фонд орбиты');
    }
    if (lowerKeywords.contains('кибер') ||
        lowerKeywords.contains('неон') ||
        lowerKeywords.contains('хакер') ||
        lowerKeywords.contains('cyber')) {
      return (chance: 'Неон-стрим', chest: 'Казна синдиката');
    }
    if (lowerKeywords.contains('средневек') ||
        lowerKeywords.contains('рыцар') ||
        lowerKeywords.contains('маги') ||
        lowerKeywords.contains('дракон') ||
        lowerKeywords.contains('фэнтези')) {
      return (chance: 'Королевский указ', chest: 'Сокровищница');
    }
    if (lowerKeywords.contains('пират') ||
        lowerKeywords.contains('море') ||
        lowerKeywords.contains('океан') ||
        lowerKeywords.contains('корабл')) {
      return (chance: 'Бутылочная почта', chest: 'Сундук капитана');
    }
    if (lowerKeywords.contains('курорт') ||
        lowerKeywords.contains('пляж') ||
        lowerKeywords.contains('отпуск')) {
      return (chance: 'Курортный вестник', chest: 'Фонд побережья');
    }
    if (lowerKeywords.contains('стартап') ||
        lowerKeywords.contains('программ') ||
        lowerKeywords.contains('код') ||
        lowerKeywords.contains('it')) {
      return (chance: 'Техно-дайджест', chest: 'Венчурный фонд');
    }
    if (lowerKeywords.contains('спорт') ||
        lowerKeywords.contains('футбол') ||
        lowerKeywords.contains('олимп')) {
      return (chance: 'Спорт-экспресс', chest: 'Фонд лиги');
    }
    return (chance: 'Вестник «$cityTitle»', chest: 'Фонд «$cityTitle»');
  }

  List<EventCard> _buildLocalFallbackCards({
    required DeckType deck,
    required String cityTitle,
    required String keywords,
  }) {
    final topic = keywords.isEmpty ? cityTitle : keywords;
    final lower = topic.toLowerCase();
    final hash = cityTitle.hashCode.abs();

    if (lower.contains('космос') ||
        lower.contains('марс') ||
        lower.contains('галакт')) {
      return deck == DeckType.chance
          ? <EventCard>[
              EventCard(
                id: 'local_chance_1_$hash',
                deck: DeckType.chance,
                title: 'Запуск орбитального шаттла',
                description: 'Удачный старт с космодрома приносит прибыль +180 млн.',
                effectType: EventEffectType.cashDelta,
                amount: 180,
              ),
              EventCard(
                id: 'local_chance_2_$hash',
                deck: DeckType.chance,
                title: 'Солнечная вспышка',
                description: 'Срочное экранирование станций стоит 90 млн.',
                effectType: EventEffectType.cashDelta,
                amount: -90,
              ),
              EventCard(
                id: 'local_chance_3_$hash',
                deck: DeckType.chance,
                title: 'Гиперпрыжок на старт',
                description: 'Возвращайтесь на стартовый сектор и получите +200 млн.',
                effectType: EventEffectType.moveToTile,
                targetTile: 0,
              ),
              EventCard(
                id: 'local_chance_4_$hash',
                deck: DeckType.chance,
                title: 'Контракт на гелий-3',
                description: 'Каждый участник платит вам по 50 млн за топливо.',
                effectType: EventEffectType.collectFromEachPlayer,
                amount: 50,
              ),
              EventCard(
                id: 'local_chance_5_$hash',
                deck: DeckType.chance,
                title: 'Метеоритный обход',
                description: 'Навигационная служба выписала пропуск без штрафа.',
                effectType: EventEffectType.jailFreeCard,
              ),
            ]
          : <EventCard>[
              EventCard(
                id: 'local_chest_1_$hash',
                deck: DeckType.chest,
                title: 'Грант «Орбита-Сити»',
                description: 'Колониальный совет выделил субсидию +200 млн.',
                effectType: EventEffectType.cashDelta,
                amount: 200,
              ),
              EventCard(
                id: 'local_chest_2_$hash',
                deck: DeckType.chest,
                title: 'Модернизация куполов',
                description: 'Оплатите по 35 млн за филиал и 120 млн за бизнес-центр.',
                effectType: EventEffectType.repairs,
                amount: 35,
                secondaryAmount: 120,
              ),
              EventCard(
                id: 'local_chest_3_$hash',
                deck: DeckType.chest,
                title: 'Добыча редких минералов',
                description: 'Экспедиция в пояс астероидов принесла +140 млн.',
                effectType: EventEffectType.cashDelta,
                amount: 140,
              ),
              EventCard(
                id: 'local_chest_4_$hash',
                deck: DeckType.chest,
                title: 'Орбитальный сбор',
                description: 'Уплатите налог на содержание шлюзов — 100 млн.',
                effectType: EventEffectType.cashDelta,
                amount: -100,
              ),
              EventCard(
                id: 'local_chest_5_$hash',
                deck: DeckType.chest,
                title: 'Дипломатический иммунитет',
                description: 'Карта освобождения от космического карантина.',
                effectType: EventEffectType.jailFreeCard,
              ),
            ];
    }

    if (deck == DeckType.chance) {
      return <EventCard>[
        EventCard(
          id: 'local_chance_1_$hash',
          deck: DeckType.chance,
          title: 'Главное событие: $topic',
          description:
              'Тематический проект в «$cityTitle» привлёк крупных инвесторов. +160 млн.',
          effectType: EventEffectType.cashDelta,
          amount: 160,
        ),
        EventCard(
          id: 'local_chance_2_$hash',
          deck: DeckType.chance,
          title: 'Экспресс-маршрут «$cityTitle»',
          description: 'Отправляйтесь на стартовую клетку и получите бонус круга.',
          effectType: EventEffectType.moveToTile,
          targetTile: 0,
        ),
        EventCard(
          id: 'local_chance_3_$hash',
          deck: DeckType.chance,
          title: 'Внеплановый аудит ($topic)',
          description: 'Оплатите проверку и оформление лицензий — 80 млн.',
          effectType: EventEffectType.cashDelta,
          amount: -80,
        ),
        EventCard(
          id: 'local_chance_4_$hash',
          deck: DeckType.chance,
          title: 'Партнёрство в «$cityTitle»',
          description: 'Каждый участник переводит вам 50 млн за совместный проект.',
          effectType: EventEffectType.collectFromEachPlayer,
          amount: 50,
        ),
        EventCard(
          id: 'local_chance_5_$hash',
          deck: DeckType.chance,
          title: 'Пропуск инспекции',
          description: 'Сохраните карту для выхода без штрафа.',
          effectType: EventEffectType.jailFreeCard,
        ),
      ];
    }

    return <EventCard>[
      EventCard(
        id: 'local_chest_1_$hash',
        deck: DeckType.chest,
        title: 'Грант фонда «$cityTitle»',
        description: 'Ваш вклад в развитие направления «$topic» одобрен. +200 млн.',
        effectType: EventEffectType.cashDelta,
        amount: 200,
      ),
      EventCard(
        id: 'local_chest_2_$hash',
        deck: DeckType.chest,
        title: 'Обновление активов ($topic)',
        description: 'Оплатите по 35 млн за каждый филиал и по 120 млн за бизнес-центр.',
        effectType: EventEffectType.repairs,
        amount: 35,
        secondaryAmount: 120,
      ),
      EventCard(
        id: 'local_chest_3_$hash',
        deck: DeckType.chest,
        title: 'Поручительство «$cityTitle»',
        description: 'Карта освобождения от изоляции: используйте при необходимости.',
        effectType: EventEffectType.jailFreeCard,
      ),
      EventCard(
        id: 'local_chest_4_$hash',
        deck: DeckType.chest,
        title: 'Тематический сбор ($topic)',
        description: 'Уплатите целевой взнос в бюджет «$cityTitle» — 100 млн.',
        effectType: EventEffectType.cashDelta,
        amount: -100,
      ),
      EventCard(
        id: 'local_chest_5_$hash',
        deck: DeckType.chest,
        title: 'Премия от горожан «$cityTitle»',
        description: 'Популярность ваших объектов принесла +120 млн.',
        effectType: EventEffectType.cashDelta,
        amount: 120,
      ),
    ];
  }

  String _clampText(String value, int maxLen) {
    final cleaned = value.trim();
    if (cleaned.length <= maxLen) return cleaned;
    return cleaned.substring(0, maxLen).trim();
  }

  _ThemePreset? _matchPreset(String lowerKeywords) {
    if (lowerKeywords.isEmpty) return null;
    for (final preset in _themes) {
      for (final stem in preset.stems) {
        if (lowerKeywords.contains(stem)) {
          return preset;
        }
      }
    }
    return null;
  }

  String _extractPrimaryKeyword(String raw) {
    if (raw.isEmpty) return 'Авторский город';
    final parts = raw
        .split(RegExp(r'[,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'Авторский город';
    final first = parts.first;
    return first.length > 20 ? first.substring(0, 20).trim() : first;
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}
