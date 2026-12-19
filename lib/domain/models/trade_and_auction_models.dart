import 'package:flutter/material.dart';

class AuctionState {
  const AuctionState({
    required this.tileIndex,
    required this.participantIds,
    required this.passedIds,
    required this.currentBidderId,
    this.currentBid = 0,
    this.highestBidderId,
  });

  factory AuctionState.fromJson(Map<String, dynamic> json) {
    final participants =
        (json['participantIds'] as List<dynamic>? ?? <dynamic>[])
            .cast<String>();
    final passed = (json['passedIds'] as List<dynamic>? ?? <dynamic>[])
        .cast<String>()
        .toSet();
    return AuctionState(
      tileIndex: (json['tileIndex'] as int?) ?? 0,
      participantIds: participants,
      passedIds: passed,
      currentBidderId: (json['currentBidderId'] as String?) ??
          (participants.isNotEmpty ? participants.first : ''),
      currentBid: (json['currentBid'] as int?) ?? 0,
      highestBidderId: json['highestBidderId'] as String?,
    );
  }

  final int tileIndex;
  final List<String> participantIds;
  final Set<String> passedIds;
  final String currentBidderId;
  final int currentBid;
  final String? highestBidderId;

  int get minimumNextBid => currentBid <= 0 ? 10 : currentBid + 10;

  List<String> get activeBidderIds =>
      participantIds.where((id) => !passedIds.contains(id)).toList();

  AuctionState copyWith({
    Set<String>? passedIds,
    String? currentBidderId,
    int? currentBid,
    String? highestBidderId,
  }) {
    return AuctionState(
      tileIndex: tileIndex,
      participantIds: participantIds,
      passedIds: passedIds ?? this.passedIds,
      currentBidderId: currentBidderId ?? this.currentBidderId,
      currentBid: currentBid ?? this.currentBid,
      highestBidderId: highestBidderId ?? this.highestBidderId,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'tileIndex': tileIndex,
        'participantIds': participantIds,
        'passedIds': passedIds.toList(),
        'currentBidderId': currentBidderId,
        'currentBid': currentBid,
        'highestBidderId': highestBidderId,
      };
}

class TradeOffer {
  const TradeOffer({
    required this.proposerId,
    required this.recipientId,
    this.offeredTileIndices = const <int>[],
    this.requestedTileIndices = const <int>[],
    this.offeredCash = 0,
    this.requestedCash = 0,
    this.offeredJailCards = 0,
    this.requestedJailCards = 0,
    this.counterRound = 0,
  });

  factory TradeOffer.fromJson(Map<String, dynamic> json) {
    return TradeOffer(
      proposerId: (json['proposerId'] as String?) ?? '',
      recipientId: (json['recipientId'] as String?) ?? '',
      offeredTileIndices:
          (json['offeredTileIndices'] as List<dynamic>? ?? <dynamic>[])
              .cast<int>(),
      requestedTileIndices:
          (json['requestedTileIndices'] as List<dynamic>? ?? <dynamic>[])
              .cast<int>(),
      offeredCash: (json['offeredCash'] as int?) ?? 0,
      requestedCash: (json['requestedCash'] as int?) ?? 0,
      offeredJailCards: (json['offeredJailCards'] as int?) ?? 0,
      requestedJailCards: (json['requestedJailCards'] as int?) ?? 0,
      counterRound: (json['counterRound'] as int?) ?? 0,
    );
  }

  final String proposerId;
  final String recipientId;
  final List<int> offeredTileIndices;
  final List<int> requestedTileIndices;
  final int offeredCash;
  final int requestedCash;
  final int offeredJailCards;
  final int requestedJailCards;
  final int counterRound;

  bool get hasAnyAssetsOrCash =>
      offeredTileIndices.isNotEmpty ||
      requestedTileIndices.isNotEmpty ||
      offeredCash > 0 ||
      requestedCash > 0 ||
      offeredJailCards > 0 ||
      requestedJailCards > 0;

  bool get isPureCashOnly =>
      offeredTileIndices.isEmpty &&
      requestedTileIndices.isEmpty &&
      offeredJailCards == 0 &&
      requestedJailCards == 0;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'proposerId': proposerId,
        'recipientId': recipientId,
        'offeredTileIndices': offeredTileIndices,
        'requestedTileIndices': requestedTileIndices,
        'offeredCash': offeredCash,
        'requestedCash': requestedCash,
        'offeredJailCards': offeredJailCards,
        'requestedJailCards': requestedJailCards,
        'counterRound': counterRound,
      };
}

enum MortgageTransferSource {
  trade,
  bankruptcy,
}

class PendingMortgageTransfer {
  const PendingMortgageTransfer({
    required this.ownerId,
    required this.tileIndex,
    required this.source,
  });

  factory PendingMortgageTransfer.fromJson(Map<String, dynamic> json) {
    final srcIdx = (json['source'] as int?) ?? 0;
    return PendingMortgageTransfer(
      ownerId: (json['ownerId'] as String?) ?? '',
      tileIndex: (json['tileIndex'] as int?) ?? 0,
      source: MortgageTransferSource.values[
          srcIdx.clamp(0, MortgageTransferSource.values.length - 1)],
    );
  }

  final String ownerId;
  final int tileIndex;
  final MortgageTransferSource source;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'ownerId': ownerId,
        'tileIndex': tileIndex,
        'source': source.index,
      };
}

