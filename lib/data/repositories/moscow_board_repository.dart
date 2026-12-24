import '../../domain/models/board_tile.dart';
import '../../domain/models/event_card.dart';

class MoscowBoardRepository {
  const MoscowBoardRepository();

  static const List<BoardTile> tiles = <BoardTile>[
    BoardTile(
      index: 0,
      name: 'Въезд в Москву (Старт)',
      shortName: 'СТАРТ',
      type: TileType.start,
      historyNote:
          'Нулевой километр и въезд в столицу России — Москву. Получите 200 млн за каждый завершённый круг.',
    ),
    BoardTile(
      index: 1,
      name: 'Улица Сретенка',
      shortName: 'ул. Сретенка',
      type: TileType.street,
      group: DistrictGroup.brown,
      price: 60,
      houseCost: 50,
      rents: <int>[2, 10, 30, 90, 160, 250],
      historyNote:
          'Историческая улица в центре Москвы с уютными кофейнями, переулками и старинными доходными домами.',
    ),
    BoardTile(
      index: 2,
      name: 'Мэрия Москвы',
      shortName: 'Мэрия Москвы',
      type: TileType.chest,
      historyNote:
          'Правительство Москвы (Тверская, 13): городские гранты, программы реновации и цифровые сервисы столицы.',
    ),
    BoardTile(
      index: 3,
      name: 'Мясницкая улица',
      shortName: 'ул. Мясницкая',
      type: TileType.street,
      group: DistrictGroup.brown,
      price: 60,
      houseCost: 50,
      rents: <int>[4, 20, 60, 180, 320, 450],
      historyNote:
          'Оживлённая деловая и прогулочная артерия от Лубянки до Садового кольца с ресторанами и университетами.',
    ),
    BoardTile(
      index: 4,
      name: 'Налог на бизнес',
      shortName: 'Налог 200 млн',
      type: TileType.tax,
      taxAmount: 200,
      historyNote:
          'Ежеквартальный корпоративный налог в бюджет города Москвы.',
    ),
    BoardTile(
      index: 5,
      name: 'Ленинградский вокзал',
      shortName: 'Ленингр. вокзал',
      type: TileType.transport,
      price: 200,
      rents: <int>[25, 50, 100, 200],
      historyNote:
          'Старейший железнодорожный вокзал столицы на площади Трёх вокзалов — скоростные поезда «Сапсан» и пригородные линии.',
    ),
    BoardTile(
      index: 6,
      name: 'Пятницкая улица',
      shortName: 'ул. Пятницкая',
      type: TileType.street,
      group: DistrictGroup.lightBlue,
      price: 100,
      houseCost: 50,
      rents: <int>[6, 30, 90, 270, 400, 550],
      historyNote:
          'Пешеходная жемчужина Замоскворечья с купеческими особняками, модными кафе и бутиками.',
    ),
    BoardTile(
      index: 7,
      name: 'Газета «Вечерняя Москва»',
      shortName: 'Вечерняя Москва',
      type: TileType.chance,
      historyNote:
          'Свежий выпуск главной городской газеты «Вечерняя Москва»: новости мегаполиса, пробки и бизнес-события.',
    ),
    BoardTile(
      index: 8,
      name: 'Большая Ордынка',
      shortName: 'Б. Ордынка',
      type: TileType.street,
      group: DistrictGroup.lightBlue,
      price: 100,
      houseCost: 50,
      rents: <int>[6, 30, 90, 270, 400, 550],
      historyNote:
          'Спокойная историческая улица Замоскворечья с посольствами, галереями и бизнес-особняками.',
    ),
    BoardTile(
      index: 9,
      name: 'Третьяковская галерея',
      shortName: 'Третьяковка',
      type: TileType.street,
      group: DistrictGroup.lightBlue,
      price: 120,
      houseCost: 50,
      rents: <int>[8, 40, 100, 300, 450, 600],
      historyNote:
          'Знаменитый музейный квартал в Лаврушинском переулке — миллионы туристов круглый год.',
    ),
    BoardTile(
      index: 10,
      name: 'ОВД «Тверской»',
      shortName: 'ПОЛИЦИЯ',
      type: TileType.jail,
      historyNote:
          'Отдел полиции в центре столицы. Если вы зашли просто по делам — это обычный визит без штрафов.',
    ),
    BoardTile(
      index: 11,
      name: 'Воробьёвы горы',
      shortName: 'Воробьёвы горы',
      type: TileType.street,
      group: DistrictGroup.pink,
      price: 140,
      houseCost: 100,
      rents: <int>[10, 50, 150, 450, 625, 750],
      historyNote:
          'Знаменитая смотровая площадка, канатная дорога через Москву-реку и зелёный заказник.',
    ),
    BoardTile(
      index: 12,
      name: 'МОЭСК и сети 5G',
      shortName: 'Энерго и 5G',
      type: TileType.utility,
      price: 150,
      historyNote:
          'Энергосистема и сверхскоростная цифровая сеть мегаполиса.',
    ),
    BoardTile(
      index: 13,
      name: 'МГУ им. Ломоносова',
      shortName: 'МГУ',
      type: TileType.street,
      group: DistrictGroup.pink,
      price: 140,
      houseCost: 100,
      rents: <int>[10, 50, 150, 450, 625, 750],
      historyNote:
          'Главное здание МГУ и научно-технологическая долина на Воробьёвых горах.',
    ),
    BoardTile(
      index: 14,
      name: 'Парк Горького',
      shortName: 'Парк Горького',
      type: TileType.street,
      group: DistrictGroup.pink,
      price: 160,
      houseCost: 100,
      rents: <int>[12, 60, 180, 500, 700, 900],
      historyNote:
          'Центральный парк культуры и отдыха на Крымской набережной: спорт, лектории и летние фестивали.',
    ),
    BoardTile(
      index: 15,
      name: 'МЦК «Лужники»',
      shortName: 'МЦК Лужники',
      type: TileType.transport,
      price: 200,
      rents: <int>[25, 50, 100, 200],
      historyNote:
          'Крупный пересадочный узел Московского центрального кольца рядом с главным стадионом страны.',
    ),
    BoardTile(
      index: 16,
      name: 'Старый Арбат',
      shortName: 'Старый Арбат',
      type: TileType.street,
      group: DistrictGroup.orange,
      price: 180,
      houseCost: 100,
      rents: <int>[14, 70, 200, 550, 750, 950],
      historyNote:
          'Легендарная пешеходная улица с театром Вахтангова, сувенирами и уличными музыкантами.',
    ),
    BoardTile(
      index: 17,
      name: 'Мэрия Москвы',
      shortName: 'Мэрия Москвы',
      type: TileType.chest,
      historyNote:
          'Решения Правительства Москвы: субсидии малому бизнесу, благоустройство и городские тендеры.',
    ),
    BoardTile(
      index: 18,
      name: 'Новый Арбат',
      shortName: 'Новый Арбат',
      type: TileType.street,
      group: DistrictGroup.orange,
      price: 180,
      houseCost: 100,
      rents: <int>[14, 70, 200, 550, 750, 950],
      historyNote:
          'Знаменитые высотки-книжки, торгово-развлекательные центры и круглосуточный деловой трафик.',
    ),
    BoardTile(
      index: 19,
      name: 'Пушкинская площадь',
      shortName: 'Пушкинская пл.',
      type: TileType.street,
      group: DistrictGroup.orange,
      price: 200,
      houseCost: 100,
      rents: <int>[16, 80, 220, 600, 800, 1000],
      historyNote:
          'Сердце Бульварного кольца и точка пересечения главных линий московского метро.',
    ),
    BoardTile(
      index: 20,
      name: 'Парк «Зарядье»',
      shortName: 'ЗАРЯДЬЕ',
      type: TileType.freeParking,
      historyNote:
          'Парящий мост над Москвой-рекой и ландшафтный парк у стен Кремля. Бесплатная парковка и отдых.',
    ),
    BoardTile(
      index: 21,
      name: 'Проспект Мира',
      shortName: 'Проспект Мира',
      type: TileType.street,
      group: DistrictGroup.red,
      price: 220,
      houseCost: 150,
      rents: <int>[18, 90, 250, 700, 875, 1050],
      historyNote:
          'Широкая северная магистраль столицы с ботаническим садом «Аптекарский огород» и деловыми кварталами.',
    ),
    BoardTile(
      index: 22,
      name: 'Газета «Вечерняя Москва»',
      shortName: 'Вечерняя Москва',
      type: TileType.chance,
      historyNote:
          'Экстренный выпуск новостей столицы: новые станции метро, биржевые сводки и премии инвесторам.',
    ),
    BoardTile(
      index: 23,
      name: 'ВДНХ',
      shortName: 'ВДНХ',
      type: TileType.street,
      group: DistrictGroup.red,
      price: 220,
      houseCost: 150,
      rents: <int>[18, 90, 250, 700, 875, 1050],
      historyNote:
          'Крупнейший выставочный, музейный и рекреационный комплекс Москвы с павильонами и фонтанами.',
    ),
    BoardTile(
      index: 24,
      name: 'Останкинская башня',
      shortName: 'Останкино',
      type: TileType.street,
      group: DistrictGroup.red,
      price: 240,
      houseCost: 150,
      rents: <int>[20, 100, 300, 750, 925, 1100],
      historyNote:
          'Главная телебашня России высотой 540 метров со смотровой площадкой и панорамным рестораном.',
    ),
    BoardTile(
      index: 25,
      name: 'Аэроэкспресс Шереметьево',
      shortName: 'Аэроэкспресс',
      type: TileType.transport,
      price: 200,
      rents: <int>[25, 50, 100, 200],
      historyNote:
          'Скоростное сообщение между Белорусским вокзалом и международным аэропортом Шереметьево.',
    ),
    BoardTile(
      index: 26,
      name: 'Садовое кольцо',
      shortName: 'Садовое кольцо',
      type: TileType.street,
      group: DistrictGroup.yellow,
      price: 260,
      houseCost: 150,
      rents: <int>[22, 110, 330, 800, 975, 1150],
      historyNote:
          'Ключевое транспортное и деловое кольцо Москвы с престижными офисами и историческими высотками.',
    ),
    BoardTile(
      index: 27,
      name: 'Кутузовский проспект',
      shortName: 'Кутузовский пр.',
      type: TileType.street,
      group: DistrictGroup.yellow,
      price: 260,
      houseCost: 150,
      rents: <int>[22, 110, 330, 800, 975, 1150],
      historyNote:
          'Парадный западный проспект с Триумфальной аркой, сталинскими домами и выездом на Рублёвку.',
    ),
    BoardTile(
      index: 28,
      name: 'Мосводоканал',
      shortName: 'Мосводоканал',
      type: TileType.utility,
      price: 150,
      historyNote:
          'Крупнейшая водная компания столицы, обеспечивающая миллионный мегаполис чистой водой.',
    ),
    BoardTile(
      index: 29,
      name: 'Большой театр',
      shortName: 'Большой театр',
      type: TileType.street,
      group: DistrictGroup.yellow,
      price: 280,
      houseCost: 150,
      rents: <int>[24, 120, 360, 850, 1025, 1200],
      historyNote:
          'Театральная площадь и главная оперно-балетная сцена страны с мировой известностью.',
    ),
    BoardTile(
      index: 30,
      name: 'Патруль ДПС (Инспекция)',
      shortName: 'ПАТРУЛЬ!',
      type: TileType.goToJail,
      historyNote:
          'Выездная проверка ГИБДД на Садовом кольце. Направляйтесь в ОВД «Тверской» без бонуса за круг.',
    ),
    BoardTile(
      index: 31,
      name: 'Тверская улица',
      shortName: 'ул. Тверская',
      type: TileType.street,
      group: DistrictGroup.green,
      price: 300,
      houseCost: 200,
      rents: <int>[26, 130, 390, 900, 1100, 1275],
      historyNote:
          'Главная улица столицы с флагманскими магазинами, отелями и престижными бизнес-центрами.',
    ),
    BoardTile(
      index: 32,
      name: 'Патриаршие пруды',
      shortName: 'Патриаршие',
      type: TileType.street,
      group: DistrictGroup.green,
      price: 300,
      houseCost: 200,
      rents: <int>[26, 130, 390, 900, 1100, 1275],
      historyNote:
          'Самый модный гастрономический и жилой квартал центра Москвы вокруг тихого пруда.',
    ),
    BoardTile(
      index: 33,
      name: 'Мэрия Москвы',
      shortName: 'Мэрия Москвы',
      type: TileType.chest,
      historyNote:
          'Муниципальные программы поддержки инвесторов, налоговые вычеты и столичные премии.',
    ),
    BoardTile(
      index: 34,
      name: 'Москва-Сити',
      shortName: 'Москва-Сити',
      type: TileType.street,
      group: DistrictGroup.green,
      price: 320,
      houseCost: 200,
      rents: <int>[28, 150, 450, 1000, 1200, 1400],
      historyNote:
          'Международный деловой центр небоскрёбов на Пресненской набережной — столица финансов и IT.',
    ),
    BoardTile(
      index: 35,
      name: 'Северный речной вокзал',
      shortName: 'Речной вокзал',
      type: TileType.transport,
      price: 200,
      rents: <int>[25, 50, 100, 200],
      historyNote:
          'Отреставрированный шедевр архитектуры на Химкинском водохранилище — порт пяти морей.',
    ),
    BoardTile(
      index: 36,
      name: 'Газета «Вечерняя Москва»',
      shortName: 'Вечерняя Москва',
      type: TileType.chance,
      historyNote:
          'Аналитика столичного рынка недвижимости: новые деловые проекты и градостроительные новости.',
    ),
    BoardTile(
      index: 37,
      name: 'Красная площадь',
      shortName: 'Красная пл.',
      type: TileType.street,
      group: DistrictGroup.darkBlue,
      price: 350,
      houseCost: 200,
      rents: <int>[35, 175, 500, 1100, 1300, 1500],
      historyNote:
          'Главная площадь страны с ГУМом, Историческим музеем и собором Василия Блаженного.',
    ),
    BoardTile(
      index: 38,
      name: 'Утилизационный сбор',
      shortName: 'Сбор 100 млн',
      type: TileType.tax,
      taxAmount: 100,
      historyNote:
          'Городской экологический и инфраструктурный сбор на модернизацию транспорта.',
    ),
    BoardTile(
      index: 39,
      name: 'Московский Кремль',
      shortName: 'Кремль',
      type: TileType.street,
      group: DistrictGroup.darkBlue,
      price: 400,
      houseCost: 200,
      rents: <int>[50, 200, 600, 1400, 1700, 2000],
      historyNote:
          'Самый престижный и узнаваемый архитектурный ансамбль России, основанный в 1147 году.',
    ),
  ];

