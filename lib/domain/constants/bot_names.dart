import 'dart:math';

/// City-independent pool of bot names for single-player, pass-and-play,
/// and online multiplayer lobbies.
const List<String> kDefaultBotNames = <String>[
  'Акула Бизнеса',
  'Барон Капитала',
  'Виктор Деловой',
  'Граф Дивиденд',
  'Денис Стартапер',
  'Елена Аудит',
  'Жанна Биржа',
  'Захар Подряд',
  'Игорь Инвестор',
  'Капитан Риск',
  'Лариса Активы',
  'Максим Облигация',
  'Магнат Удачный',
  'Надежда Профит',
  'Олег Девелопер',
  'Павел Логистик',
  'Рантье Семён',
  'Рита Тендер',
  'Сергей Монополия',
  'Софья Франшиза',
  'Тарас Залог',
  'Татьяна Бюджет',
  'Ульяна Холдинг',
  'Фёдор Фьючерс',
  'Харизма Кэш',
  'Царь Аукциона',
  'Шеф Концерна',
  'Эдуард Маркет',
  'Юлия Контракт',
  'Ярослав Капитал',
  'Брокер Аркадий',
  'Меценат Борис',
  'Коммерсант Глеб',
  'Финансист Дарья',
  'Аналитик Ксения',
  'Продюсер Лев',
];

/// Picks a random unused bot name from [kDefaultBotNames].
String pickRandomBotName({
  Iterable<String> usedNames = const <String>[],
  Random? random,
  String fallback = 'ИИ-игрок',
}) {
  final used =
      usedNames.map((n) => n.trim()).where((n) => n.isNotEmpty).toSet();
  final available = kDefaultBotNames
      .where((name) => !used.contains(name))
      .toList(growable: false);
  if (available.isEmpty) {
    return fallback;
  }
  final rng = random ?? Random();
  return available[rng.nextInt(available.length)];
}
