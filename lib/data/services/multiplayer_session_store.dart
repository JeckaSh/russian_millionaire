import 'dart:convert';

import '../../domain/models/multiplayer_models.dart';
import 'web_platform_bridge.dart';

class MultiplayerSessionRecord {
  const MultiplayerSessionRecord({
    required this.roomCode,
    required this.peerId,
    required this.isHost,
    required this.inMatch,
    required this.nickname,
    required this.maxPlayers,
    required this.slots,
    required this.peerToPlayerId,
    required this.savedAtMs,
    this.isSpectator = false,
    this.isPublicRoom = false,
    this.localPlayerId,
    this.lastSnapshot,
  });

  factory MultiplayerSessionRecord.fromJson(Map<String, dynamic> json) {
    final rawSlots = (json['slots'] as List<dynamic>? ?? <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(LobbySlot.fromJson)
        .toList();
    final rawPeerMap =
        json['peerToPlayerId'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final peerMap = <String, String>{
      for (final entry in rawPeerMap.entries)
        entry.key: entry.value.toString(),
    };

    return MultiplayerSessionRecord(
      roomCode: (json['roomCode'] as String?) ?? '',
      peerId: (json['peerId'] as String?) ?? '',
      isHost: (json['isHost'] as bool?) ?? false,
      isSpectator: (json['isSpectator'] as bool?) ?? false,
      isPublicRoom: (json['isPublicRoom'] as bool?) ?? false,
      inMatch: (json['inMatch'] as bool?) ?? false,
      nickname: (json['nickname'] as String?) ?? 'Игрок',
      maxPlayers: (json['maxPlayers'] as int?) ?? 4,
      slots: rawSlots,
      peerToPlayerId: peerMap,
      localPlayerId: json['localPlayerId'] as String?,
      lastSnapshot: json['lastSnapshot'] as Map<String, dynamic>?,
      savedAtMs: (json['savedAtMs'] as int?) ?? 0,
    );
  }

  final String roomCode;
  final String peerId;
  final bool isHost;
  final bool isSpectator;
  final bool isPublicRoom;
  final bool inMatch;
  final String nickname;
  final int maxPlayers;
  final List<LobbySlot> slots;
  final Map<String, String> peerToPlayerId;
  final String? localPlayerId;
  final Map<String, dynamic>? lastSnapshot;
  final int savedAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'roomCode': roomCode,
        'peerId': peerId,
        'isHost': isHost,
        'isSpectator': isSpectator,
        'isPublicRoom': isPublicRoom,
        'inMatch': inMatch,
        'nickname': nickname,
        'maxPlayers': maxPlayers,
        'slots': slots.map((s) => s.toJson()).toList(),
        'peerToPlayerId': peerToPlayerId,
        'localPlayerId': localPlayerId,
        'lastSnapshot': lastSnapshot,
        'savedAtMs': savedAtMs,
      };
}

abstract class MultiplayerSessionStore {
  MultiplayerSessionRecord? load();

  void save(MultiplayerSessionRecord record);

  void clear();
}

class WebSessionStorageMultiplayerStore implements MultiplayerSessionStore {
  const WebSessionStorageMultiplayerStore();

  static const String storageKey = 'bely_monopoly_mp_session_v1';

  @override
  MultiplayerSessionRecord? load() {
    final raw = webPlatformBridge.readSessionStorage(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return MultiplayerSessionRecord.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  @override
  void save(MultiplayerSessionRecord record) {
    try {
      webPlatformBridge.writeSessionStorage(
        storageKey,
        jsonEncode(record.toJson()),
      );
    } catch (_) {}
  }

  @override
  void clear() {
    webPlatformBridge.removeSessionStorage(storageKey);
  }
}

class InMemoryMultiplayerSessionStore implements MultiplayerSessionStore {
  MultiplayerSessionRecord? _record;

  @override
  MultiplayerSessionRecord? load() {
    final r = _record;
    if (r == null) return null;
    // Round-trip through JSON to mirror real browser sessionStorage semantics
    return MultiplayerSessionRecord.fromJson(
      jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>,
    );
  }

  @override
  void save(MultiplayerSessionRecord record) {
    _record = MultiplayerSessionRecord.fromJson(
      jsonDecode(jsonEncode(record.toJson())) as Map<String, dynamic>,
    );
  }

  @override
  void clear() {
    _record = null;
  }
}
