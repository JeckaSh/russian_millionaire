import 'board_tile.dart';
import 'player.dart';

class NetWorthRoundPoint {
  const NetWorthRoundPoint({
    required this.round,
    required this.netWorthByPlayer,
  });

  factory NetWorthRoundPoint.fromJson(Map<String, dynamic> json) {
    final rawMap =
        json['netWorthByPlayer'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final parsed = <String, int>{
      for (final entry in rawMap.entries)
        entry.key: (entry.value as num?)?.toInt() ?? 0,
    };
    return NetWorthRoundPoint(
      round: (json['round'] as int?) ?? 1,
      netWorthByPlayer: parsed,
    );
  }

  final int round;
  final Map<String, int> netWorthByPlayer;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'round': round,
        'netWorthByPlayer': netWorthByPlayer,
      };
}

class MostProfitableStreetSummary {
  const MostProfitableStreetSummary({
    required this.tile,
    required this.totalRentCollected,
    this.owner,
  });

  final BoardTile tile;
  final int totalRentCollected;
  final Player? owner;
}