  static const List<EventCard> chanceCards = <EventCard>[
    EventCard(
      id: 'mch_1',
      deck: DeckType.chance,
      title: 'Прорыв на Московской бирже',
      description:
          'Акции вашего столичного холдинга выросли! Банк начисляет дивиденды +150 млн.',
      effectType: EventEffectType.cashDelta,
      amount: 150,
    ),
    EventCard(
      id: 'mch_2',
      deck: DeckType.chance,
      title: 'Премия «Инвестор года»',
      description:
          '«Вечерняя Москва» назвала ваш проект лучшим в столице. Получите +50 млн.',
      effectType: EventEffectType.cashDelta,
      amount: 50,
    ),
    EventCard(
      id: 'mch_3',
      deck: DeckType.chance,
      title: 'На старт: Въезд в Москву!',
      description: 'Отправляйтесь на стартовую клетку и получите 200 млн.',
      effectType: EventEffectType.moveToTile,
      targetTile: 0,
    ),
    EventCard(
      id: 'mch_4',
      deck: DeckType.chance,
      title: 'Деловая встреча в Москва-Сити',
      description:
          'Проедьте до небоскрёбов Москва-Сити (если пересечёте Старт — +200 млн).',
      effectType: EventEffectType.moveToTile,
      targetTile: 34,
    ),
    EventCard(
      id: 'mch_5',
      deck: DeckType.chance,
      title: 'Культурная прогулка в Кремль',
      description: 'Отправляйтесь прямо на клетку «Московский Кремль».',
      effectType: EventEffectType.moveToTile,
      targetTile: 39,
    ),
    EventCard(
      id: 'mch_6',
      deck: DeckType.chance,
      title: 'Поездка на «Сапсане»',
      description:
          'Проедьте до Ленинградского вокзала (при прохождении Старта получите 200 млн).',
      effectType: EventEffectType.moveToTile,
      targetTile: 5,
    ),
    EventCard(
      id: 'mch_7',
      deck: DeckType.chance,
      title: 'Перекрытие на Садовом кольце',
      description: 'Пришлось объезжать пробку — вернитесь на 3 клетки назад.',
      effectType: EventEffectType.moveRelative,
      amount: -3,
    ),
    EventCard(
      id: 'mch_8',
      deck: DeckType.chance,
      title: 'Штраф за выделенную полосу',
      description:
          'Камеры ЦОДД зафиксировали выезд на полосу А. Оплатите штраф 15 млн.',
      effectType: EventEffectType.cashDelta,
      amount: -15,
    ),
    EventCard(
      id: 'mch_9',
      deck: DeckType.chance,
      title: 'Нарушение парковки в центре',
      description: 'Эвакуация автомобиля на спецстоянку обошлась в 40 млн.',
      effectType: EventEffectType.cashDelta,
      amount: -40,
    ),
    EventCard(
      id: 'mch_10',
      deck: DeckType.chance,
      title: 'Реконструкция фасадов в центре',
      description:
          'Приведите витрины к единому дизайн-коду Москвы: 25 млн за каждый филиал и 100 млн за каждый бизнес-центр.',
      effectType: EventEffectType.repairs,
      amount: 25,
      secondaryAmount: 100,
    ),
    EventCard(
      id: 'mch_11',
      deck: DeckType.chance,
      title: 'Визитка столичного адвоката',
      description:
          'Юридическая защита: позволяет бесплатно покинуть ОВД «Тверской».',
      effectType: EventEffectType.jailFreeCard,
    ),
    EventCard(
      id: 'mch_12',
      deck: DeckType.chance,
      title: 'Внеплановая проверка документов',
      description:
          'Обнаружены нарушения в лицензии. Немедленно отправляйтесь в ОВД «Тверской»!',
      effectType: EventEffectType.goToJail,
    ),
  ];

