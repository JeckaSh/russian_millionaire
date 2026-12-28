import 'package:flutter/material.dart';

import 'game_board_map.dart';
import 'player.dart';

enum MultiplayerStatus {
  idle,
  connecting,
  inLobby,
  inMatch,
  error,
}

class LobbySlot {
  const LobbySlot({
    required this.slotId,
    required this.name,
    required this.isBot,
    required this.isHost,
    required this.colorValue,
    required this.token,
    this.peerId,
    this.difficulty = BotDifficulty.normal,
  });

  factory LobbySlot.fromJson(Map<String, dynamic> json) {
    final tokenIdx = (json['token'] as int?) ?? 0;
    final diffIdx = (json['difficulty'] as int?) ?? BotDifficulty.normal.index;
    return LobbySlot(
      slotId: json['slotId'] as String,
      peerId: json['peerId'] as String?,
      name: json['name'] as String,
      isBot: (json['isBot'] as bool?) ?? false,
      isHost: (json['isHost'] as bool?) ?? false,
      colorValue: json['colorValue'] as int,
      token: TokenKind.values[tokenIdx.clamp(0, TokenKind.values.length - 1)],
      difficulty: BotDifficulty
          .values[diffIdx.clamp(0, BotDifficulty.values.length - 1)],
    );
  }

  final String slotId;
  final String? peerId;
  final String name;
  final bool isBot;
  final bool isHost;
  final int colorValue;
  final TokenKind token;
  final BotDifficulty difficulty;

  Color get color => Color(colorValue);

  LobbySlot copyWith({
    String? name,
    bool? isBot,
    int? colorValue,
    TokenKind? token,
    BotDifficulty? difficulty,
  }) {
    return LobbySlot(
      slotId: slotId,
      peerId: peerId,
      name: name ?? this.name,
      isBot: isBot ?? this.isBot,
      isHost: isHost,
      colorValue: colorValue ?? this.colorValue,
      token: token ?? this.token,
      difficulty: difficulty ?? this.difficulty,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'slotId': slotId,
        'peerId': peerId,
        'name': name,
        'isBot': isBot,
        'isHost': isHost,
        'colorValue': colorValue,
        'token': token.index,
        'difficulty': difficulty.index,
      };
}

class RemotePlayerAction {
  const RemotePlayerAction({
    required this.type,
    this.tileIndex,
    this.amount,
    this.payload,
  });

  factory RemotePlayerAction.fromJson(Map<String, dynamic> json) {
    return RemotePlayerAction(
      type: (json['action'] as String?) ?? '',
      tileIndex: json['tileIndex'] as int?,
      amount: json['amount'] as int?,
      payload: json['payload'] as Map<String, dynamic>?,
    );
  }

  final String type;
  final int? tileIndex;
  final int? amount;
  final Map<String, dynamic>? payload;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': type,
        if (tileIndex != null) 'tileIndex': tileIndex,
        if (amount != null) 'amount': amount,
        if (payload != null) 'payload': payload,
      };
}

class PublicRoomListing {
  const PublicRoomListing({
    required this.roomCode,
    required this.hostPeerId,
    required this.hostName,
    required this.currentPlayers,
    required this.humanPlayers,
    required this.maxPlayers,
    required this.updatedAtMs,
    this.boardId = GameBoardId.bely,
  });

  factory PublicRoomListing.fromJson(Map<String, dynamic> json) {
    return PublicRoomListing(
      roomCode: (json['roomCode'] as String?) ?? '',
      hostPeerId: (json['hostPeerId'] as String?) ?? '',
      hostName: (json['hostName'] as String?) ?? 'Игрок',
      currentPlayers: (json['currentPlayers'] as int?) ?? 1,
      humanPlayers: (json['humanPlayers'] as int?) ?? 1,
      maxPlayers: (json['maxPlayers'] as int?) ?? 4,
      updatedAtMs: (json['updatedAtMs'] as int?) ?? 0,
      boardId: GameBoardId.fromCode(json['boardId'] as String?),
    );
  }

  final String roomCode;
  final String hostPeerId;
  final String hostName;
  final int currentPlayers;
  final int humanPlayers;
  final int maxPlayers;
  final int updatedAtMs;
  final GameBoardId boardId;

  bool get hasOpenSeat => currentPlayers < maxPlayers;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'roomCode': roomCode,
        'hostPeerId': hostPeerId,
        'hostName': hostName,
        'currentPlayers': currentPlayers,
        'humanPlayers': humanPlayers,
        'maxPlayers': maxPlayers,
        'updatedAtMs': updatedAtMs,
        'boardId': boardId.code,
      };
}
