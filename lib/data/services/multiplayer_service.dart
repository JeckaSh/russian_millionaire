import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../domain/constants/bot_names.dart';
import '../../domain/models/custom_board_map.dart';
import '../../domain/models/game_board_map.dart';
import '../../domain/models/game_rules_config.dart';
import '../../domain/models/multiplayer_models.dart';
import '../../domain/models/player.dart';
import '../../ui/features/game/view_models/game_view_model.dart';
import 'multiplayer_session_store.dart';
import 'room_invite_helper.dart';
import 'room_transport.dart';

class MultiplayerService extends ChangeNotifier with WidgetsBindingObserver {
  MultiplayerService({
    RoomTransportFactory? transportFactory,
    MultiplayerSessionStore? sessionStore,
    DateTime Function()? clock,
    Random? random,
    this.joinTimeout = const Duration(seconds: 14),
    this.sessionRestoreMaxAge = const Duration(seconds: 65),
  })  : _transportFactory = transportFactory ?? MqttWsRoomTransport.new,
        _sessionStore =
            sessionStore ?? const WebSessionStorageMultiplayerStore(),
        _clock = clock ?? DateTime.now,
        _random = random ?? Random() {
    _peerId = 'peer_${_generateHexId(10)}';
    try {
      WidgetsBinding.instance.addObserver(this);
      _lifecycleObserverAttached = true;
    } catch (_) {
      // Plain Dart unit tests without WidgetsFlutterBinding
    }
  }

  static const int maxSupportedPlayers = 6;
  static const String publicDirectoryChannel = 'public_lobby_index_v1';
  static const Duration publicRoomTtl = Duration(seconds: 22);

  static const List<int> _palette = <int>[
    0xFFE53935,
    0xFF1E88E5,
    0xFF43A047,
    0xFFFB8C00,
    0xFF8E24AA,
    0xFF00ACC1,
  ];

  final RoomTransportFactory _transportFactory;
  final MultiplayerSessionStore _sessionStore;
  final DateTime Function() _clock;
  final Random _random;
  final Duration joinTimeout;
  final Duration sessionRestoreMaxAge;

  late String _peerId;
  String get peerId => _peerId;
  bool _lifecycleObserverAttached = false;

  RoomTransport? _transport;
  StreamSubscription<Map<String, dynamic>>? _transportSub;
  StreamSubscription<int>? _relayCountSub;
  RoomTransport? _directoryTransport;
  StreamSubscription<Map<String, dynamic>>? _directorySub;
  final Map<String, PublicRoomListing> _discoveredPublicRooms =
      <String, PublicRoomListing>{};
  bool _isDiscoveringPublicRooms = false;
  Timer? _lobbyHeartbeatTimer;
  Timer? _sessionTouchTimer;
  Completer<bool>? _joinCompleter;
  bool _sawRecentHostRoomActivity = false;
  int _lastRelayCount = 0;
  String _lastNickname = 'Игрок';
  Map<String, dynamic>? _latestMatchSnapshot;

  GameViewModel? _attachedViewModel;

  MultiplayerStatus _status = MultiplayerStatus.idle;
  MultiplayerStatus get status => _status;

  bool _isHost = false;
  bool get isHost => _isHost;

  bool _isSpectator = false;
  bool get isSpectator => _isSpectator;

  bool _isPublicRoom = false;
  bool get isPublicRoom => _isPublicRoom;

  final Set<String> _spectatorPeers = <String>{};
  int _spectatorCount = 0;
  int get spectatorCount => _isHost ? _spectatorPeers.length : _spectatorCount;

  bool get isDiscoveringPublicRooms => _isDiscoveringPublicRooms;

  /// Active public rooms announced on the directory relay channel with open seats.
  List<PublicRoomListing> get publicRooms {
    final nowMs = _clock().millisecondsSinceEpoch;
    final fresh = _discoveredPublicRooms.values
        .where(
          (r) =>
              r.hasOpenSeat &&
              r.roomCode != _roomCode &&
              (nowMs - r.updatedAtMs) <= publicRoomTtl.inMilliseconds,
        )
        .toList();
    fresh.sort((a, b) {
      final cmpSeats = b.currentPlayers.compareTo(a.currentPlayers);
      if (cmpSeats != 0) return cmpSeats;
      return b.updatedAtMs.compareTo(a.updatedAtMs);
    });
    return List<PublicRoomListing>.unmodifiable(fresh);
  }

  String? _roomCode;
  String? get roomCode => _roomCode;

  /// Direct shareable invite URL (`https://.../?room=123456`) for the active room.
  String? get activeInviteUrl => _roomCode == null
      ? null
      : RoomInviteLinkHelper.buildInviteUrl(_roomCode!);

  int _maxPlayers = 4;
  int get maxPlayers => _maxPlayers;

  GameBoardId _boardId = GameBoardId.bely;
  GameBoardId get boardId => _boardId;
  GameBoardPreset get boardPreset => GameBoardPreset.byId(_boardId);

  CustomBoardMap? _customBoard;
  CustomBoardMap? get customBoard => _customBoard;
  String get activeBoardTitle =>
      _customBoard?.cityTitle ?? boardPreset.cityTitle;

  List<LobbySlot> _slots = <LobbySlot>[];
  List<LobbySlot> get slots => List<LobbySlot>.unmodifiable(_slots);

  static const String defaultInactivityKickMessage =
      'Вы были исключены из сетевой игры за отсутствие активности в течение 60 секунд. Управление передано ИИ.';

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _kickedNoticeMessage;
  String? get kickedNoticeMessage => _kickedNoticeMessage;

  void clearKickedNotice() {
    if (_kickedNoticeMessage != null) {
      _kickedNoticeMessage = null;
      _safeNotify();
    }
  }

  bool get isTransportConnected => _transport?.isConnected ?? false;
  int get connectedRelayCount => _transport?.connectedRelayCount ?? 0;

  final Map<String, String> _peerToPlayerId = <String, String>{};
  int _nextSlotCounter = 1;
  bool _disposed = false;

  bool get canAddBot =>
      _isHost &&
      _status == MultiplayerStatus.inLobby &&
      _slots.length < _maxPlayers;

  bool get canStartMatch =>
      _isHost &&
      _status == MultiplayerStatus.inLobby &&
      _slots.length >= 2 &&
      _slots.length <= _maxPlayers;

