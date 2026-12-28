import 'custom_board_map.dart';
import 'game_board_map.dart';

/// Maps a classic or themed custom board to its Switch-style 3D diorama asset.
String resolveBoardCenterArtAssetPath({
  required GameBoardId boardId,
  CustomBoardMap? customBoard,
}) {
  if (customBoard != null) {
    final hay = '${customBoard.styleKeywords} ${customBoard.cityTitle}'
        .toLowerCase();
    if (_matchesAny(hay, const <String>[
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
    ])) {
      return 'assets/images/boards/space_center.jpg';
    }
    if (_matchesAny(hay, const <String>[
      'кибер',
      'неон',
      'футур',
      'cyber',
      'neon',
      'sci-fi',
      '2099',
    ])) {
      return 'assets/images/boards/cyberpunk_center.jpg';
    }
    if (_matchesAny(hay, const <String>[
      'средн',
      'рыцар',
      'замок',
      'корол',
      'меч',
      'дракон',
      'фэнтез',
      'маг',
      'авалон',
      'medieval',
    ])) {
      return 'assets/images/boards/medieval_center.jpg';
    }
    if (_matchesAny(hay, const <String>[
      'пират',
      'корабл',
      'остров',
      'сокровищ',
      'кариб',
      'тортуг',
      'pirate',
      'архипелаг',
    ])) {
      return 'assets/images/boards/pirates_center.jpg';
    }
    if (_matchesAny(hay, const <String>[
      'курорт',
      'пляж',
      'море',
      'отель',
      'отпуск',
      'солнц',
      'юг',
      'ривьер',
      'resort',
    ])) {
      return 'assets/images/boards/resort_center.jpg';
    }
    return 'assets/images/boards/modern_city_center.jpg';
  }

  return boardId == GameBoardId.moscow
      ? 'assets/images/boards/moscow_center.jpg'
      : 'assets/images/boards/bely_center.jpg';
}

bool _matchesAny(String text, List<String> needles) {
  for (final n in needles) {
    if (text.contains(n)) return true;
  }
  return false;
}