enum ConsoleBannerTone {
  info(Color(0xFF38BDF8), Icons.bolt_rounded),
  auction(Color(0xFFF59E0B), Icons.gavel_rounded),
  monopoly(Color(0xFFFBBF24), Icons.workspace_premium_rounded),
  deal(Color(0xFF10B981), Icons.handshake_rounded),
  alert(Color(0xFFEF4444), Icons.local_police_rounded);

  const ConsoleBannerTone(this.color, this.icon);

  final Color color;
  final IconData icon;
}

class ConsoleBannerEvent {
  const ConsoleBannerEvent({
    required this.seq,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.tone,
  });

  factory ConsoleBannerEvent.fromJson(Map<String, dynamic> json) {
    final toneIdx = (json['tone'] as int?) ?? 0;
    return ConsoleBannerEvent(
      seq: (json['seq'] as int?) ?? 0,
      tag: (json['tag'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      subtitle: (json['subtitle'] as String?) ?? '',
      tone: ConsoleBannerTone
          .values[toneIdx.clamp(0, ConsoleBannerTone.values.length - 1)],
    );
  }

  final int seq;
  final String tag;
  final String title;
  final String subtitle;
  final ConsoleBannerTone tone;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'seq': seq,
        'tag': tag,
        'title': title,
        'subtitle': subtitle,
        'tone': tone.index,
      };
}

class TurnOrderRollOffState {
  const TurnOrderRollOffState({
    this.round = 1,
    required this.pendingRollerIds,
    this.isRolling = false,
    this.rollsByPlayer = const <String, List<int>>{},
    this.lastDiceTextByPlayer = const <String, String>{},
    this.finalOrderIds = const <String>[],
  });

  factory TurnOrderRollOffState.fromJson(Map<String, dynamic> json) {
    final rawRolls =
        json['rollsByPlayer'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final parsedRolls = <String, List<int>>{
      for (final entry in rawRolls.entries)
        entry.key: (entry.value as List<dynamic>? ?? <dynamic>[]).cast<int>(),
    };

    final rawDiceText = json['lastDiceTextByPlayer'] as Map<String, dynamic>? ??
        <String, dynamic>{};
    final parsedDiceText = <String, String>{
      for (final entry in rawDiceText.entries)
        entry.key: entry.value.toString(),
    };

    return TurnOrderRollOffState(
      round: (json['round'] as int?) ?? 1,
      pendingRollerIds:
          (json['pendingRollerIds'] as List<dynamic>? ?? <dynamic>[])
              .cast<String>(),
      isRolling: (json['isRolling'] as bool?) ?? false,
      rollsByPlayer: parsedRolls,
      lastDiceTextByPlayer: parsedDiceText,
      finalOrderIds:
          (json['finalOrderIds'] as List<dynamic>? ?? <dynamic>[])
              .cast<String>(),
    );
  }

  final int round;
  final List<String> pendingRollerIds;
  final bool isRolling;
  final Map<String, List<int>> rollsByPlayer;
  final Map<String, String> lastDiceTextByPlayer;
  final List<String> finalOrderIds;

  String? get activeRollerId =>
      pendingRollerIds.isEmpty ? null : pendingRollerIds.first;

  bool get isComplete => finalOrderIds.isNotEmpty;

  TurnOrderRollOffState copyWith({
    int? round,
    List<String>? pendingRollerIds,
    bool? isRolling,
    Map<String, List<int>>? rollsByPlayer,
    Map<String, String>? lastDiceTextByPlayer,
    List<String>? finalOrderIds,
  }) {
    return TurnOrderRollOffState(
      round: round ?? this.round,
      pendingRollerIds: pendingRollerIds ?? this.pendingRollerIds,
      isRolling: isRolling ?? this.isRolling,
      rollsByPlayer: rollsByPlayer ?? this.rollsByPlayer,
      lastDiceTextByPlayer: lastDiceTextByPlayer ?? this.lastDiceTextByPlayer,
      finalOrderIds: finalOrderIds ?? this.finalOrderIds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'round': round,
        'pendingRollerIds': pendingRollerIds,
        'isRolling': isRolling,
        'rollsByPlayer': rollsByPlayer,
        'lastDiceTextByPlayer': lastDiceTextByPlayer,
        'finalOrderIds': finalOrderIds,
      };
}

class CameraFocusEvent {
  const CameraFocusEvent({
    required this.seq,
    required this.tileIndex,
    required this.reason,
    this.zoom = 1.85,
    this.holdSeconds = 1.0,
  });

  factory CameraFocusEvent.fromJson(Map<String, dynamic> json) {
    return CameraFocusEvent(
      seq: (json['seq'] as int?) ?? 0,
      tileIndex: (json['tileIndex'] as int?) ?? 0,
      reason: (json['reason'] as String?) ?? '',
      zoom: (json['zoom'] as num?)?.toDouble() ?? 1.85,
      holdSeconds: (json['holdSeconds'] as num?)?.toDouble() ?? 1.0,
    );
  }

  final int seq;
  final int tileIndex;
  final String reason;
  final double zoom;
  final double holdSeconds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'seq': seq,
        'tileIndex': tileIndex,
        'reason': reason,
        'zoom': zoom,
        'holdSeconds': holdSeconds,
      };
}

enum InvestorTileHeat {
  highDangerEnemy,
  monopolyKey,
  yourAsset,
}