  void attachViewModel(GameViewModel viewModel) {
    _attachedViewModel = viewModel;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      resumeConnection();
    }
  }

  /// Wakes up dropped WebSocket relays after phone screen lock or app switch
  /// (e.g. returning from Telegram/WhatsApp after sharing the 6-digit code).
  void resumeConnection() {
    final t = _transport;
    if (t == null ||
        (_status != MultiplayerStatus.inLobby &&
            _status != MultiplayerStatus.inMatch &&
            _status != MultiplayerStatus.connecting)) {
      return;
    }
    t.ensureConnected();
    _syncStateAfterReconnect();
    _safeNotify();
  }

  void _syncStateAfterReconnect() {
    final t = _transport;
    if (t == null || !t.isConnected) return;

    if (_isHost) {
      if (_status == MultiplayerStatus.inLobby) {
        _broadcastLobbyState();
      } else if (_status == MultiplayerStatus.inMatch) {
        final vm = _attachedViewModel;
        if (vm != null) {
          _broadcastGameSnapshot(vm.exportMultiplayerSnapshot());
        }
      }
    } else if (_status == MultiplayerStatus.inMatch) {
      t.send(<String, dynamic>{
        'type': 'sync_request',
        'senderPeerId': peerId,
      });
    }
  }

  void _attachTransportListeners(RoomTransport transport) {
    _lastRelayCount = 0;
    _transportSub = transport.messages.listen(_onMessageReceived);
    _relayCountSub = transport.relayCountChanges.listen((count) {
      final wasDisconnected = _lastRelayCount == 0 && count > 0;
      final gainedNewRelay = count > _lastRelayCount;
      _lastRelayCount = count;
      if (wasDisconnected || (gainedNewRelay && _isHost)) {
        _syncStateAfterReconnect();
      }
      _safeNotify();
    });
  }

  void clearError() {
    if (_errorMessage != null || _status == MultiplayerStatus.error) {
      _errorMessage = null;
      if (_status == MultiplayerStatus.error) {
        _status = MultiplayerStatus.idle;
      }
      _safeNotify();
    }
  }

  String _generateSixDigitCode() {
    final code = 100000 + _random.nextInt(900000);
    return code.toString();
  }

  String _generateHexId(int length) {
    const chars = '0123456789abcdef';
    return List<String>.generate(
      length,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }

  Future<String?> createRoom({
    required String hostNickname,
    int initialMaxPlayers = 4,
    bool isPublic = false,
    GameBoardId boardId = GameBoardId.bely,
    CustomBoardMap? customBoard,
    String? fixedRoomCodeForTest,
  }) async {
    await leaveRoom(silent: true);

    final effectiveBoard = customBoard?.baseTemplateId ??
        (GameBoardPreset.byId(boardId).isAvailable
            ? boardId
            : GameBoardId.bely);
    final code = fixedRoomCodeForTest ?? _generateSixDigitCode();
    _status = MultiplayerStatus.connecting;
    _isHost = true;
    _isSpectator = false;
    _isPublicRoom = isPublic;
    _boardId = effectiveBoard;
    _customBoard = customBoard;
    _roomCode = code;
    _maxPlayers = initialMaxPlayers.clamp(2, maxSupportedPlayers);
    _errorMessage = null;
    _safeNotify();

    final transport = _transportFactory();
    _transport = transport;
    _attachTransportListeners(transport);

    try {
      await transport.connect(code);
      _lastRelayCount = transport.connectedRelayCount;

      _nextSlotCounter = 1;
      final cleanedHostName =
          hostNickname.trim().isEmpty ? 'Игрок' : hostNickname.trim();
      _lastNickname = cleanedHostName;
      _slots = <LobbySlot>[
        LobbySlot(
          slotId: 'slot_0',
          peerId: peerId,
          name: cleanedHostName,
          isBot: false,
          isHost: true,
          colorValue: _palette[0],
          token: TokenKind.car,
        ),
      ];

      _status = MultiplayerStatus.inLobby;
      if (_isPublicRoom) {
        await _ensureDirectoryTransportConnected();
      }
      _broadcastLobbyState();
      _startLobbyHeartbeat();
      _startSessionTouchTimer();
      _persistActiveSession();
      _safeNotify();
      return code;
    } catch (e) {
      await _cleanupTransport();
      _status = MultiplayerStatus.error;
      _errorMessage =
          'Не удалось создать комнату: проверьте интернет-соединение.';
      _safeNotify();
      return null;
    }
  }

  Future<bool> joinRoom({
    required String code,
    required String nickname,
  }) async {
    final normalized = code.replaceAll(RegExp(r'\s+|-'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(normalized)) {
      _status = MultiplayerStatus.error;
      _errorMessage = 'Введите корректный 6-значный код комнаты.';
      _safeNotify();
      return false;
    }

    await leaveRoom(silent: true);

    _status = MultiplayerStatus.connecting;
    _isHost = false;
    _roomCode = normalized;
    _errorMessage = null;
    _slots = <LobbySlot>[];
    _sawRecentHostRoomActivity = false;
    _safeNotify();

    final transport = _transportFactory();
    _transport = transport;
    _attachTransportListeners(transport);

    Timer? retryTimer;
    try {
      await transport.connect(normalized);
      _lastRelayCount = transport.connectedRelayCount;

      final completer = Completer<bool>();
      _joinCompleter = completer;

      final cleanedName = nickname.trim().isEmpty ? 'Игрок' : nickname.trim();
      _lastNickname = cleanedName;
      _sendJoinRequest(cleanedName);

      // Periodic retries handle broker subscribe jitter & host returning from messenger
      retryTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
        if (!completer.isCompleted && _transport != null) {
          _transport!.ensureConnected();
          if (_transport!.isConnected) {
            _sendJoinRequest(cleanedName);
          }
        }
      });

      final joined = await completer.future.timeout(
        joinTimeout,
        onTimeout: () => false,
      );
      retryTimer.cancel();

      if (!joined) {
        final fallbackMsg = _sawRecentHostRoomActivity
            ? 'Комната $normalized найдена, но телефон ведущего сейчас свёрнут '
                'или заблокирован. Откройте экран игры у ведущего и повторите вход.'
            : 'Комната $normalized не найдена или ведущий уже закрыл её.';
        final msg = _errorMessage ?? fallbackMsg;
        await _cleanupTransport();
        _status = MultiplayerStatus.error;
        _errorMessage = msg;
        _safeNotify();
        return false;
      }

      _startSessionTouchTimer();
      _persistActiveSession();
      return true;
    } catch (_) {
      retryTimer?.cancel();
      await _cleanupTransport();
      _status = MultiplayerStatus.error;
      _errorMessage =
          'Не удалось подключиться к серверу комнат. Проверьте сеть.';
      _safeNotify();
      return false;
    } finally {
      retryTimer?.cancel();
      _joinCompleter = null;
    }
  }

  void _sendJoinRequest(String nickname) {
    _transport?.send(<String, dynamic>{
      'type': 'join_request',
      'senderPeerId': peerId,
      'nickname': nickname,
    });
  }

  void _sendSpectateRequest() {
    _transport?.send(<String, dynamic>{
      'type': 'spectate_request',
      'senderPeerId': peerId,
    });
  }

  /// Connects to an existing 6-digit room in Big-Screen / TV Spectator mode
  /// (`isSpectator == true`): renders the full live board, dice, banners, and
  /// analytics without occupying a player seat. Works both in Lobby and mid-match!
  Future<bool> joinAsSpectator({required String code}) async {
    final normalized = code.replaceAll(RegExp(r'\s+|-'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(normalized)) {
      _status = MultiplayerStatus.error;
      _errorMessage = 'Введите корректный 6-значный код комнаты.';
      _safeNotify();
      return false;
    }

    await leaveRoom(silent: true);

    _status = MultiplayerStatus.connecting;
    _isHost = false;
    _isSpectator = true;
    _roomCode = normalized;
    _errorMessage = null;
    _slots = <LobbySlot>[];
    _sawRecentHostRoomActivity = false;
    _safeNotify();

    final transport = _transportFactory();
    _transport = transport;
    _attachTransportListeners(transport);

    Timer? retryTimer;
    try {
      await transport.connect(normalized);
      _lastRelayCount = transport.connectedRelayCount;

      final completer = Completer<bool>();
      _joinCompleter = completer;

      _sendSpectateRequest();

      retryTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
        if (!completer.isCompleted && _transport != null) {
          _transport!.ensureConnected();
          if (_transport!.isConnected) {
            _sendSpectateRequest();
          }
        }
      });

      final joined = await completer.future.timeout(
        joinTimeout,
        onTimeout: () => false,
      );
      retryTimer.cancel();

      if (!joined) {
        final msg = _errorMessage ??
            'Комната $normalized не найдена или ведущий уже закрыл её.';
        await _cleanupTransport();
        _isSpectator = false;
        _status = MultiplayerStatus.error;
        _errorMessage = msg;
        _safeNotify();
        return false;
      }

      _startSessionTouchTimer();
      _persistActiveSession();
      return true;
    } catch (_) {
      retryTimer?.cancel();
      await _cleanupTransport();
      _isSpectator = false;
      _status = MultiplayerStatus.error;
      _errorMessage =
          'Не удалось подключиться к серверу комнат. Проверьте сеть.';
      _safeNotify();
      return false;
    } finally {
      retryTimer?.cancel();
      _joinCompleter = null;
    }
  }

  /// Toggles whether the Host's active lobby is advertised in the public rooms index.
  Future<void> setPublicRoom(bool value) async {
    if (!_isHost || _status != MultiplayerStatus.inLobby) return;
    if (_isPublicRoom == value) return;
    _isPublicRoom = value;
    _persistActiveSession();
    _safeNotify();

    if (value) {
      await _ensureDirectoryTransportConnected();
      _syncPublicDirectoryListing();
    } else {
      _publishPublicRoomUnlist(clearRetained: true);
    }
  }

  /// Starts listening to the public rooms directory channel and requests active
  /// open lobbies from all currently online hosts.
  Future<void> startPublicRoomsDiscovery() async {
    _isDiscoveringPublicRooms = true;
    _pruneStalePublicRooms();
    await _ensureDirectoryTransportConnected();
    if (_disposed || !_isDiscoveringPublicRooms) return;
    _directoryTransport?.send(<String, dynamic>{
      'type': 'directory_query',
      'senderPeerId': peerId,
    });
    _safeNotify();
  }

  /// Refreshes the public rooms list by pruning stale entries and querying relays.
  Future<void> refreshPublicRooms() async {
    _pruneStalePublicRooms();
    _safeNotify();
    await _ensureDirectoryTransportConnected();
    _directoryTransport?.ensureConnected();
    _directoryTransport?.send(<String, dynamic>{
      'type': 'directory_query',
      'senderPeerId': peerId,
    });
  }

  Future<void> stopPublicRoomsDiscovery() async {
    _isDiscoveringPublicRooms = false;
    if (!(_isHost && _isPublicRoom && _status == MultiplayerStatus.inLobby)) {
      await _cleanupDirectoryTransport();
    }
  }

  /// Joins [targetRoom] (or the fullest open room in [publicRooms]) in one click.
  Future<bool> quickJoinPublicRoom({
    required String nickname,
    PublicRoomListing? targetRoom,
  }) async {
    final candidate =
        targetRoom ?? (publicRooms.isNotEmpty ? publicRooms.first : null);
    if (candidate == null) {
      _errorMessage = 'Сейчас нет открытых комнат со свободными местами.';
      _safeNotify();
      return false;
    }
    return joinRoom(code: candidate.roomCode, nickname: nickname);
  }

  void setMaxPlayers(int value) {
    if (!_isHost || _status != MultiplayerStatus.inLobby) return;
    final clamped = value.clamp(2, maxSupportedPlayers);
    if (_maxPlayers == clamped) return;
    _maxPlayers = clamped;

    // Trim bots first if current slots exceed new maxPlayers
    while (_slots.length > _maxPlayers) {
      final lastBotIdx = _slots.lastIndexWhere((s) => s.isBot);
      if (lastBotIdx != -1) {
        _slots = List<LobbySlot>.of(_slots)..removeAt(lastBotIdx);
      } else {
        final removed = _slots.last;
        _slots = List<LobbySlot>.of(_slots)..removeLast();
        if (removed.peerId != null) {
          _transport?.send(<String, dynamic>{
            'type': 'slot_removed',
            'senderPeerId': peerId,
            'targetPeerId': removed.peerId,
            'reason': 'Ведущий уменьшил лимит игроков в комнате.',
          });
        }
      }
    }

    _reassignColors();
    _broadcastLobbyState();
    _persistActiveSession();
    _safeNotify();
  }

  bool addBot() {
    if (!canAddBot) return false;
    final botName = pickRandomBotName(
      usedNames: _slots.map((s) => s.name),
      random: _random,
      fallback: 'ИИ-игрок ${_slots.length}',
    );
    final token = _pickAvailableToken();
    final color = _pickAvailableColor();

    _slots = <LobbySlot>[
      ..._slots,
      LobbySlot(
        slotId: 'slot_${_nextSlotCounter++}',
        name: botName,
        isBot: true,
        isHost: false,
        colorValue: color,
        token: token,
      ),
    ];

    _broadcastLobbyState();
    _persistActiveSession();
    _safeNotify();
    return true;
  }

  void removeSlot(String slotId) {
    if (!_isHost || _status != MultiplayerStatus.inLobby) return;
    final idx = _slots.indexWhere((s) => s.slotId == slotId);
    if (idx == -1 || _slots[idx].isHost) return;
    final removed = _slots[idx];
    _slots = List<LobbySlot>.of(_slots)..removeAt(idx);
    _reassignColors();

    if (removed.peerId != null) {
      _transport?.send(<String, dynamic>{
        'type': 'slot_removed',
        'senderPeerId': peerId,
        'targetPeerId': removed.peerId,
        'reason': 'Ведущий освободил место в комнате.',
      });
    }

    _broadcastLobbyState();
    _persistActiveSession();
    _safeNotify();
  }

  void updateBotDifficulty(String slotId, BotDifficulty difficulty) {
    if (!_isHost || _status != MultiplayerStatus.inLobby) return;
    final idx = _slots.indexWhere((s) => s.slotId == slotId && s.isBot);
    if (idx == -1) return;
    _slots = List<LobbySlot>.of(_slots)
      ..[idx] = _slots[idx].copyWith(difficulty: difficulty);
    _broadcastLobbyState();
    _persistActiveSession();
    _safeNotify();
  }

  void updateMyToken(TokenKind token) {
    if (_status != MultiplayerStatus.inLobby) return;
    if (_isHost) {
      _applyTokenChange(peerId, token);
      _broadcastLobbyState();
      _persistActiveSession();
      _safeNotify();
    } else {
      _transport?.send(<String, dynamic>{
        'type': 'update_token',
        'senderPeerId': peerId,
        'token': token.index,
      });
    }
  }

  void updateMyNickname(String newNickname) {
    final cleaned = newNickname.trim();
    if (cleaned.isEmpty) return;
    _lastNickname = cleaned;
    if (_status != MultiplayerStatus.inLobby) return;
    if (_isHost) {
      final idx = _slots.indexWhere((s) => s.peerId == peerId);
      if (idx != -1) {
        _slots = List<LobbySlot>.of(_slots)
          ..[idx] = _slots[idx].copyWith(name: cleaned);
        _broadcastLobbyState();
        _persistActiveSession();
        _safeNotify();
      }
    } else {
      _transport?.send(<String, dynamic>{
        'type': 'update_name',
        'senderPeerId': peerId,
        'nickname': cleaned,
      });
    }
  }

  Future<bool> startMatch({
    GameRulesConfig rulesConfig = const GameRulesConfig(),
  }) async {
    final vm = _attachedViewModel;
    if (!canStartMatch || vm == null || _roomCode == null) return false;

    _lobbyHeartbeatTimer?.cancel();
    _peerToPlayerId.clear();

    final configs = <PlayerConfig>[];
    for (var i = 0; i < _slots.length; i++) {
      final slot = _slots[i];
      final pid = 'p_$i';
      if (slot.peerId != null) {
        _peerToPlayerId[slot.peerId!] = pid;
      }
      configs.add(
        PlayerConfig(
          name: slot.name,
          isBot: slot.isBot,
          colorValue: slot.colorValue,
          token: slot.token,
          difficulty: slot.difficulty,
        ),
      );
    }

    if (_isPublicRoom) {
      _publishPublicRoomUnlist(clearRetained: true);
      if (!_isDiscoveringPublicRooms) {
        await _cleanupDirectoryTransport();
      }
    }

    _status = MultiplayerStatus.inMatch;
    final myPlayerId = _peerToPlayerId[peerId] ?? 'p_0';

    // Capture initial snapshot while also wiring ongoing snapshot broadcasts
    await vm.startMultiplayerHostGame(
      configs: configs,
      roomCode: _roomCode!,
      localPlayerId: myPlayerId,
      onBroadcastSnapshot: _broadcastGameSnapshot,
      onPlayerInactivityTimeout: _handleInactivityKickOnHost,
      boardId: _boardId,
      customBoard: _customBoard,
      rulesConfig: rulesConfig,
    );

    final initialSnapshot = vm.exportMultiplayerSnapshot();
    _latestMatchSnapshot = initialSnapshot;
    _transport?.send(
      <String, dynamic>{
        'type': 'match_started',
        'senderPeerId': peerId,
        'peerToPlayerId': Map<String, String>.of(_peerToPlayerId),
        'spectatorCount': _spectatorPeers.length,
        'snapshot': initialSnapshot,
      },
      retain: true,
    );

    _startSessionTouchTimer();
    _persistActiveSession();
    _safeNotify();
    return true;
  }

  void _broadcastGameSnapshot(Map<String, dynamic> snapshot) {
    if (!_isHost || _status != MultiplayerStatus.inMatch) return;
    _latestMatchSnapshot = snapshot;
    _transport?.send(
      <String, dynamic>{
        'type': 'game_snapshot',
        'senderPeerId': peerId,
        'peerToPlayerId': Map<String, String>.of(_peerToPlayerId),
        'spectatorCount': _spectatorPeers.length,
        'snapshot': snapshot,
      },
      retain: true,
    );
    _persistActiveSession();
  }

  void _sendRemoteActionToHost(RemotePlayerAction action) {
    if (_isHost || _status != MultiplayerStatus.inMatch) return;
    _transport?.send(<String, dynamic>{
      'type': 'player_action',
      'senderPeerId': peerId,
      ...action.toJson(),
    });
  }

  void _onMessageReceived(Map<String, dynamic> msg) {
    final type = msg['type'] as String?;
    final sender = msg['senderPeerId'] as String?;
    if (type == null || sender == peerId) return;

    if (_isHost) {
      _handleMessageOnHost(type, sender, msg);
    } else {
      _handleMessageOnGuest(type, sender, msg);
    }
  }

  void _handleMessageOnHost(
    String type,
    String? sender,
    Map<String, dynamic> msg,
  ) {
    switch (type) {
      case 'join_request':
        if (sender == null) return;
        if (_status == MultiplayerStatus.inMatch) {
          // Allow seamless reconnect if this peer was already in the match
          final existingPid = _peerToPlayerId[sender];
          final vm = _attachedViewModel;
          if (existingPid != null && vm != null) {
            _transport?.send(
              <String, dynamic>{
                'type': 'match_started',
                'senderPeerId': peerId,
                'peerToPlayerId': Map<String, String>.of(_peerToPlayerId),
                'snapshot': vm.exportMultiplayerSnapshot(),
              },
              retain: true,
            );
          } else {
            _transport?.send(<String, dynamic>{
              'type': 'join_rejected',
              'senderPeerId': peerId,
              'targetPeerId': sender,
              'reason': 'Партия в этой комнате уже началась.',
            });
          }
          return;
        }

        if (_status != MultiplayerStatus.inLobby) return;

        // Already in slots? Just re-broadcast lobby state
        final existingIdx = _slots.indexWhere((s) => s.peerId == sender);
        if (existingIdx != -1) {
          _broadcastLobbyState();
          return;
        }

        if (_slots.length >= _maxPlayers) {
          _transport?.send(<String, dynamic>{
            'type': 'join_rejected',
            'senderPeerId': peerId,
            'targetPeerId': sender,
            'reason': 'Комната заполнена ($_maxPlayers/$_maxPlayers).',
          });
          return;
        }

        final rawName = (msg['nickname'] as String?)?.trim() ?? 'Гость';
        final uniqueName = _ensureUniqueName(rawName);
        _slots = <LobbySlot>[
          ..._slots,
          LobbySlot(
            slotId: 'slot_${_nextSlotCounter++}',
            peerId: sender,
            name: uniqueName,
            isBot: false,
            isHost: false,
            colorValue: _pickAvailableColor(),
            token: _pickAvailableToken(),
          ),
        ];
        _broadcastLobbyState();
        _persistActiveSession();
        _safeNotify();

      case 'sync_request':
        if (sender == null) return;
        if (_status == MultiplayerStatus.inLobby) {
          _broadcastLobbyState();
        } else if (_status == MultiplayerStatus.inMatch) {
          final vm = _attachedViewModel;
          if (vm != null &&
              (_peerToPlayerId.containsKey(sender) ||
                  _spectatorPeers.contains(sender))) {
            _broadcastGameSnapshot(vm.exportMultiplayerSnapshot());
          }
        }

      case 'spectate_request':
        if (sender == null) return;
        _spectatorPeers.add(sender);
        if (_status == MultiplayerStatus.inLobby) {
          _broadcastLobbyState();
          _safeNotify();
        } else if (_status == MultiplayerStatus.inMatch) {
          final vm = _attachedViewModel;
          if (vm != null) {
            _transport?.send(
              <String, dynamic>{
                'type': 'match_started',
                'senderPeerId': peerId,
                'peerToPlayerId': Map<String, String>.of(_peerToPlayerId),
                'spectatorCount': _spectatorPeers.length,
                'snapshot': vm.exportMultiplayerSnapshot(),
              },
              retain: true,
            );
          }
          _safeNotify();
        }

      case 'spectator_left':
        if (sender == null) return;
        if (_spectatorPeers.remove(sender)) {
          if (_status == MultiplayerStatus.inLobby) {
            _broadcastLobbyState();
          }
          _safeNotify();
        }

      case 'update_token':
        if (sender == null || _status != MultiplayerStatus.inLobby) return;
        final tokenIdx = (msg['token'] as int?) ?? 0;
        final tk =
            TokenKind.values[tokenIdx.clamp(0, TokenKind.values.length - 1)];
        _applyTokenChange(sender, tk);
        _broadcastLobbyState();
        _persistActiveSession();
        _safeNotify();

      case 'update_name':
        if (sender == null || _status != MultiplayerStatus.inLobby) return;
        final newName = (msg['nickname'] as String?)?.trim();
        if (newName == null || newName.isEmpty) return;
        final idx = _slots.indexWhere((s) => s.peerId == sender);
        if (idx != -1) {
          _slots = List<LobbySlot>.of(_slots)
            ..[idx] = _slots[idx].copyWith(name: newName);
          _broadcastLobbyState();
          _persistActiveSession();
          _safeNotify();
        }

      case 'peer_left':
        if (sender == null) return;
        if (_status == MultiplayerStatus.inLobby) {
          _slots = _slots.where((s) => s.peerId != sender).toList();
          _reassignColors();
          _broadcastLobbyState();
          _persistActiveSession();
          _safeNotify();
        } else if (_status == MultiplayerStatus.inMatch) {
          final pid = _peerToPlayerId[sender];
          if (pid != null) {
            _attachedViewModel?.convertDisconnectedPlayerToBot(pid);
          }
        }

      case 'host_migrated':
        final newHostPeer = msg['newHostPeerId'] as String?;
        final rawMap = (msg['peerToPlayerId'] as Map<String, dynamic>? ??
            <String, dynamic>{});
        if (newHostPeer != null && newHostPeer != peerId) {
          if (!rawMap.containsKey(peerId)) {
            _ejectLocalPlayerFromMatch(defaultInactivityKickMessage);
          }
        }

      case 'player_action':
        if (sender == null || _status != MultiplayerStatus.inMatch) return;
        final pid = _peerToPlayerId[sender];
        if (pid == null) return;
        final action = RemotePlayerAction.fromJson(msg);
        _attachedViewModel?.handleAuthorizedRemoteAction(pid, action);
    }
  }

  void _handleMessageOnGuest(
    String type,
    String? sender,
    Map<String, dynamic> msg,
  ) {
    switch (type) {
      case 'lobby_state':
        final sentAtMs = msg['sentAtMs'] as int?;
        if (sentAtMs != null) {
          final ageMs = DateTime.now().millisecondsSinceEpoch - sentAtMs;
          if (ageMs < 180000) {
            _sawRecentHostRoomActivity = true;
          }
        } else {
          _sawRecentHostRoomActivity = true;
        }

        final rawSlots = (msg['slots'] as List<dynamic>? ?? <dynamic>[])
            .cast<Map<String, dynamic>>();
        final parsedSlots = rawSlots.map(LobbySlot.fromJson).toList();
        final amInRoom =
            _isSpectator || parsedSlots.any((s) => s.peerId == peerId);
        if (!amInRoom) return;

        _maxPlayers =
            ((msg['maxPlayers'] as int?) ?? 4).clamp(2, maxSupportedPlayers);
        final rawCustomBoard = msg['customBoard'] as Map<String, dynamic>?;
        _customBoard = rawCustomBoard != null
            ? CustomBoardMap.fromJson(rawCustomBoard)
            : null;
        _boardId = _customBoard?.baseTemplateId ??
            GameBoardId.fromCode(msg['boardId'] as String?);
        _spectatorCount = (msg['spectatorCount'] as int?) ?? _spectatorCount;
        _slots = parsedSlots;
        _status = MultiplayerStatus.inLobby;
        if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
          _joinCompleter!.complete(true);
        }
        _persistActiveSession();
        _safeNotify();

      case 'join_rejected':
        final target = msg['targetPeerId'] as String?;
        if (target != peerId) return;
        final reason =
            (msg['reason'] as String?) ?? 'Вход в комнату отклонён.';
        _errorMessage = reason;
        if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
          _joinCompleter!.complete(false);
        } else if (_status == MultiplayerStatus.inMatch) {
          _ejectLocalPlayerFromMatch(reason);
        }

      case 'slot_removed':
        final target = msg['targetPeerId'] as String?;
        if (target != peerId) return;
        final reason =
            (msg['reason'] as String?) ?? 'Вы были исключены из комнаты.';
        _sessionStore.clear();
        leaveRoom(silent: true).then((_) {
          _status = MultiplayerStatus.error;
          _errorMessage = reason;
          _safeNotify();
        });

      case 'host_closed':
        if (_status == MultiplayerStatus.connecting) {
          // Ignore stale host_closed if still trying to join
          return;
        }
        _sessionStore.clear();
        final vm = _attachedViewModel;
        leaveRoom(silent: true).then((_) async {
          if (vm != null && vm.phase != TurnPhase.setup) {
            await vm.returnToSetup();
          }
          _status = MultiplayerStatus.error;
          _errorMessage = 'Ведущий закрыл комнату.';
          _safeNotify();
        });

      case 'player_kicked':
        final targetPeer = msg['targetPeerId'] as String?;
        final targetPlayer = msg['playerId'] as String?;
        final myLocalPid = _attachedViewModel?.localPlayerId;
        if (targetPeer != peerId &&
            (targetPlayer == null || targetPlayer != myLocalPid)) {
          return;
        }
        final reason =
            (msg['reason'] as String?) ?? defaultInactivityKickMessage;
        _ejectLocalPlayerFromMatch(reason);

      case 'host_migrated':
        final newHostPeer = msg['newHostPeerId'] as String?;
        final snapshot = msg['snapshot'] as Map<String, dynamic>?;
        final rawMap = (msg['peerToPlayerId'] as Map<String, dynamic>? ??
            <String, dynamic>{});
        if (newHostPeer == null || snapshot == null) return;

        if (_isSpectator) {
          _latestMatchSnapshot = snapshot;
          _peerToPlayerId
            ..clear()
            ..addAll(rawMap.map((k, v) => MapEntry(k, v.toString())));
          _attachedViewModel?.applyMultiplayerSnapshot(snapshot);
          _persistActiveSession();
          _safeNotify();
          return;
        }

        if (!rawMap.containsKey(peerId)) {
          _ejectLocalPlayerFromMatch(defaultInactivityKickMessage);
          return;
        }

        _latestMatchSnapshot = snapshot;
        if (newHostPeer == peerId) {
          _isHost = true;
          _status = MultiplayerStatus.inMatch;
          _peerToPlayerId
            ..clear()
            ..addAll(
              rawMap.map((k, v) => MapEntry(k, v.toString())),
            );
          _attachedViewModel?.promoteClientToMultiplayerHost(
            snapshot: snapshot,
            onBroadcastSnapshot: _broadcastGameSnapshot,
            onPlayerInactivityTimeout: _handleInactivityKickOnHost,
          );
          _persistActiveSession();
          _safeNotify();
        } else {
          _peerToPlayerId
            ..clear()
            ..addAll(
              rawMap.map((k, v) => MapEntry(k, v.toString())),
            );
          _attachedViewModel?.applyMultiplayerSnapshot(snapshot);
          _persistActiveSession();
        }

      case 'match_started':
        final rawMap = (msg['peerToPlayerId'] as Map<String, dynamic>? ??
            <String, dynamic>{});
        final snapshot = msg['snapshot'] as Map<String, dynamic>?;
        _spectatorCount = (msg['spectatorCount'] as int?) ?? _spectatorCount;

        if (_isSpectator) {
          _peerToPlayerId
            ..clear()
            ..addAll(rawMap.map((k, v) => MapEntry(k, v.toString())));
          _latestMatchSnapshot = snapshot;
          _status = MultiplayerStatus.inMatch;
          if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
            _joinCompleter!.complete(true);
          }
          _attachedViewModel?.configureMultiplayerSpectator(
            roomCode: _roomCode ?? '',
            initialSnapshot: snapshot,
          );
          _startSessionTouchTimer();
          _persistActiveSession();
          _safeNotify();
          return;
        }

        final myPid = rawMap[peerId] as String?;
        if (myPid == null) return;
        _peerToPlayerId
          ..clear()
          ..addAll(rawMap.map((k, v) => MapEntry(k, v.toString())));
        _latestMatchSnapshot = snapshot;
        _status = MultiplayerStatus.inMatch;
        if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
          _joinCompleter!.complete(true);
        }
        _attachedViewModel?.configureMultiplayerClient(
          roomCode: _roomCode ?? '',
          localPlayerId: myPid,
          onSendRemoteAction: _sendRemoteActionToHost,
          initialSnapshot: snapshot,
        );
        _startSessionTouchTimer();
        _persistActiveSession();
        _safeNotify();

      case 'game_snapshot':
        final snapshot = msg['snapshot'] as Map<String, dynamic>?;
        if (snapshot == null) return;
        _spectatorCount = (msg['spectatorCount'] as int?) ?? _spectatorCount;
        final rawMap = msg['peerToPlayerId'] as Map<String, dynamic>?;
        if (rawMap != null) {
          _peerToPlayerId
            ..clear()
            ..addAll(rawMap.map((k, v) => MapEntry(k, v.toString())));
        }

        if (_isSpectator) {
          _latestMatchSnapshot = snapshot;
          if (_status != MultiplayerStatus.inMatch) {
            _status = MultiplayerStatus.inMatch;
            if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
              _joinCompleter!.complete(true);
            }
            _attachedViewModel?.configureMultiplayerSpectator(
              roomCode: _roomCode ?? '',
              initialSnapshot: snapshot,
            );
            _startSessionTouchTimer();
          } else {
            _attachedViewModel?.applyMultiplayerSnapshot(snapshot);
          }
          _persistActiveSession();
          _safeNotify();
          return;
        }

        if (_status != MultiplayerStatus.inMatch) {
          // In case match_started was missed during brief mobile tab switch,
          // recover directly from game_snapshot's peerToPlayerId map!
          final myPid = rawMap?[peerId] as String?;
          if (myPid != null) {
            _latestMatchSnapshot = snapshot;
            _status = MultiplayerStatus.inMatch;
            if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
              _joinCompleter!.complete(true);
            }
            _attachedViewModel?.configureMultiplayerClient(
              roomCode: _roomCode ?? '',
              localPlayerId: myPid,
              onSendRemoteAction: _sendRemoteActionToHost,
              initialSnapshot: snapshot,
            );
            _startSessionTouchTimer();
            _persistActiveSession();
            _safeNotify();
          }
          return;
        }
        // If Host removed our peerId from active human peers (e.g. AFK kick), eject cleanly
        if (rawMap != null && !rawMap.containsKey(peerId)) {
          _ejectLocalPlayerFromMatch(defaultInactivityKickMessage);
          return;
        }
        _latestMatchSnapshot = snapshot;
        _attachedViewModel?.applyMultiplayerSnapshot(snapshot);
        _persistActiveSession();
    }
  }

  Future<void> _handleInactivityKickOnHost(String timedOutPlayerId) async {
    if (!_isHost || _status != MultiplayerStatus.inMatch) return;
    final vm = _attachedViewModel;
    if (vm == null) return;

    // Case 1: A remote Guest exceeded 60s of inactivity
    if (timedOutPlayerId != vm.localPlayerId) {
      String? kickedPeerId;
      for (final entry in _peerToPlayerId.entries) {
        if (entry.value == timedOutPlayerId) {
          kickedPeerId = entry.key;
          break;
        }
      }
      if (kickedPeerId != null) {
        _peerToPlayerId.remove(kickedPeerId);
      }

      _transport?.send(<String, dynamic>{
        'type': 'player_kicked',
        'senderPeerId': peerId,
        'targetPeerId': kickedPeerId,
        'playerId': timedOutPlayerId,
        'reason': defaultInactivityKickMessage,
      });

      vm.convertDisconnectedPlayerToBot(
        timedOutPlayerId,
        isInactivityKick: true,
      );
      return;
    }

    // Case 2: The Host themselves exceeded 60s of inactivity
    _peerToPlayerId.remove(peerId);

    if (_peerToPlayerId.isNotEmpty) {
      // Hand over Host authority to the next connected human player so the match continues!
      final newHostPeerId = _peerToPlayerId.keys.first;
      vm.convertDisconnectedPlayerToBot(
        timedOutPlayerId,
        isInactivityKick: true,
        scheduleBotActions: false,
      );
      final migratedSnapshot = vm.exportMultiplayerSnapshot();
      _transport?.send(
        <String, dynamic>{
          'type': 'host_migrated',
          'senderPeerId': peerId,
          'newHostPeerId': newHostPeerId,
          'kickedPlayerId': timedOutPlayerId,
          'peerToPlayerId': Map<String, String>.of(_peerToPlayerId),
          'snapshot': migratedSnapshot,
        },
        retain: true,
      );
      await _ejectLocalPlayerFromMatch(defaultInactivityKickMessage);
    } else {
      // No other humans remain in the room — close room and eject AFK host
      if (_transport != null && _transport!.isConnected) {
        _transport!.send(
          <String, dynamic>{
            'type': 'host_closed',
            'senderPeerId': peerId,
          },
          clearRetained: true,
        );
      }
      await _ejectLocalPlayerFromMatch(defaultInactivityKickMessage);
    }
  }

  Future<void> _ejectLocalPlayerFromMatch(String reason) async {
    _lobbyHeartbeatTimer?.cancel();
    _lobbyHeartbeatTimer = null;
    _sessionTouchTimer?.cancel();
    _sessionTouchTimer = null;
    _sessionStore.clear();

    await _cleanupTransport();

    _isHost = false;
    _roomCode = null;
    _slots = <LobbySlot>[];
    _peerToPlayerId.clear();
    _latestMatchSnapshot = null;
    _sawRecentHostRoomActivity = false;
    _lastRelayCount = 0;

    final vm = _attachedViewModel;
    if (vm != null && vm.phase != TurnPhase.setup) {
      await vm.returnToSetup();
    }

    _status = MultiplayerStatus.error;
    _errorMessage = reason;
    _kickedNoticeMessage = reason;
    _safeNotify();
  }

  void _applyTokenChange(String targetPeerId, TokenKind desiredToken) {
    final idx = _slots.indexWhere((s) => s.peerId == targetPeerId);
    if (idx == -1) return;
    _slots = List<LobbySlot>.of(_slots)
      ..[idx] = _slots[idx].copyWith(token: desiredToken);
  }

  String _ensureUniqueName(String candidate) {
    final existing = _slots.map((s) => s.name).toSet();
    if (!existing.contains(candidate)) return candidate;
    var suffix = 2;
    while (existing.contains('$candidate $suffix')) {
      suffix++;
    }
    return '$candidate $suffix';
  }

  int _pickAvailableColor() {
    final used = _slots.map((s) => s.colorValue).toSet();
    for (final c in _palette) {
      if (!used.contains(c)) return c;
    }
    return _palette[_slots.length % _palette.length];
  }

  TokenKind _pickAvailableToken() {
    final used = _slots.map((s) => s.token).toSet();
    for (final tk in TokenKind.values) {
      if (!used.contains(tk)) return tk;
    }
    return TokenKind.values[_slots.length % TokenKind.values.length];
  }

  void _reassignColors() {
    _slots = <LobbySlot>[
      for (var i = 0; i < _slots.length; i++)
        _slots[i].copyWith(colorValue: _palette[i % _palette.length]),
    ];
  }

  void _broadcastLobbyState() {
    if (!_isHost || _status != MultiplayerStatus.inLobby) return;
    _transport?.send(
      <String, dynamic>{
        'type': 'lobby_state',
        'senderPeerId': peerId,
        'boardId': _boardId.code,
        'customBoard': _customBoard?.toJson(),
        'maxPlayers': _maxPlayers,
        'spectatorCount': _spectatorPeers.length,
        'sentAtMs': _clock().millisecondsSinceEpoch,
        'slots': _slots.map((s) => s.toJson()).toList(),
      },
      retain: true,
    );
    _syncPublicDirectoryListing();
  }

  void _startLobbyHeartbeat() {
    _lobbyHeartbeatTimer?.cancel();
    _lobbyHeartbeatTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_isHost && _status == MultiplayerStatus.inLobby) {
        _transport?.ensureConnected();
        _directoryTransport?.ensureConnected();
        _broadcastLobbyState();
      }
    });
  }

  Future<void> _ensureDirectoryTransportConnected() async {
    if (_disposed) return;
    if (_directoryTransport != null && _directoryTransport!.isConnected) {
      return;
    }
    await _cleanupDirectoryTransport();
    final dt = _transportFactory();
    _directoryTransport = dt;
    _directorySub = dt.messages.listen(_onDirectoryMessageReceived);
    try {
      await dt.connect(publicDirectoryChannel);
    } catch (_) {
      await _cleanupDirectoryTransport();
    }
  }

  Future<void> _cleanupDirectoryTransport() async {
    final sub = _directorySub;
    _directorySub = null;
    sub?.cancel().then((_) {}, onError: (_) {});

    final dt = _directoryTransport;
    _directoryTransport = null;
    if (dt != null) {
      await dt.disconnect();
      dt.dispose();
    }
  }

  void _syncPublicDirectoryListing() {
    if (!_isHost || !_isPublicRoom || _roomCode == null) return;
    if (_status != MultiplayerStatus.inLobby || _slots.length >= _maxPlayers) {
      _publishPublicRoomUnlist(clearRetained: true);
      return;
    }
    final dt = _directoryTransport;
    if (dt == null || !dt.isConnected) return;

    final hostName = _slots.isNotEmpty ? _slots.first.name : _lastNickname;
    final listing = PublicRoomListing(
      roomCode: _roomCode!,
      hostPeerId: peerId,
      hostName: hostName,
      currentPlayers: _slots.length,
      humanPlayers: _slots.where((s) => !s.isBot).length,
      maxPlayers: _maxPlayers,
      updatedAtMs: _clock().millisecondsSinceEpoch,
      boardId: _boardId,
    );
    dt.send(
      <String, dynamic>{
        'type': 'room_announce',
        'senderPeerId': peerId,
        'room': listing.toJson(),
      },
      retain: true,
    );
  }

  void _publishPublicRoomUnlist({bool clearRetained = false}) {
    final code = _roomCode;
    final dt = _directoryTransport;
    if (code == null || dt == null || !dt.isConnected) return;
    dt.send(
      <String, dynamic>{
        'type': 'room_unlist',
        'senderPeerId': peerId,
        'roomCode': code,
      },
      clearRetained: clearRetained,
    );
  }

  void _pruneStalePublicRooms() {
    final nowMs = _clock().millisecondsSinceEpoch;
    _discoveredPublicRooms.removeWhere(
      (_, r) =>
          !r.hasOpenSeat ||
          (nowMs - r.updatedAtMs) > publicRoomTtl.inMilliseconds,
    );
  }

  void _onDirectoryMessageReceived(Map<String, dynamic> msg) {
    final type = msg['type'] as String?;
    final sender = msg['senderPeerId'] as String?;
    if (type == null || sender == peerId) return;

    switch (type) {
      case 'directory_query':
        if (_isHost &&
            _isPublicRoom &&
            _status == MultiplayerStatus.inLobby &&
            _slots.length < _maxPlayers) {
          _syncPublicDirectoryListing();
        }
      case 'room_announce':
        final rawRoom = msg['room'] as Map<String, dynamic>?;
        if (rawRoom == null) return;
        final parsed = PublicRoomListing.fromJson(rawRoom);
        if (!RegExp(r'^\d{6}$').hasMatch(parsed.roomCode)) return;
        final stamped = PublicRoomListing(
          roomCode: parsed.roomCode,
          hostPeerId: parsed.hostPeerId,
          hostName: parsed.hostName,
          currentPlayers: parsed.currentPlayers,
          humanPlayers: parsed.humanPlayers,
          maxPlayers: parsed.maxPlayers,
          updatedAtMs: _clock().millisecondsSinceEpoch,
        );
        if (stamped.hasOpenSeat) {
          _discoveredPublicRooms[stamped.roomCode] = stamped;
        } else {
          _discoveredPublicRooms.remove(stamped.roomCode);
        }
        _safeNotify();
      case 'room_unlist':
        final code = msg['roomCode'] as String?;
        if (code != null && _discoveredPublicRooms.remove(code) != null) {
          _safeNotify();
        }
    }
  }

  void _startSessionTouchTimer() {
    _sessionTouchTimer?.cancel();
    _sessionTouchTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_disposed) {
        _sessionTouchTimer?.cancel();
        _sessionTouchTimer = null;
        return;
      }
      if (_status == MultiplayerStatus.inLobby ||
          _status == MultiplayerStatus.inMatch) {
        _persistActiveSession();
      } else {
        _sessionTouchTimer?.cancel();
        _sessionTouchTimer = null;
      }
    });
  }

  void _persistActiveSession() {
    final code = _roomCode;
    if (code == null ||
        (_status != MultiplayerStatus.inLobby &&
            _status != MultiplayerStatus.inMatch)) {
      return;
    }
    final vm = _attachedViewModel;
    if (_status == MultiplayerStatus.inMatch &&
        vm != null &&
        vm.phase == TurnPhase.gameOver) {
      _sessionStore.clear();
      return;
    }

    final snapshot = _status == MultiplayerStatus.inMatch
        ? (_latestMatchSnapshot ??
            (vm != null && vm.isMultiplayer ? vm.exportMultiplayerSnapshot() : null))
        : null;

    _sessionStore.save(
      MultiplayerSessionRecord(
        roomCode: code,
        peerId: _peerId,
        isHost: _isHost,
        isSpectator: _isSpectator,
        isPublicRoom: _isPublicRoom,
        inMatch: _status == MultiplayerStatus.inMatch,
        nickname: _lastNickname,
        maxPlayers: _maxPlayers,
        slots: List<LobbySlot>.of(_slots),
        peerToPlayerId: Map<String, String>.of(_peerToPlayerId),
        localPlayerId: vm?.localPlayerId ?? _peerToPlayerId[_peerId],
        lastSnapshot: snapshot,
        savedAtMs: _clock().millisecondsSinceEpoch,
      ),
    );
  }

  /// Checks `sessionStorage` for a recent (< 65s) active lobby or match session
  /// and seamlessly reconnects the player into their original slot & role after
  /// an accidental browser tab refresh (`F5` / mobile pull-to-refresh).
  Future<bool> tryRestoreSession({String? fallbackNickname}) async {
    final record = _sessionStore.load();
    if (record == null) return false;

    final ageMs = _clock().millisecondsSinceEpoch - record.savedAtMs;
    if (ageMs < 0 ||
        ageMs > sessionRestoreMaxAge.inMilliseconds ||
        !RegExp(r'^\d{6}$').hasMatch(record.roomCode) ||
        record.peerId.isEmpty) {
      _sessionStore.clear();
      return false;
    }

    if (record.inMatch && record.lastSnapshot != null) {
      final snapPhase = record.lastSnapshot!['phase'] as int?;
      if (snapPhase == TurnPhase.gameOver.index) {
        _sessionStore.clear();
        return false;
      }
    }

    final vm = _attachedViewModel;
    _peerId = record.peerId;
    _lastNickname = record.nickname.trim().isNotEmpty
        ? record.nickname.trim()
        : (fallbackNickname?.trim().isNotEmpty == true
            ? fallbackNickname!.trim()
            : 'Игрок');

    // Case 1: Restore active match (Host, Guest, or TV Spectator)
    if (record.inMatch && record.lastSnapshot != null && vm != null) {
      if (record.isSpectator) {
        _isHost = false;
        _isSpectator = true;
        _isPublicRoom = false;
        _roomCode = record.roomCode;
        _maxPlayers = record.maxPlayers.clamp(2, maxSupportedPlayers);
        _slots = List<LobbySlot>.of(record.slots);
        _peerToPlayerId
          ..clear()
          ..addAll(record.peerToPlayerId);
        _latestMatchSnapshot = record.lastSnapshot;
        _errorMessage = null;
        _status = MultiplayerStatus.inMatch;

        vm.configureMultiplayerSpectator(
          roomCode: record.roomCode,
          initialSnapshot: record.lastSnapshot,
        );
        _startSessionTouchTimer();
        _persistActiveSession();
        _safeNotify();

        final transport = _transportFactory();
        _transport = transport;
        _attachTransportListeners(transport);
        try {
          await transport.connect(record.roomCode);
          _lastRelayCount = transport.connectedRelayCount;
          if (_disposed || _status != MultiplayerStatus.inMatch) return true;
          _sendSpectateRequest();
          transport.send(<String, dynamic>{
            'type': 'sync_request',
            'senderPeerId': peerId,
          });
        } catch (_) {}
        _safeNotify();
        return true;
      }

      final myPid =
          record.localPlayerId ?? record.peerToPlayerId[record.peerId];
      if (myPid == null) {
        _sessionStore.clear();
        return false;
      }

      _isHost = record.isHost;
      _isSpectator = false;
      _isPublicRoom = false;
      _roomCode = record.roomCode;
      _maxPlayers = record.maxPlayers.clamp(2, maxSupportedPlayers);
      _slots = List<LobbySlot>.of(record.slots);
      _peerToPlayerId
        ..clear()
        ..addAll(record.peerToPlayerId);
      _latestMatchSnapshot = record.lastSnapshot;
      _errorMessage = null;
      _status = MultiplayerStatus.inMatch;

      if (record.isHost) {
        vm.restoreMultiplayerHostFromSnapshot(
          roomCode: record.roomCode,
          localPlayerId: myPid,
          snapshot: record.lastSnapshot!,
          onBroadcastSnapshot: _broadcastGameSnapshot,
          onPlayerInactivityTimeout: _handleInactivityKickOnHost,
        );
      } else {
        vm.configureMultiplayerClient(
          roomCode: record.roomCode,
          localPlayerId: myPid,
          onSendRemoteAction: _sendRemoteActionToHost,
          initialSnapshot: record.lastSnapshot,
        );
      }

      _startSessionTouchTimer();
      _persistActiveSession();
      _safeNotify();

      final transport = _transportFactory();
      _transport = transport;
      _attachTransportListeners(transport);
      try {
        await transport.connect(record.roomCode);
        _lastRelayCount = transport.connectedRelayCount;
        if (_disposed || _status != MultiplayerStatus.inMatch) return true;
        if (_isHost) {
          _broadcastGameSnapshot(vm.exportMultiplayerSnapshot());
        } else {
          transport.send(<String, dynamic>{
            'type': 'sync_request',
            'senderPeerId': peerId,
          });
          _sendJoinRequest(_lastNickname);
          _sendRemoteActionToHost(
            const RemotePlayerAction(type: 'activity_ping'),
          );
        }
      } catch (_) {
        // Keep local match board visible; relay badge / resumeConnection can retry
      }
      _safeNotify();
      return true;
    }

    // Case 2: Restore Lobby session (Host, Guest, or TV Spectator)
    if (record.isSpectator) {
      final rejoined = await joinAsSpectator(code: record.roomCode);
      if (!rejoined) {
        _sessionStore.clear();
      }
      return rejoined;
    }

    if (record.isHost) {
      _isHost = true;
      _isSpectator = false;
      _isPublicRoom = record.isPublicRoom;
      _roomCode = record.roomCode;
      _maxPlayers = record.maxPlayers.clamp(2, maxSupportedPlayers);
      _slots = record.slots.isNotEmpty
          ? List<LobbySlot>.of(record.slots)
          : <LobbySlot>[
              LobbySlot(
                slotId: 'slot_0',
                peerId: peerId,
                name: _lastNickname,
                isBot: false,
                isHost: true,
                colorValue: _palette[0],
                token: TokenKind.car,
              ),
            ];
      _nextSlotCounter = _slots.length + 1;
      _errorMessage = null;
      _status = MultiplayerStatus.connecting;
      _safeNotify();

      final transport = _transportFactory();
      _transport = transport;
      _attachTransportListeners(transport);
      try {
        await transport.connect(record.roomCode);
        _lastRelayCount = transport.connectedRelayCount;
        _status = MultiplayerStatus.inLobby;
        if (_isPublicRoom) {
          await _ensureDirectoryTransportConnected();
        }
        _broadcastLobbyState();
        _startLobbyHeartbeat();
        _startSessionTouchTimer();
        _persistActiveSession();
        _safeNotify();
        return true;
      } catch (_) {
        await _cleanupTransport();
        _sessionStore.clear();
        _status = MultiplayerStatus.idle;
        _isHost = false;
        _roomCode = null;
        _safeNotify();
        return false;
      }
    } else {
      final rejoined = await joinRoom(
        code: record.roomCode,
        nickname: _lastNickname,
      );
      if (!rejoined) {
        _sessionStore.clear();
      }
      return rejoined;
    }
  }

  Future<void> leaveRoom({bool silent = false}) async {
    _lobbyHeartbeatTimer?.cancel();
    _lobbyHeartbeatTimer = null;
    _sessionTouchTimer?.cancel();
    _sessionTouchTimer = null;
    if (!silent) {
      _sessionStore.clear();
    }

    if (_isHost && _isPublicRoom) {
      _publishPublicRoomUnlist(clearRetained: true);
    }

    if (_transport != null && _transport!.isConnected) {
      if (_isHost &&
          (_status == MultiplayerStatus.inLobby ||
              _status == MultiplayerStatus.inMatch)) {
        _transport!.send(
          <String, dynamic>{
            'type': 'host_closed',
            'senderPeerId': peerId,
          },
          clearRetained: true,
        );
      } else if (!_isHost &&
          (_status == MultiplayerStatus.inLobby ||
              _status == MultiplayerStatus.inMatch)) {
        _transport!.send(<String, dynamic>{
          'type': _isSpectator ? 'spectator_left' : 'peer_left',
          'senderPeerId': peerId,
        });
      }
    }

    await _cleanupTransport();
    if (!_isDiscoveringPublicRooms) {
      await _cleanupDirectoryTransport();
    }

    _status = MultiplayerStatus.idle;
    _isHost = false;
    _isSpectator = false;
    _isPublicRoom = false;
    _roomCode = null;
    _slots = <LobbySlot>[];
    _peerToPlayerId.clear();
    _spectatorPeers.clear();
    _spectatorCount = 0;
    _latestMatchSnapshot = null;
    _errorMessage = null;
    _sawRecentHostRoomActivity = false;
    _lastRelayCount = 0;

    if (!silent) {
      _safeNotify();
    }
  }

  Future<void> _cleanupTransport() async {
    final sub1 = _transportSub;
    _transportSub = null;
    sub1?.cancel().then((_) {}, onError: (_) {});

    final sub2 = _relayCountSub;
    _relayCountSub = null;
    sub2?.cancel().then((_) {}, onError: (_) {});

    final t = _transport;
    _transport = null;
    if (t != null) {
      await t.disconnect();
      t.dispose();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void pauseTimersOnScreenDispose() {
    _lobbyHeartbeatTimer?.cancel();
    _lobbyHeartbeatTimer = null;
    _sessionTouchTimer?.cancel();
    _sessionTouchTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    if (_lifecycleObserverAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _lifecycleObserverAttached = false;
    }
    _lobbyHeartbeatTimer?.cancel();
    _sessionTouchTimer?.cancel();
    _transportSub?.cancel().then((_) {}, onError: (_) {});
    _relayCountSub?.cancel().then((_) {}, onError: (_) {});
    _directorySub?.cancel().then((_) {}, onError: (_) {});
    _transport?.dispose();
    _directoryTransport?.dispose();
    super.dispose();
  }
}