  static const List<EventCard> chestCards = <EventCard>[
    EventCard(
      id: 'mcc_1',
      deck: DeckType.chest,
      title: 'Грант «Технополис Москва»',
      description:
          'Ваш проект получил поддержку Правительства Москвы. Получите +200 млн.',
      effectType: EventEffectType.cashDelta,
      amount: 200,
    ),
    EventCard(
      id: 'mcc_2',
      deck: DeckType.chest,
      title: 'Пик продаж в центре',
      description:
          'Высокий туристический поток принёс вашим объектам +120 млн прибыли.',
      effectType: EventEffectType.cashDelta,
      amount: 120,
    ),
    EventCard(
      id: 'mcc_3',
      deck: DeckType.chest,
      title: 'Фестиваль «Московские сезоны»',
      description:
          'Участие в ярмарке на Манежной площади принесло +80 млн чистой прибыли.',
      effectType: EventEffectType.cashDelta,
      amount: 80,
    ),
    EventCard(
      id: 'mcc_4',
      deck: DeckType.chest,
      title: 'День города Москвы!',
      description:
          'Вы стали главным спонсором праздника — каждый соперник переводит вам по 30 млн.',
      effectType: EventEffectType.collectFromEachPlayer,
      amount: 30,
    ),
    EventCard(
      id: 'mcc_5',
      deck: DeckType.chest,
      title: 'Налоговый вычет для ИТ и бизнеса',
      description: 'ФНС вернула переплату по декларации: +50 млн.',
      effectType: EventEffectType.cashDelta,
      amount: 50,
    ),
    EventCard(
      id: 'mcc_6',
      deck: DeckType.chest,
      title: 'Грант для технопарка МГУ',
      description: 'Инвестируйте 50 млн в студенческие стартапы.',
      effectType: EventEffectType.cashDelta,
      amount: -50,
    ),
    EventCard(
      id: 'mcc_7',
      deck: DeckType.chest,
      title: 'Благоустройство набережной',
      description:
          'Перечислите 75 млн на подсветку и велодорожки Москвы-реки.',
      effectType: EventEffectType.cashDelta,
      amount: -75,
    ),
    EventCard(
      id: 'mcc_8',
      deck: DeckType.chest,
      title: 'Подготовка к зимнему сезону',
      description:
          'Сервисное обслуживание зданий: 40 млн за каждый филиал и 115 млн за каждый бизнес-центр.',
      effectType: EventEffectType.repairs,
      amount: 40,
      secondaryAmount: 115,
    ),
    EventCard(
      id: 'mcc_9',
      deck: DeckType.chest,
      title: 'Абонемент корпоративного юриста',
      description:
          'Позволяет сразу урегулировать вопросы в ОВД «Тверской» без оплаты штрафа.',
      effectType: EventEffectType.jailFreeCard,
    ),
    EventCard(
      id: 'mcc_10',
      deck: DeckType.chest,
      title: 'Рейд дорожного патруля',
      description:
          'Вы задержаны до выяснения обстоятельств. Отправляйтесь в ОВД «Тверской»!',
      effectType: EventEffectType.goToJail,
    ),
    EventCard(
      id: 'mcc_11',
      deck: DeckType.chest,
      title: 'Зелёная волна по Тверской',
      description: 'Промчитесь ко «Въезду в Москву» и получите 200 млн.',
      effectType: EventEffectType.moveToTile,
      targetTile: 0,
    ),
  ];

  List<BoardTile> tilesInGroup(DistrictGroup group) =>
      tiles.where((t) => t.group == group).toList(growable: false);
}
