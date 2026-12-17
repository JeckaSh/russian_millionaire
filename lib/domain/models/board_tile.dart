import 'package:flutter/material.dart';

enum TileType {
  start,
  street,
  transport,
  utility,
  tax,
  chance,
  chest,
  jail,
  freeParking,
  goToJail,
}

enum DistrictGroup {
  brown(Color(0xFF8D6E63), 'Эко-зона и пригород'),
  lightBlue(Color(0xFF0EA5E9), 'Жилые кварталы'),
  pink(Color(0xFFEC4899), 'Образование и ритейл'),
  orange(Color(0xFFF97316), 'Культура и досуг'),
  red(Color(0xFFEF4444), 'Деловой центр'),
  yellow(Color(0xFFEAB308), 'Знаковые места'),
  green(Color(0xFF10B981), 'Мемориальный маршрут'),
  darkBlue(Color(0xFF2563EB), 'Туристический кластер');

  const DistrictGroup(this.color, this.title);

  final Color color;
  final String title;
}

class BoardTile {
  const BoardTile({
    required this.index,
    required this.name,
    required this.shortName,
    required this.type,
    required this.historyNote,
    this.group,
    this.price = 0,
    this.houseCost = 0,
    this.rents = const <int>[],
    this.taxAmount = 0,
  });

  final int index;
  final String name;
  final String shortName;
  final TileType type;
  final String historyNote;
  final DistrictGroup? group;
  final int price;
  final int houseCost;

  /// For streets: [base, 1 branch, 2 branches, 3 branches, 4 branches, business center (5)].
  final List<int> rents;
  final int taxAmount;

  bool get isPurchasable =>
      type == TileType.street ||
      type == TileType.transport ||
      type == TileType.utility;

  int get mortgageValue => price ~/ 2;

  int get mortgageTransferFee =>
      price <= 0 ? 0 : (mortgageValue * 0.1).round().clamp(1, price);

  int get unmortgageCost => mortgageValue + mortgageTransferFee;
}

class PropertyState {
  const PropertyState({
    required this.tileIndex,
    this.ownerId,
    this.level = 0,
    this.isMortgaged = false,
  });

  factory PropertyState.fromJson(Map<String, dynamic> json) {
    return PropertyState(
      tileIndex: json['tileIndex'] as int,
      ownerId: json['ownerId'] as String?,
      level: (json['level'] as int?) ?? 0,
      isMortgaged: (json['isMortgaged'] as bool?) ?? false,
    );
  }

  final int tileIndex;
  final String? ownerId;

  /// 0 = no buildings, 1..4 = филиалы, 5 = бизнес-центр.
  final int level;
  final bool isMortgaged;

  PropertyState copyWith({
    String? ownerId,
    bool clearOwner = false,
    int? level,
    bool? isMortgaged,
  }) {
    return PropertyState(
      tileIndex: tileIndex,
      ownerId: clearOwner ? null : (ownerId ?? this.ownerId),
      level: level ?? this.level,
      isMortgaged: isMortgaged ?? this.isMortgaged,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'tileIndex': tileIndex,
        'ownerId': ownerId,
        'level': level,
        'isMortgaged': isMortgaged,
      };
}
