import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/bely_board_repository.dart';
import '../../../../data/repositories/moscow_board_repository.dart';
import '../../../../data/services/game_storage_service.dart';
import '../../../../domain/models/board_tile.dart';
import '../../../../domain/models/chronicle_entry.dart';
import '../../../../domain/models/custom_board_map.dart';
import '../../../../domain/models/event_card.dart';
import '../../../../domain/models/game_board_map.dart';
import '../../../../domain/models/game_rules_config.dart';
import '../../../../domain/models/action_card.dart';
import '../../../../domain/models/match_analytics_models.dart';
import '../../../../domain/models/multiplayer_models.dart';
import '../../../../domain/models/player.dart';
import '../../../../domain/models/player_reaction.dart';
import '../../../../domain/models/trade_and_auction_models.dart';

enum TurnPhase {
  setup,
  waitingForRoll,
  rolling,
  choosingBusMove,
  moving,
  awaitingBuyDecision,
  auction,
  awaitingTradeResponse,
  showingEventCard,
  resolvingDebt,
  readyToEndTurn,
  gameOver,
  determiningOrder,
  resolvingMortgageTransfer,
}

class GameViewModel extends ChangeNotifier {
  GameViewModel({
    BelyBoardRepository? boardRepository,
    GameStorageService? storageService,
    Random? random,
    this.enableAnimations = true,
    this.enableTurnOrderRollOff = true,
    this.multiplayerInactivityTimeout = const Duration(seconds: 60),
  })  : _storageService = storageService ?? GameStorageService(),
        _random = random ?? Random();

  final GameStorageService _storageService;
  final Random _random;
  final bool enableAnimations;
  final bool enableTurnOrderRollOff;
  final Duration multiplayerInactivityTimeout;

  List<BoardTile> get tiles {
    final custom = _customTiles;
    if (custom != null) return custom;
    return _selectedBoardId == GameBoardId.moscow
        ? MoscowBoardRepository.tiles
        : BelyBoardRepository.tiles;
  }

  List<EventCard> get _chanceDeckSource {
    final customCards = _customBoard?.customChanceCards;
    if (customCards != null && customCards.isNotEmpty) {
      return customCards;
    }
    return effectiveDeckBoardId == GameBoardId.moscow
        ? MoscowBoardRepository.chanceCards
        : BelyBoardRepository.chanceCards;
  }

  List<EventCard> get _chestDeckSource {
    final customCards = _customBoard?.customChestCards;
    if (customCards != null && customCards.isNotEmpty) {
      return customCards;
    }
    return effectiveDeckBoardId == GameBoardId.moscow
        ? MoscowBoardRepository.chestCards
        : BelyBoardRepository.chestCards;
  }

  String deckTitleFor(DeckType deck) {
    final custom = _customBoard;
    if (custom != null) {
      return deck == DeckType.chance
          ? custom.effectiveChanceDeckTitle
          : custom.effectiveChestDeckTitle;
    }
    return deck.titleFor(effectiveDeckBoardId);
  }

  List<BoardTile> _tilesInGroup(DistrictGroup group) =>
      tiles.where((t) => t.group == group).toList(growable: false);

  TurnPhase _phase = TurnPhase.setup;
  TurnPhase get phase => _phase;

  List<Player> _players = <Player>[];
  List<Player> get players => List<Player>.unmodifiable(_players);

  final Map<int, PropertyState> _properties = <int, PropertyState>{};
  Map<int, PropertyState> get properties =>
      Map<int, PropertyState>.unmodifiable(_properties);

  int _currentPlayerIndex = 0;
  int get currentPlayerIndex => _currentPlayerIndex;

  Player? get currentPlayer =>
      _players.isEmpty ? null : _players[_currentPlayerIndex];

  int _die1 = 1;
  int _die2 = 1;
  int get die1 => _die1;
  int get die2 => _die2;
  int get diceTotal => _die1 + _die2;
  bool get isDoubles => _die1 == _die2;

  SpeedDieFace? _speedDieFace;
  SpeedDieFace? get speedDieFace => _speedDieFace;
  bool _pendingTycoonRush = false;

  bool get speedDieActiveForCurrentPlayer =>
      _rulesConfig.speedDieEnabled && (currentPlayer?.hasPassedGoOnce ?? false);

  int _consecutiveDoubles = 0;
  int get consecutiveDoubles => _consecutiveDoubles;

  bool _extraRollGranted = false;
  bool get extraRollGranted => _extraRollGranted;

  static const int maxCityBranches = 32;
  static const int maxCityCenters = 12;

  int? _selectedTileIndex;
  int? get selectedTileIndex => _selectedTileIndex;

  EventCard? _activeEventCard;
  EventCard? get activeEventCard => _activeEventCard;

  AuctionState? _auctionState;
  AuctionState? get auctionState => _auctionState;

  TradeOffer? _activeTradeOffer;
  TradeOffer? get activeTradeOffer => _activeTradeOffer;
  TurnPhase _phaseBeforeTrade = TurnPhase.waitingForRoll;

  List<PendingMortgageTransfer> _pendingMortgageTransfers =
      <PendingMortgageTransfer>[];
  int _mortgageTransferBatchTotal = 0;
  TurnPhase _phaseAfterMortgageTransfers = TurnPhase.waitingForRoll;
  bool _advanceTurnAfterMortgageTransfers = false;

  List<PendingMortgageTransfer> get pendingMortgageTransfers =>
      List<PendingMortgageTransfer>.unmodifiable(_pendingMortgageTransfers);
  PendingMortgageTransfer? get activeMortgageTransfer =>
      _pendingMortgageTransfers.isEmpty
          ? null
          : _pendingMortgageTransfers.first;
  int get mortgageTransferBatchTotal => _mortgageTransferBatchTotal;
  int get currentMortgageTransferStep => _mortgageTransferBatchTotal == 0
      ? 0
      : (_mortgageTransferBatchTotal - _pendingMortgageTransfers.length + 1);
  Player? get activeMortgageTransferPlayer =>
      playerById(activeMortgageTransfer?.ownerId);

  TurnOrderRollOffState? _rollOffState;
  TurnOrderRollOffState? get rollOffState => _rollOffState;

  ConsoleBannerEvent? _latestBanner;
  ConsoleBannerEvent? get latestBanner => _latestBanner;
  int _bannerSeq = 0;

  CameraFocusEvent? _latestCameraFocus;
  CameraFocusEvent? get latestCameraFocus => _latestCameraFocus;
  int _cameraFocusSeq = 0;

  bool _investorHeatmapActive = false;
  bool get investorHeatmapActive => _investorHeatmapActive;

  GameBoardId _selectedBoardId = GameBoardId.bely;
  GameBoardId get selectedBoardId => _selectedBoardId;
  GameBoardPreset get selectedBoardPreset =>
      GameBoardPreset.byId(_selectedBoardId);

  CustomBoardMap? _customBoard;
  List<BoardTile>? _customTiles;
  CustomBoardMap? get customBoard => _customBoard;
  GameBoardId get effectiveDeckBoardId =>
      _customBoard?.baseTemplateId ?? _selectedBoardId;
  String get activeBoardTitle =>
      _customBoard?.cityTitle ?? selectedBoardPreset.cityTitle;

  bool _passDeviceHandoffEnabled = false;
  bool get passDeviceHandoffEnabled => _passDeviceHandoffEnabled;

  bool _awaitingTurnHandoff = false;
  bool get awaitingTurnHandoff =>
      _awaitingTurnHandoff &&
      !_isMultiplayer &&
      _phase == TurnPhase.waitingForRoll &&
      currentPlayer != null &&
      !currentPlayer!.isBot &&
      !currentPlayer!.isBankrupt;
  String? _lastHumanTouchPlayerId;

  final Map<String, int> _lastBotTradeTurnByPlayer = <String, int>{};

  int get usedCityBranches => _properties.values
      .where((p) => p.level >= 1 && p.level <= 4)
      .fold<int>(0, (sum, p) => sum + p.level);

  int get usedCityCenters =>
      _properties.values.where((p) => p.level >= 5).length;

  int get availableCityBranches => max(0, maxCityBranches - usedCityBranches);

  int get availableCityCenters => max(0, maxCityCenters - usedCityCenters);

  String? _pendingCreditorId;
  String? get pendingCreditorId => _pendingCreditorId;
  int? _pendingRentTileIndex;

  final List<NetWorthRoundPoint> _netWorthHistory = <NetWorthRoundPoint>[];
  List<NetWorthRoundPoint> get netWorthHistory =>
      List<NetWorthRoundPoint>.unmodifiable(_netWorthHistory);

  final Map<int, int> _rentEarnedByTile = <int, int>{};
  Map<int, int> get rentEarnedByTile =>
      Map<int, int>.unmodifiable(_rentEarnedByTile);

  int _completedMatchStatsToken = 0;
  int get completedMatchStatsToken => _completedMatchStatsToken;

  MostProfitableStreetSummary? get mostProfitableStreet {
    int? bestTileIdx;
    var bestRent = 0;
    for (final entry in _rentEarnedByTile.entries) {
      if (entry.value > bestRent &&
          entry.key >= 0 &&
          entry.key < tiles.length) {
        bestRent = entry.value;
        bestTileIdx = entry.key;
      }
    }
    if (bestTileIdx == null || bestRent <= 0) return null;
    final tile = tiles[bestTileIdx];
    final owner = playerById(propertyStateOf(bestTileIdx).ownerId);
    return MostProfitableStreetSummary(
      tile: tile,
      totalRentCollected: bestRent,
      owner: owner,
    );
  }

  Player? _winner;
  Player? get winner => _winner;

  int _turnNumber = 1;
  int get turnNumber => _turnNumber;

  bool _hasSavedSession = false;
  bool get hasSavedSession => _hasSavedSession;

  bool _cameraFollowActive = false;
  bool get cameraFollowActive => _cameraFollowActive;

  bool _isMultiplayer = false;
  bool get isMultiplayer => _isMultiplayer;

  bool _isMultiplayerHost = false;
  bool get isMultiplayerHost => _isMultiplayerHost;

  bool _isSpectator = false;
  bool get isSpectator => _isSpectator;

  String? _roomCode;
  String? get roomCode => _roomCode;

  String? _localPlayerId;
  String? get localPlayerId => _localPlayerId;

  Player? get localPlayer => playerById(_localPlayerId);

  /// True when the human sitting at this device is allowed to control the active turn.
  bool get canControlCurrentTurn {
    final actor = currentPlayer;
    if (actor == null || actor.isBot || actor.isBankrupt) return false;
    if (!_isMultiplayer) return true;
    return actor.id == _localPlayerId;
  }

  Player? get activeAuctionBidder =>
      playerById(_auctionState?.currentBidderId);

  Player? get activeRollOffPlayer =>
      playerById(_rollOffState?.activeRollerId);

  bool get canControlRollOffTurn {
    if (_phase != TurnPhase.determiningOrder) return false;
    final st = _rollOffState;
    if (st == null || st.isRolling || st.isComplete) return false;
    final roller = activeRollOffPlayer;
    if (roller == null || roller.isBot || roller.isBankrupt) return false;
    if (!_isMultiplayer) return true;
    return roller.id == _localPlayerId;
  }

  bool get canControlAuctionTurn {
    if (_phase != TurnPhase.auction) return false;
    final bidder = activeAuctionBidder;
    if (bidder == null || bidder.isBot || bidder.isBankrupt) return false;
    if (!_isMultiplayer) return true;
    return bidder.id == _localPlayerId;
  }

  bool get canRespondToActiveTrade {
    if (_phase != TurnPhase.awaitingTradeResponse) return false;
    final offer = _activeTradeOffer;
    if (offer == null) return false;
    final recipient = playerById(offer.recipientId);
    if (recipient == null || recipient.isBot || recipient.isBankrupt) {
      return false;
    }
    if (!_isMultiplayer) return true;
    return recipient.id == _localPlayerId;
  }

  bool get canCancelActiveTrade {
    if (_phase != TurnPhase.awaitingTradeResponse) return false;
    final offer = _activeTradeOffer;
    if (offer == null) return false;
    final proposer = playerById(offer.proposerId);
    if (proposer == null || proposer.isBot || proposer.isBankrupt) return false;
    if (!_isMultiplayer) return true;
    return proposer.id == _localPlayerId;
  }

  bool get canControlMortgageTransfer {
    if (_phase != TurnPhase.resolvingMortgageTransfer) return false;
    final owner = activeMortgageTransferPlayer;
    if (owner == null || owner.isBot || owner.isBankrupt) return false;
    if (!_isMultiplayer) return true;
    return owner.id == _localPlayerId;
  }

  bool get canInitiateTrade {
    if (!canControlCurrentTurn || awaitingTurnHandoff) return false;
    if (_phase != TurnPhase.waitingForRoll &&
        _phase != TurnPhase.readyToEndTurn) {
      return false;
    }
    final actor = currentPlayer;
    if (actor == null || actor.inJail) return false;
    return _players.where((p) => !p.isBankrupt && p.id != actor.id).isNotEmpty;
  }

  void Function(Map<String, dynamic> snapshot)? _onBroadcastSnapshot;
  void Function(RemotePlayerAction action)? _onSendRemoteAction;
  void Function(String playerId)? _onPlayerInactivityTimeout;
  GameRulesConfig _rulesConfig = const GameRulesConfig();
  GameRulesConfig get rulesConfig => _rulesConfig;
  int _freeParkingPot = 0;
  int get freeParkingPot => _freeParkingPot;
  int? get remainingRounds => _rulesConfig.quickMode == QuickGameMode.roundLimit
      ? max(0, _rulesConfig.roundLimit - _turnNumber + 1)
      : null;

  int _snapshotSeq = 0;
  int _lastAppliedSnapshotSeq = -1;

  final Map<String, PlayerReactionEvent> _activeReactions =
      <String, PlayerReactionEvent>{};
  final Map<String, Timer> _reactionTimers = <String, Timer>{};
  int _reactionSeq = 0;

  PlayerReactionEvent? activeReactionFor(String playerId) =>
      _activeReactions[playerId];

  void sendQuickReaction(QuickReactionKind kind) {
    if (_phase == TurnPhase.setup || _phase == TurnPhase.gameOver) return;
    if (_isSpectator) return;

    String? actorId;
    if (_isMultiplayer) {
      actorId = _localPlayerId;
    } else {
      final cur = currentPlayer;
      if (cur != null && !cur.isBot) {
        actorId = cur.id;
      } else {
        for (final p in _players) {
          if (!p.isBot && !p.isBankrupt) {
            actorId = p.id;
            break;
          }
        }
      }
    }
    if (actorId == null) return;

    if (_isMultiplayer && !_isMultiplayerHost) {
      _triggerPlayerReaction(actorId, kind, broadcast: false);
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'reaction', amount: kind.index),
      );
      return;
    }
    _triggerPlayerReaction(actorId, kind, broadcast: true);
  }

  void _triggerPlayerReaction(
    String playerId,
    QuickReactionKind kind, {
    required bool broadcast,
    int? explicitSeq,
    int? explicitCreatedAtMs,
  }) {
    if (playerById(playerId) == null) return;
    _reactionSeq = max(_reactionSeq + 1, explicitSeq ?? 0);
    final event = PlayerReactionEvent(
      playerId: playerId,
      kind: kind,
      seq: explicitSeq ?? _reactionSeq,
      createdAtMs:
          explicitCreatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    _activeReactions[playerId] = event;
    _reactionTimers.remove(playerId)?.cancel();
    _reactionTimers[playerId] = Timer(
      const Duration(milliseconds: 3800),
      () {
        if (_disposed) return;
        final current = _activeReactions[playerId];
        if (current != null && current.seq == event.seq) {
          _activeReactions.remove(playerId);
          _reactionTimers.remove(playerId);
          _safeNotify();
        }
      },
    );
    _safeNotify();
    if (broadcast && _onBroadcastSnapshot != null && _isMultiplayerHost) {
      _onBroadcastSnapshot!(exportMultiplayerSnapshot());
    }
  }

  Timer? _inactivityCheckTimer;
  DateTime? _inactivityDeadline;
  String? _trackedAwaitedKey;
  int? _turnRemainingSeconds;
  DateTime? _lastLocalActivityPingAt;

  /// Remaining seconds before the currently awaited human player in an online
  /// match is kicked for inactivity (60s default), or `null` when not waiting
  /// on a human player in multiplayer.
  int? get turnRemainingSeconds => _turnRemainingSeconds;

  /// Returns the human player whose action the online match is currently waiting on.
  Player? get awaitedMultiplayerHumanPlayer {
    if (!_isMultiplayer) return null;
    Player? candidate;
    switch (_phase) {
      case TurnPhase.setup:
      case TurnPhase.rolling:
      case TurnPhase.moving:
      case TurnPhase.gameOver:
        return null;
      case TurnPhase.auction:
        candidate = activeAuctionBidder;
      case TurnPhase.awaitingTradeResponse:
        candidate = playerById(_activeTradeOffer?.recipientId);
      case TurnPhase.resolvingMortgageTransfer:
        candidate = activeMortgageTransferPlayer;
      case TurnPhase.determiningOrder:
        final st = _rollOffState;
        if (st == null || st.isRolling || st.isComplete) return null;
        candidate = activeRollOffPlayer;
      case TurnPhase.waitingForRoll:
      case TurnPhase.choosingBusMove:
      case TurnPhase.awaitingBuyDecision:
      case TurnPhase.showingEventCard:
      case TurnPhase.resolvingDebt:
      case TurnPhase.readyToEndTurn:
        candidate = currentPlayer;
    }
    if (candidate == null || candidate.isBot || candidate.isBankrupt) {
      return null;
    }
    return candidate;
  }

  final List<ChronicleEntry> _chronicle = <ChronicleEntry>[];
  List<ChronicleEntry> get chronicle =>
      List<ChronicleEntry>.unmodifiable(_chronicle);

  final List<EventCard> _chanceDeck = <EventCard>[];
  final List<EventCard> _chestDeck = <EventCard>[];

  int _sessionGeneration = 0;
  bool _disposed = false;

  Future<void> initialize() async {
    _hasSavedSession = await _storageService.hasSavedGame();
    _safeNotify();
  }

  void toggleCameraFollow() {
    _cameraFollowActive = !_cameraFollowActive;
    _safeNotify();
  }

  void setCameraFollow(bool enabled) {
    if (_cameraFollowActive == enabled) return;
    _cameraFollowActive = enabled;
    _safeNotify();
  }

  void toggleInvestorHeatmap() {
    _investorHeatmapActive = !_investorHeatmapActive;
    _safeNotify();
  }

  void confirmTurnHandoff() {
    if (!_awaitingTurnHandoff) return;
    _awaitingTurnHandoff = false;
    final actor = currentPlayer;
    if (actor != null && !actor.isBot) {
      _lastHumanTouchPlayerId = actor.id;
    }
    _safeNotify();
  }

  void _maybeArmTurnHandoff(Player? nextPlayer) {
    _awaitingTurnHandoff = false;
    if (_isMultiplayer || !_passDeviceHandoffEnabled || nextPlayer == null) {
      return;
    }
    if (nextPlayer.isBot || nextPlayer.isBankrupt) return;
    final activeHumans =
        _players.where((p) => !p.isBot && !p.isBankrupt).length;
    if (activeHumans < 2) return;
    if (_lastHumanTouchPlayerId != null &&
        _lastHumanTouchPlayerId != nextPlayer.id) {
      _awaitingTurnHandoff = true;
    }
  }

  /// Perspective player used as `"вы"` when rendering the Investor Heatmap (`2.11`).
  Player? get heatmapPerspectivePlayer {
    if (_players.isEmpty) return null;
    if (_isMultiplayer) {
      if (!_isSpectator && localPlayer != null) {
        return localPlayer;
      }
      return currentPlayer;
    }
    final activeHumans =
        _players.where((p) => !p.isBot && !p.isBankrupt).toList();
    if (activeHumans.length == 1) {
      return activeHumans.first;
    }
    final active = currentPlayer;
    if (active != null && !active.isBot && !active.isBankrupt) {
      return active;
    }
    return activeHumans.isNotEmpty ? activeHumans.first : active;
  }

  /// Semantic classification of a board tile for the Investor Heatmap layer (`2.11`):
  /// - [InvestorTileHeat.highDangerEnemy]: dangerous opponent tile with high rent;
  /// - [InvestorTileHeat.yourAsset]: viewer's active (unmortgaged) revenue asset;
  /// - [InvestorTileHeat.monopolyKey]: missing tile someone needs (`N - 1` owned) to complete a monopoly.
  InvestorTileHeat? classifyTileForInvestorHeatmap(int tileIndex) {
    if (tileIndex < 0 || tileIndex >= tiles.length) return null;
    final tile = tiles[tileIndex];
    if (!tile.isPurchasable) return null;

    final prop = propertyStateOf(tileIndex);
    final ownerId = prop.ownerId;
    final owner = playerById(ownerId);
    final viewer = heatmapPerspectivePlayer;
    final viewerId = viewer?.id;

    // 1. Bright red: dangerous enemy property with high active rent
    if (ownerId != null &&
        ownerId != viewerId &&
        owner != null &&
        !owner.isBankrupt &&
        !prop.isMortgaged) {
      final estRent = calculateRent(tileIndex, diceRoll: 7);
      final ownsFullUnmortgagedGroup = tile.group != null &&
          ownsFullDistrict(ownerId, tile.group!) &&
          districtHasNoMortgages(tile.group!);
      final isMajorCashThreat = viewer != null &&
          viewer.cash > 0 &&
          estRent >= max(100, (viewer.cash * 0.35).round());
      if (estRent >= 150 ||
          prop.level >= 3 ||
          (ownsFullUnmortgagedGroup && estRent >= 100) ||
          isMajorCashThreat) {
        return InvestorTileHeat.highDangerEnemy;
      }
    }

    // 2. Emerald: your own active revenue-generating asset
    if (viewerId != null && ownerId == viewerId && !prop.isMortgaged) {
      return InvestorTileHeat.yourAsset;
    }

    // 3. Gold: missing piece that any active player needs (owns N - 1 of N) for a monopoly
    if (tile.group != null) {
      final groupTiles = _tilesInGroup(tile.group!);
      final neededCount = groupTiles.length - 1;
      if (neededCount >= 1) {
        for (final p in _players) {
          if (p.isBankrupt || ownerId == p.id) continue;
          final ownedInGroup = groupTiles
              .where((t) => propertyStateOf(t.index).ownerId == p.id)
              .length;
          if (ownedInGroup == neededCount) {
            return InvestorTileHeat.monopolyKey;
          }
        }
      }
    } else if (tile.type == TileType.transport) {
      final transportTiles =
          tiles.where((t) => t.type == TileType.transport).toList();
      final neededTransports = transportTiles.length - 1;
      if (neededTransports >= 1) {
        for (final p in _players) {
          if (p.isBankrupt || ownerId == p.id) continue;
          final ownedTransports = transportTiles
              .where((t) => propertyStateOf(t.index).ownerId == p.id)
              .length;
          if (ownedTransports == neededTransports) {
            return InvestorTileHeat.monopolyKey;
          }
        }
      }
    }

    return null;
  }

  void selectTile(int? tileIndex) {
    _selectedTileIndex = tileIndex;
    _safeNotify();
  }

  PropertyState propertyStateOf(int tileIndex) {
    return _properties[tileIndex] ?? PropertyState(tileIndex: tileIndex);
  }

  Player? playerById(String? id) {
    if (id == null) return null;
    for (final player in _players) {
      if (player.id == id) return player;
    }
    return null;
  }

  List<BoardTile> ownedPropertiesOf(String playerId) {
    return tiles
        .where((tile) => propertyStateOf(tile.index).ownerId == playerId)
        .toList(growable: false);
  }

  int calculateNetWorth(String playerId) {
    final player = playerById(playerId);
    if (player == null) return 0;
    var total = player.cash;
    for (final tile in tiles) {
      if (!tile.isPurchasable) continue;
      final state = propertyStateOf(tile.index);
      if (state.ownerId == playerId) {
        total += state.isMortgaged ? tile.mortgageValue : tile.price;
        total += state.level * tile.houseCost;
      }
    }
    return total;
  }

  int calculateMaxLiquidatableCash(String playerId) {
    final player = playerById(playerId);
    if (player == null) return 0;
    var total = player.cash;
    for (final tile in tiles) {
      if (!tile.isPurchasable) continue;
      final state = propertyStateOf(tile.index);
      if (state.ownerId == playerId) {
        total += state.level * (tile.houseCost ~/ 2);
        if (!state.isMortgaged) {
          total += tile.mortgageValue;
        }
      }
    }
    return total;
  }

  Future<void> startNewGame(
    List<PlayerConfig> configs, {
    bool? determineOrderByDice,
    bool passDeviceHandoff = false,
    GameBoardId boardId = GameBoardId.bely,
    CustomBoardMap? customBoard,
    GameRulesConfig rulesConfig = const GameRulesConfig(),
  }) async {
    _clearMultiplayerBindings();
    _sessionGeneration++;
    if (customBoard != null) {
      _customBoard = customBoard;
      _customTiles = customBoard.buildTiles();
      _selectedBoardId = customBoard.baseTemplateId;
    } else {
      _customBoard = null;
      _customTiles = null;
      _selectedBoardId =
          GameBoardPreset.byId(boardId).isAvailable ? boardId : GameBoardId.bely;
    }
    _rulesConfig = rulesConfig;
    _freeParkingPot = 0;
    _passDeviceHandoffEnabled =
        passDeviceHandoff && configs.where((c) => !c.isBot).length >= 2;
    _awaitingTurnHandoff = false;
    _lastHumanTouchPlayerId = null;
    _players = <Player>[
      for (var i = 0; i < configs.length; i++)
        Player(
          id: 'p_$i',
          name: configs[i].name.trim().isEmpty
              ? 'Игрок ${i + 1}'
              : configs[i].name.trim(),
          isBot: configs[i].isBot,
          colorValue: configs[i].colorValue,
          token: configs[i].token,
          difficulty: configs[i].difficulty,
          cash: rulesConfig.startingCash,
          position: 0,
          actionCards: _dealInitialActionCards(rulesConfig),
        ),
    ];

    _properties.clear();
    for (final tile in tiles) {
      if (tile.isPurchasable) {
        _properties[tile.index] = PropertyState(tileIndex: tile.index);
      }
    }
    if (rulesConfig.quickMode == QuickGameMode.fastStart) {
      _applyFastStartDistribution();
    }

    _chanceDeck
      ..clear()
      ..addAll(_chanceDeckSource)
      ..shuffle(_random);
    _chestDeck
      ..clear()
      ..addAll(_chestDeckSource)
      ..shuffle(_random);

    _currentPlayerIndex = 0;
    _die1 = 1;
    _die2 = 1;
    _speedDieFace = null;
    _pendingTycoonRush = false;
    _consecutiveDoubles = 0;
    _extraRollGranted = false;
    _activeEventCard = null;
    _auctionState = null;
    _activeTradeOffer = null;
    _pendingMortgageTransfers = <PendingMortgageTransfer>[];
    _mortgageTransferBatchTotal = 0;
    _advanceTurnAfterMortgageTransfers = false;
    _rollOffState = null;
    _latestBanner = null;
    _bannerSeq = 0;
    _latestCameraFocus = null;
    _cameraFocusSeq = 0;
    _lastBotTradeTurnByPlayer.clear();
    _pendingCreditorId = null;
    _pendingRentTileIndex = null;
    _winner = null;
    _selectedTileIndex = 0;
    _turnNumber = 1;
    _chronicle.clear();
    _netWorthHistory.clear();
    _rentEarnedByTile.clear();
    _captureNetWorthRoundPoint(1);

    final shouldRollOff =
        (determineOrderByDice ?? enableTurnOrderRollOff) && _players.length >= 2;
    if (shouldRollOff) {
      _beginTurnOrderRollOff(isOnlineRoom: false);
      return;
    }

    _recordEvent(
      category: ChronicleCategory.system,
      title: 'Начало партии в городе Белый',
      details:
          'Участников: ${_players.length}. Каждый начинает у «Въезда в Белый» со стартовым капиталом 1500 млн. Первым ходит ${_players.first.name}.',
      tileIndex: 0,
    );
    _phase = TurnPhase.waitingForRoll;
    if (!_players.first.isBot) {
      _lastHumanTouchPlayerId = _players.first.id;
    }

    await _persistState();
    _safeNotify();
    _scheduleBotIfNeeded();
  }

  Future<bool> resumeSavedGame() async {
    _clearMultiplayerBindings();
    final data = await _storageService.loadSavedGame();
    if (data == null) return false;
    try {
      _sessionGeneration++;
      final rawPlayers = (data['players'] as List<dynamic>? ?? <dynamic>[])
          .cast<Map<String, dynamic>>();
      final rawProps = (data['properties'] as List<dynamic>? ?? <dynamic>[])
          .cast<Map<String, dynamic>>();

      if (rawPlayers.length < 2) return false;

      _players = rawPlayers.map(Player.fromJson).toList();
      final rawCustomBoard = data['customBoard'] as Map<String, dynamic>?;
      if (rawCustomBoard != null) {
        final parsedCustom = CustomBoardMap.fromJson(rawCustomBoard);
        _customBoard = parsedCustom;
        _customTiles = parsedCustom.buildTiles();
        _selectedBoardId = parsedCustom.baseTemplateId;
      } else {
        _customBoard = null;
        _customTiles = null;
        _selectedBoardId = GameBoardId.fromCode(data['boardId'] as String?);
      }
      _properties.clear();
      for (final tile in tiles) {
        if (tile.isPurchasable) {
          _properties[tile.index] = PropertyState(tileIndex: tile.index);
        }
      }
      for (final item in rawProps) {
        final state = PropertyState.fromJson(item);
        _properties[state.tileIndex] = state;
      }

      _chanceDeck
        ..clear()
        ..addAll(_chanceDeckSource)
        ..shuffle(_random);
      _chestDeck
        ..clear()
        ..addAll(_chestDeckSource)
        ..shuffle(_random);

      _currentPlayerIndex = ((data['currentPlayerIndex'] as int?) ?? 0)
          .clamp(0, _players.length - 1);
      _die1 = (data['die1'] as int?) ?? 1;
      _die2 = (data['die2'] as int?) ?? 1;
      _turnNumber = (data['turnNumber'] as int?) ?? 1;
      _consecutiveDoubles = 0;
      _extraRollGranted = false;
      _activeEventCard = null;
      _auctionState = null;
      _activeTradeOffer = null;
      _pendingMortgageTransfers = <PendingMortgageTransfer>[];
      _mortgageTransferBatchTotal = 0;
      _advanceTurnAfterMortgageTransfers = false;
      _rollOffState = null;
      _latestBanner = null;
      _latestCameraFocus = null;
      _pendingCreditorId = null;
      _pendingRentTileIndex = null;
      _winner = null;
      _selectedTileIndex = currentPlayer?.position ?? 0;
      _passDeviceHandoffEnabled =
          ((data['passDeviceHandoffEnabled'] as bool?) ?? false) &&
              _players.where((p) => !p.isBot && !p.isBankrupt).length >= 2;
      _awaitingTurnHandoff = false;
      _lastHumanTouchPlayerId =
          (currentPlayer != null && !currentPlayer!.isBot)
              ? currentPlayer!.id
              : null;

      _netWorthHistory.clear();
      final rawHistory = data['netWorthHistory'] as List<dynamic>?;
      if (rawHistory != null) {
        for (final item in rawHistory) {
          if (item is Map<String, dynamic>) {
            _netWorthHistory.add(NetWorthRoundPoint.fromJson(item));
          }
        }
      }
      if (_netWorthHistory.isEmpty) {
        _captureNetWorthRoundPoint(_turnNumber);
      }

      _rentEarnedByTile.clear();
      final rawRentMap = data['rentEarnedByTile'] as Map<String, dynamic>?;
      if (rawRentMap != null) {
        for (final entry in rawRentMap.entries) {
          final k = int.tryParse(entry.key);
          final v = (entry.value as num?)?.toInt() ?? 0;
          if (k != null && v > 0) {
            _rentEarnedByTile[k] = v;
          }
        }
      }

      _chronicle.clear();
      final rawChronicle = data['chronicle'] as List<dynamic>?;
      if (rawChronicle != null && rawChronicle.isNotEmpty) {
        for (final item in rawChronicle) {
          if (item is Map<String, dynamic>) {
            _chronicle.add(ChronicleEntry.fromJson(item));
          }
        }
      }
      if (_chronicle.isEmpty) {
        _recordEvent(
          category: ChronicleCategory.system,
          title: 'Партия продолжена',
          details:
              'Сохранённая игра загружена. Сейчас ход участника ${currentPlayer?.name ?? ""}.',
          tileIndex: _selectedTileIndex,
        );
      }

      final savedPhaseIndex = (data['phase'] as int?) ?? 1;
      final restoredPhase = TurnPhase
          .values[savedPhaseIndex.clamp(0, TurnPhase.values.length - 1)];
      _phase = (restoredPhase == TurnPhase.rolling ||
              restoredPhase == TurnPhase.choosingBusMove ||
              restoredPhase == TurnPhase.moving ||
              restoredPhase == TurnPhase.auction ||
              restoredPhase == TurnPhase.awaitingTradeResponse ||
              restoredPhase == TurnPhase.resolvingMortgageTransfer ||
              restoredPhase == TurnPhase.showingEventCard ||
              restoredPhase == TurnPhase.determiningOrder ||
              restoredPhase == TurnPhase.setup ||
              restoredPhase == TurnPhase.gameOver)
          ? TurnPhase.waitingForRoll
          : restoredPhase;

      _safeNotify();
      _scheduleBotIfNeeded();
      return true;
    } catch (_) {
      await _storageService.clearSavedGame();
      _hasSavedSession = false;
      _safeNotify();
      return false;
    }
  }

  Future<void> returnToSetup() async {
    _clearMultiplayerBindings();
    _sessionGeneration++;
    _phase = TurnPhase.setup;
    _activeEventCard = null;
    _auctionState = null;
    _activeTradeOffer = null;
    _pendingMortgageTransfers = <PendingMortgageTransfer>[];
    _mortgageTransferBatchTotal = 0;
    _advanceTurnAfterMortgageTransfers = false;
    _rollOffState = null;
    _latestBanner = null;
    _latestCameraFocus = null;
    _awaitingTurnHandoff = false;
    _lastHumanTouchPlayerId = null;
    _hasSavedSession = await _storageService.hasSavedGame();
    _safeNotify();
  }

  void _clearMultiplayerBindings() {
    _cancelInactivityTimer();
    _isMultiplayer = false;
    _isMultiplayerHost = false;
    _isSpectator = false;
    _roomCode = null;
    _localPlayerId = null;
    _onBroadcastSnapshot = null;
    _onSendRemoteAction = null;
    _onPlayerInactivityTimeout = null;
    _lastLocalActivityPingAt = null;
    _snapshotSeq = 0;
    _lastAppliedSnapshotSeq = -1;
  }

  Future<void> startMultiplayerHostGame({
    required List<PlayerConfig> configs,
    required String roomCode,
    required String localPlayerId,
    required void Function(Map<String, dynamic> snapshot) onBroadcastSnapshot,
    void Function(String playerId)? onPlayerInactivityTimeout,
    bool? determineOrderByDice,
    GameBoardId boardId = GameBoardId.bely,
    CustomBoardMap? customBoard,
    GameRulesConfig rulesConfig = const GameRulesConfig(),
  }) async {
    _cancelInactivityTimer();
    _sessionGeneration++;
    if (customBoard != null) {
      _customBoard = customBoard;
      _customTiles = customBoard.buildTiles();
      _selectedBoardId = customBoard.baseTemplateId;
    } else {
      _customBoard = null;
      _customTiles = null;
      _selectedBoardId =
          GameBoardPreset.byId(boardId).isAvailable ? boardId : GameBoardId.bely;
    }
    _isMultiplayer = true;
    _isMultiplayerHost = true;
    _isSpectator = false;
    _roomCode = roomCode;
    _localPlayerId = localPlayerId;
    _onBroadcastSnapshot = onBroadcastSnapshot;
    _onSendRemoteAction = null;
    _onPlayerInactivityTimeout = onPlayerInactivityTimeout;
    _lastLocalActivityPingAt = null;
    _snapshotSeq = 0;
    _lastAppliedSnapshotSeq = -1;
    _rulesConfig = rulesConfig;
    _freeParkingPot = 0;

    _players = <Player>[
      for (var i = 0; i < configs.length; i++)
        Player(
          id: 'p_$i',
          name: configs[i].name.trim().isEmpty
              ? 'Игрок ${i + 1}'
              : configs[i].name.trim(),
          isBot: configs[i].isBot,
          colorValue: configs[i].colorValue,
          token: configs[i].token,
          difficulty: configs[i].difficulty,
          cash: rulesConfig.startingCash,
          position: 0,
          actionCards: _dealInitialActionCards(rulesConfig),
        ),
    ];

    _properties.clear();
    for (final tile in tiles) {
      if (tile.isPurchasable) {
        _properties[tile.index] = PropertyState(tileIndex: tile.index);
      }
    }
    if (rulesConfig.quickMode == QuickGameMode.fastStart) {
      _applyFastStartDistribution();
    }

    _chanceDeck
      ..clear()
      ..addAll(_chanceDeckSource)
      ..shuffle(_random);
    _chestDeck
      ..clear()
      ..addAll(_chestDeckSource)
      ..shuffle(_random);

    _currentPlayerIndex = 0;
    _die1 = 1;
    _die2 = 1;
    _speedDieFace = null;
    _pendingTycoonRush = false;
    _consecutiveDoubles = 0;
    _extraRollGranted = false;
    _activeEventCard = null;
    _auctionState = null;
    _activeTradeOffer = null;
    _pendingMortgageTransfers = <PendingMortgageTransfer>[];
    _mortgageTransferBatchTotal = 0;
    _advanceTurnAfterMortgageTransfers = false;
    _rollOffState = null;
    _latestBanner = null;
    _bannerSeq = 0;
    _latestCameraFocus = null;
    _cameraFocusSeq = 0;
    _passDeviceHandoffEnabled = false;
    _awaitingTurnHandoff = false;
    _lastHumanTouchPlayerId = null;
    _lastBotTradeTurnByPlayer.clear();
    _pendingCreditorId = null;
    _pendingRentTileIndex = null;
    _winner = null;
    _selectedTileIndex = 0;
    _turnNumber = 1;
    _chronicle.clear();
    _netWorthHistory.clear();
    _rentEarnedByTile.clear();
    _captureNetWorthRoundPoint(1);

    final shouldRollOff =
        (determineOrderByDice ?? enableTurnOrderRollOff) && _players.length >= 2;
    if (shouldRollOff) {
      _beginTurnOrderRollOff(isOnlineRoom: true);
      return;
    }

    _recordEvent(
      category: ChronicleCategory.system,
      title: 'Сетевая партия открыта (комната $roomCode)',
      details:
          'Участников: ${_players.length}. Стартовый капитал 1500 млн. Первым ходит ${_players.first.name}.',
      tileIndex: 0,
    );
    _phase = TurnPhase.waitingForRoll;

    _safeNotify();
    _scheduleBotIfNeeded();
  }

  void _beginTurnOrderRollOff({required bool isOnlineRoom}) {
    final allIds = _players.map((p) => p.id).toList(growable: false);
    _rollOffState = TurnOrderRollOffState(
      round: 1,
      pendingRollerIds: allIds,
    );
    _currentPlayerIndex = 0;
    _phase = TurnPhase.determiningOrder;

    _emitBanner(
      tag: 'ЖЕРЕБЬЁВКА ХОДОВ',
      title: 'Определяем очерёдность!',
      subtitle: 'Каждый игрок бросает кубики — у кого больше, тот ходит раньше',
      tone: ConsoleBannerTone.info,
    );

    _recordEvent(
      category: ChronicleCategory.system,
      title: isOnlineRoom
          ? 'Сетевая партия (комната $_roomCode): жеребьёвка ходов'
          : 'Начало партии: жеребьёвка очерёдности ходов',
      details:
          'Участников: ${_players.length} (капитал по 1500 млн). Каждый игрок бросает кубики, чтобы распределить места с 1-го по ${_players.length}-е.',
      tileIndex: 0,
    );

    _safeNotify();
    _scheduleBotRollOffIfNeeded();
  }

  /// Rolls the dice for the active player during the initial turn-order roll-off.
  Future<void> rollForTurnOrder({int? forcedDie1, int? forcedDie2}) async {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlRollOffTurn) return;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'roll_order'));
      return;
    }

    final st = _rollOffState;
    if (_phase != TurnPhase.determiningOrder ||
        st == null ||
        st.isRolling ||
        st.isComplete) {
      return;
    }
    final roller = activeRollOffPlayer;
    if (roller == null) return;
    if (!roller.isBot) {
      _lastHumanTouchPlayerId = roller.id;
    }

    final gen = _sessionGeneration;
    final rollerIdx = _players.indexWhere((p) => p.id == roller.id);
    if (rollerIdx != -1) {
      _currentPlayerIndex = rollerIdx;
    }
    _rollOffState = st.copyWith(isRolling: true);
    _safeNotify();

    if (enableAnimations) {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 75));
        if (!_isValidSession(gen) || _phase != TurnPhase.determiningOrder) {
          return;
        }
        _die1 = _random.nextInt(6) + 1;
        _die2 = _random.nextInt(6) + 1;
        _safeNotify();
      }
    }

    _die1 = forcedDie1 ?? (_random.nextInt(6) + 1);
    _die2 = forcedDie2 ?? (_random.nextInt(6) + 1);
    final total = _die1 + _die2;

    final currentSt = _rollOffState;
    if (!_isValidSession(gen) ||
        _phase != TurnPhase.determiningOrder ||
        currentSt == null) {
      return;
    }

    final updatedRolls = <String, List<int>>{
      for (final entry in currentSt.rollsByPlayer.entries)
        entry.key: List<int>.of(entry.value),
    };
    updatedRolls[roller.id] = <int>[
      ...(updatedRolls[roller.id] ?? const <int>[]),
      total,
    ];

    final updatedDiceText = Map<String, String>.of(
      currentSt.lastDiceTextByPlayer,
    )..[roller.id] = '$_die1 + $_die2 = $total';

    final nextPending = currentSt.pendingRollerIds.skip(1).toList();

    _recordEvent(
      actor: roller,
      category: ChronicleCategory.move,
      title:
          'Жеребьёвка${currentSt.round > 1 ? " (переброс)" : ""}: ${roller.name} — $total',
      details: currentSt.round > 1
          ? 'Дополнительный бросок на разделение ничьей: $_die1 + $_die2 = $total.'
          : 'Бросок на очерёдность хода: $_die1 + $_die2 = $total.',
      tileIndex: 0,
    );

    if (nextPending.isNotEmpty) {
      final nextRollerIdx =
          _players.indexWhere((p) => p.id == nextPending.first);
      if (nextRollerIdx != -1) {
        _currentPlayerIndex = nextRollerIdx;
      }
      _rollOffState = currentSt.copyWith(
        isRolling: false,
        pendingRollerIds: nextPending,
        rollsByPlayer: updatedRolls,
        lastDiceTextByPlayer: updatedDiceText,
      );
      _safeNotify();

      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 260));
        if (!_isValidSession(gen) || _phase != TurnPhase.determiningOrder) {
          return;
        }
      }
      _scheduleBotRollOffIfNeeded();
      return;
    }

    // All players scheduled in this round have rolled — check for ties!
    final tiedIds = _findTiedPlayerIds(updatedRolls);
    if (tiedIds.isNotEmpty && currentSt.round < 3) {
      final tiedNames = tiedIds
          .map((id) => playerById(id)?.name ?? '')
          .where((n) => n.isNotEmpty)
          .join(', ');
      final nextRound = currentSt.round + 1;
      final firstTiedIdx = _players.indexWhere((p) => p.id == tiedIds.first);
      if (firstTiedIdx != -1) {
        _currentPlayerIndex = firstTiedIdx;
      }

      _rollOffState = currentSt.copyWith(
        round: nextRound,
        isRolling: false,
        pendingRollerIds: tiedIds,
        rollsByPlayer: updatedRolls,
        lastDiceTextByPlayer: updatedDiceText,
      );

      _emitBanner(
        tag: 'НИЧЬЯ НА ЖЕРЕБЬЁВКЕ!',
        title: 'Переброс за место (раунд $nextRound)',
        subtitle: 'Участники: $tiedNames',
        tone: ConsoleBannerTone.auction,
      );

      _recordEvent(
        category: ChronicleCategory.system,
        title: 'Ничья на жеребьёвке — дополнительный бросок',
        details:
            'Одинаковый результат у участников: $tiedNames. Проводится переброс для определения точного места в очереди.',
        tileIndex: 0,
      );

      _safeNotify();
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (!_isValidSession(gen) || _phase != TurnPhase.determiningOrder) {
          return;
        }
      }
      _scheduleBotRollOffIfNeeded();
      return;
    }

    // Finalize player turn order from 1st to Nth!
    final originalSeatById = <String, int>{
      for (var i = 0; i < _players.length; i++) _players[i].id: i,
    };
    final sortedPlayers = List<Player>.of(_players)
      ..sort((a, b) {
        final cmp = _compareRollHistoriesDesc(
          updatedRolls[a.id] ?? const <int>[],
          updatedRolls[b.id] ?? const <int>[],
        );
        if (cmp != 0) return cmp;
        return (originalSeatById[a.id] ?? 0)
            .compareTo(originalSeatById[b.id] ?? 0);
      });

    final finalIds = sortedPlayers.map((p) => p.id).toList(growable: false);
    _players = sortedPlayers;
    _currentPlayerIndex = 0;

    _rollOffState = currentSt.copyWith(
      isRolling: false,
      pendingRollerIds: const <String>[],
      rollsByPlayer: updatedRolls,
      lastDiceTextByPlayer: updatedDiceText,
      finalOrderIds: finalIds,
    );

    final compactOrder = <String>[
      for (var i = 0; i < _players.length; i++)
        '${i + 1}. ${_players[i].name}',
    ].join(' • ');

    final detailedOrder = <String>[
      for (var i = 0; i < _players.length; i++)
        '${i + 1}-й: ${_players[i].name} (${(updatedRolls[_players[i].id] ?? const <int>[]).join(" → ")})',
    ].join(', ');

    _emitBanner(
      tag: 'ОЧЕРЁДНОСТЬ ХОДОВ',
      title: '1-м ходит ${_players.first.name}!',
      subtitle: compactOrder,
      tone: ConsoleBannerTone.monopoly,
    );

    _recordEvent(
      actor: _players.first,
      category: ChronicleCategory.system,
      title: 'Очерёдность определена: 1-м ходит ${_players.first.name}',
      details: 'Итоги жеребьёвки: $detailedOrder.',
      tileIndex: 0,
    );

    _safeNotify();

    if (enableAnimations) {
      await Future<void>.delayed(const Duration(milliseconds: 1450));
      if (!_isValidSession(gen) || _phase != TurnPhase.determiningOrder) {
        return;
      }
    }

    _rollOffState = null;
    _currentPlayerIndex = 0;
    _phase = TurnPhase.waitingForRoll;
    _maybeArmTurnHandoff(currentPlayer);
    if (!_awaitingTurnHandoff &&
        currentPlayer != null &&
        !currentPlayer!.isBot) {
      _lastHumanTouchPlayerId = currentPlayer!.id;
    }
    _netWorthHistory.clear();
    _captureNetWorthRoundPoint(1);
    await _persistState();
    _safeNotify();
    _scheduleBotIfNeeded();
  }

  List<String> _findTiedPlayerIds(Map<String, List<int>> rollsByPlayer) {
    final buckets = <String, List<String>>{};
    for (final p in _players) {
      if (p.isBankrupt) continue;
      final hist = rollsByPlayer[p.id] ?? const <int>[];
      final signature = hist.join(',');
      (buckets[signature] ??= <String>[]).add(p.id);
    }
    final tiedSet = <String>{};
    for (final group in buckets.values) {
      if (group.length >= 2) {
        tiedSet.addAll(group);
      }
    }
    return _players
        .where((p) => tiedSet.contains(p.id))
        .map((p) => p.id)
        .toList(growable: false);
  }

  int _compareRollHistoriesDesc(List<int> a, List<int> b) {
    final len = min(a.length, b.length);
    for (var i = 0; i < len; i++) {
      if (a[i] != b[i]) {
        return b[i].compareTo(a[i]);
      }
    }
    return b.length.compareTo(a.length);
  }

  void _scheduleBotRollOffIfNeeded() {
    final st = _rollOffState;
    if (_phase != TurnPhase.determiningOrder ||
        st == null ||
        st.isRolling ||
        st.isComplete) {
      return;
    }
    final roller = activeRollOffPlayer;
    if (roller == null || !roller.isBot || roller.isBankrupt) return;

    final gen = _sessionGeneration;
    final expectedRollerId = roller.id;
    final expectedRound = st.round;

    Future<void>(() async {
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 520));
      }
      if (!_isValidSession(gen) || _phase != TurnPhase.determiningOrder) return;
      final live = _rollOffState;
      if (live == null ||
          live.isRolling ||
          live.isComplete ||
          live.activeRollerId != expectedRollerId ||
          live.round != expectedRound) {
        return;
      }
      final bot = playerById(expectedRollerId);
      if (bot == null || !bot.isBot || bot.isBankrupt) return;
      await rollForTurnOrder();
    });
  }

  void configureMultiplayerClient({
    required String roomCode,
    required String localPlayerId,
    required void Function(RemotePlayerAction action) onSendRemoteAction,
    Map<String, dynamic>? initialSnapshot,
  }) {
    _cancelInactivityTimer();
    _sessionGeneration++;
    _isMultiplayer = true;
    _isMultiplayerHost = false;
    _isSpectator = false;
    _roomCode = roomCode;
    _localPlayerId = localPlayerId;
    _onBroadcastSnapshot = null;
    _onSendRemoteAction = onSendRemoteAction;
    _onPlayerInactivityTimeout = null;
    _lastLocalActivityPingAt = null;
    _lastAppliedSnapshotSeq = -1;
    if (initialSnapshot != null) {
      applyMultiplayerSnapshot(initialSnapshot);
    }
  }

  /// Configures the game in TV / Living-Room Spectator mode (`localPlayerId == null`),
  /// displaying the full board, dice, banners, and live state without occupying a player seat.
  void configureMultiplayerSpectator({
    required String roomCode,
    Map<String, dynamic>? initialSnapshot,
  }) {
    _cancelInactivityTimer();
    _sessionGeneration++;
    _isMultiplayer = true;
    _isMultiplayerHost = false;
    _isSpectator = true;
    _roomCode = roomCode;
    _localPlayerId = null;
    _onBroadcastSnapshot = null;
    _onSendRemoteAction = null;
    _onPlayerInactivityTimeout = null;
    _lastLocalActivityPingAt = null;
    _lastAppliedSnapshotSeq = -1;
    if (initialSnapshot != null) {
      applyMultiplayerSnapshot(initialSnapshot);
    } else {
      _safeNotify();
    }
  }

  /// Promotes an online Guest to authoritative Host when the previous Host
  /// is kicked for 60s inactivity, seamlessly continuing the match.
  void promoteClientToMultiplayerHost({
    required Map<String, dynamic> snapshot,
    required void Function(Map<String, dynamic> snapshot) onBroadcastSnapshot,
    void Function(String playerId)? onPlayerInactivityTimeout,
  }) {
    if (!_isMultiplayer) return;
    _applySnapshotStateInternal(snapshot);
    _isMultiplayerHost = true;
    _onSendRemoteAction = null;
    _onBroadcastSnapshot = onBroadcastSnapshot;
    _onPlayerInactivityTimeout = onPlayerInactivityTimeout;

    // Seed shuffled event decks so the newly promoted host can draw cards
    _chanceDeck
      ..clear()
      ..addAll(_chanceDeckSource)
      ..shuffle(_random);
    _chestDeck
      ..clear()
      ..addAll(_chestDeckSource)
      ..shuffle(_random);

    _trackedAwaitedKey = null;
    _safeNotify();
    _resumeBotControlIfNeeded();
  }

  /// Restores an authoritative online Host directly from a saved `sessionStorage`
  /// snapshot after an accidental browser refresh (`F5` / mobile pull-to-refresh).
  void restoreMultiplayerHostFromSnapshot({
    required String roomCode,
    required String localPlayerId,
    required Map<String, dynamic> snapshot,
    required void Function(Map<String, dynamic> snapshot) onBroadcastSnapshot,
    void Function(String playerId)? onPlayerInactivityTimeout,
  }) {
    _cancelInactivityTimer();
    _sessionGeneration++;
    _isMultiplayer = true;
    _isMultiplayerHost = true;
    _isSpectator = false;
    _roomCode = roomCode;
    _localPlayerId = localPlayerId;
    _onSendRemoteAction = null;
    _onBroadcastSnapshot = onBroadcastSnapshot;
    _onPlayerInactivityTimeout = onPlayerInactivityTimeout;
    _lastLocalActivityPingAt = null;
    _lastAppliedSnapshotSeq = -1;

    _applySnapshotStateInternal(snapshot);

    _chanceDeck
      ..clear()
      ..addAll(_chanceDeckSource)
      ..shuffle(_random);
    _chestDeck
      ..clear()
      ..addAll(_chestDeckSource)
      ..shuffle(_random);

    _trackedAwaitedKey = null;
    _safeNotify();
    _resumeBotControlIfNeeded();
  }

  Map<String, dynamic> exportMultiplayerSnapshot() {
    _snapshotSeq++;
    final remainingMs = _inactivityDeadline == null
        ? null
        : max(0, _inactivityDeadline!.difference(DateTime.now()).inMilliseconds);
    return <String, dynamic>{
      'seq': _snapshotSeq,
      'boardId': _selectedBoardId.code,
      'customBoard': _customBoard?.toJson(),
      'players': _players.map((p) => p.toJson()).toList(),
      'properties': _properties.values.map((p) => p.toJson()).toList(),
      'currentPlayerIndex': _currentPlayerIndex,
      'die1': _die1,
      'die2': _die2,
      'consecutiveDoubles': _consecutiveDoubles,
      'extraRollGranted': _extraRollGranted,
      'activeEventCardId': _activeEventCard?.id,
      'auction': _auctionState?.toJson(),
      'tradeOffer': _activeTradeOffer?.toJson(),
      'pendingMortgageTransfers':
          _pendingMortgageTransfers.map((m) => m.toJson()).toList(),
      'mortgageTransferBatchTotal': _mortgageTransferBatchTotal,
      'phaseAfterMortgageTransfers': _phaseAfterMortgageTransfers.index,
      'advanceTurnAfterMortgageTransfers': _advanceTurnAfterMortgageTransfers,
      'rollOff': _rollOffState?.toJson(),
      'phaseBeforeTrade': _phaseBeforeTrade.index,
      'banner': _latestBanner?.toJson(),
      'cameraFocus': _latestCameraFocus?.toJson(),
      'rulesConfig': _rulesConfig.toJson(),
      'speedDieFace': _speedDieFace?.index,
      'pendingTycoonRush': _pendingTycoonRush,
      'freeParkingPot': _freeParkingPot,
      'reactions': _activeReactions.values.map((r) => r.toJson()).toList(),
      'pendingCreditorId': _pendingCreditorId,
      'winnerId': _winner?.id,
      'turnNumber': _turnNumber,
      'phase': _phase.index,
      'inactivityRemainingMs': remainingMs,
      'chronicle': _chronicle.take(45).map((e) => e.toJson()).toList(),
      'netWorthHistory': _netWorthHistory.map((p) => p.toJson()).toList(),
      'rentEarnedByTile': <String, int>{
        for (final entry in _rentEarnedByTile.entries)
          entry.key.toString(): entry.value,
      },
    };
  }

  void applyMultiplayerSnapshot(Map<String, dynamic> snapshot) {
    if (!_isMultiplayer || _isMultiplayerHost) return;
    final seq = (snapshot['seq'] as int?) ?? 0;
    if (seq < _lastAppliedSnapshotSeq) return;
    _lastAppliedSnapshotSeq = seq;

    _applySnapshotStateInternal(snapshot);

    final remainingMs = snapshot['inactivityRemainingMs'] as int?;
    if (remainingMs != null && awaitedMultiplayerHumanPlayer != null) {
      _armClientCountdownDisplay(Duration(milliseconds: remainingMs));
    } else {
      _cancelInactivityTimer();
    }

    if (!_disposed) {
      notifyListeners();
    }
  }

  void _applySnapshotStateInternal(Map<String, dynamic> snapshot) {
    final prevActivePos = currentPlayer?.position;

    final rawPlayers = (snapshot['players'] as List<dynamic>? ?? <dynamic>[])
        .cast<Map<String, dynamic>>();
    final rawProps = (snapshot['properties'] as List<dynamic>? ?? <dynamic>[])
        .cast<Map<String, dynamic>>();

    _players = rawPlayers.map(Player.fromJson).toList();
    _properties.clear();
    for (final tile in tiles) {
      if (tile.isPurchasable) {
        _properties[tile.index] = PropertyState(tileIndex: tile.index);
      }
    }
    for (final item in rawProps) {
      final state = PropertyState.fromJson(item);
      _properties[state.tileIndex] = state;
    }

    _currentPlayerIndex = ((snapshot['currentPlayerIndex'] as int?) ?? 0)
        .clamp(0, max(0, _players.length - 1));
    _die1 = (snapshot['die1'] as int?) ?? 1;
    _die2 = (snapshot['die2'] as int?) ?? 1;
    _consecutiveDoubles = (snapshot['consecutiveDoubles'] as int?) ?? 0;
    _extraRollGranted = (snapshot['extraRollGranted'] as bool?) ?? false;
    _pendingCreditorId = snapshot['pendingCreditorId'] as String?;
    _turnNumber = (snapshot['turnNumber'] as int?) ?? 1;
    final rawCustomBoard = snapshot['customBoard'] as Map<String, dynamic>?;
    if (rawCustomBoard != null) {
      final parsedCustom = CustomBoardMap.fromJson(rawCustomBoard);
      _customBoard = parsedCustom;
      _customTiles = parsedCustom.buildTiles();
      _selectedBoardId = parsedCustom.baseTemplateId;
    } else {
      _customBoard = null;
      _customTiles = null;
      _selectedBoardId = GameBoardId.fromCode(snapshot['boardId'] as String?);
    }
    _snapshotSeq = max(_snapshotSeq, (snapshot['seq'] as int?) ?? 0);

    final prevPhase = _phase;
    final phaseIdx = (snapshot['phase'] as int?) ?? 1;
    _phase = TurnPhase.values[phaseIdx.clamp(0, TurnPhase.values.length - 1)];

    final rawNetWorthHist =
        snapshot['netWorthHistory'] as List<dynamic>? ?? <dynamic>[];
    _netWorthHistory
      ..clear()
      ..addAll(
        rawNetWorthHist
            .whereType<Map<String, dynamic>>()
            .map(NetWorthRoundPoint.fromJson),
      );

    _rentEarnedByTile.clear();
    final rawRentMap = snapshot['rentEarnedByTile'] as Map<String, dynamic>?;
    if (rawRentMap != null) {
      for (final entry in rawRentMap.entries) {
        final k = int.tryParse(entry.key);
        final v = (entry.value as num?)?.toInt() ?? 0;
        if (k != null && v > 0) {
          _rentEarnedByTile[k] = v;
        }
      }
    }

    if (_phase == TurnPhase.gameOver && prevPhase != TurnPhase.gameOver) {
      _completedMatchStatsToken++;
    }

    final cardId = snapshot['activeEventCardId'] as String?;
    _activeEventCard = _findCardById(cardId);

    final rawAuction = snapshot['auction'] as Map<String, dynamic>?;
    _auctionState = rawAuction != null ? AuctionState.fromJson(rawAuction) : null;

    final rawTrade = snapshot['tradeOffer'] as Map<String, dynamic>?;
    _activeTradeOffer = rawTrade != null ? TradeOffer.fromJson(rawTrade) : null;

    final rawPendingMortgages =
        snapshot['pendingMortgageTransfers'] as List<dynamic>? ?? <dynamic>[];
    _pendingMortgageTransfers = rawPendingMortgages
        .whereType<Map<String, dynamic>>()
        .map(PendingMortgageTransfer.fromJson)
        .toList();
    _mortgageTransferBatchTotal =
        (snapshot['mortgageTransferBatchTotal'] as int?) ??
            _pendingMortgageTransfers.length;
    final afterMortIdx = (snapshot['phaseAfterMortgageTransfers'] as int?) ??
        TurnPhase.waitingForRoll.index;
    _phaseAfterMortgageTransfers = TurnPhase
        .values[afterMortIdx.clamp(0, TurnPhase.values.length - 1)];
    _advanceTurnAfterMortgageTransfers =
        (snapshot['advanceTurnAfterMortgageTransfers'] as bool?) ?? false;

    final rawRollOff = snapshot['rollOff'] as Map<String, dynamic>?;
    _rollOffState = rawRollOff != null
        ? TurnOrderRollOffState.fromJson(rawRollOff)
        : null;

    final beforeTradeIdx = (snapshot['phaseBeforeTrade'] as int?) ??
        TurnPhase.waitingForRoll.index;
    _phaseBeforeTrade = TurnPhase
        .values[beforeTradeIdx.clamp(0, TurnPhase.values.length - 1)];

    final rawBanner = snapshot['banner'] as Map<String, dynamic>?;
    if (rawBanner != null) {
      final parsedBanner = ConsoleBannerEvent.fromJson(rawBanner);
      if (_latestBanner == null || parsedBanner.seq != _latestBanner!.seq) {
        _latestBanner = parsedBanner;
      }
    }

    final rawCameraFocus = snapshot['cameraFocus'] as Map<String, dynamic>?;
    if (rawCameraFocus != null) {
      final parsedFocus = CameraFocusEvent.fromJson(rawCameraFocus);
      if (_latestCameraFocus == null ||
          parsedFocus.seq != _latestCameraFocus!.seq) {
        _latestCameraFocus = parsedFocus;
      }
    }

    final rawRules = snapshot['rulesConfig'] as Map<String, dynamic>?;
    _rulesConfig = rawRules != null
        ? GameRulesConfig.fromJson(rawRules)
        : const GameRulesConfig();
    final speedIdx = snapshot['speedDieFace'] as int?;
    _speedDieFace = (speedIdx != null &&
            speedIdx >= 0 &&
            speedIdx < SpeedDieFace.values.length)
        ? SpeedDieFace.values[speedIdx]
        : null;
    _pendingTycoonRush = (snapshot['pendingTycoonRush'] as bool?) ?? false;
    _freeParkingPot = (snapshot['freeParkingPot'] as int?) ?? 0;

    final rawReactions =
        snapshot['reactions'] as List<dynamic>? ?? const <dynamic>[];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final item in rawReactions) {
      if (item is! Map<String, dynamic>) continue;
      final parsed = PlayerReactionEvent.fromJson(item);
      if (parsed.playerId.isEmpty) continue;
      if (nowMs - parsed.createdAtMs > 4000) continue;
      final existing = _activeReactions[parsed.playerId];
      if (existing == null || parsed.seq > existing.seq) {
        _triggerPlayerReaction(
          parsed.playerId,
          parsed.kind,
          broadcast: false,
          explicitSeq: parsed.seq,
          explicitCreatedAtMs: parsed.createdAtMs,
        );
      }
    }

    final winnerId = snapshot['winnerId'] as String?;
    _winner = playerById(winnerId);

    _chronicle.clear();
    final rawChronicle = snapshot['chronicle'] as List<dynamic>? ?? <dynamic>[];
    for (final item in rawChronicle) {
      if (item is Map<String, dynamic>) {
        _chronicle.add(ChronicleEntry.fromJson(item));
      }
    }

    final newActivePos = currentPlayer?.position;
    if (_selectedTileIndex == null || prevActivePos != newActivePos) {
      _selectedTileIndex = newActivePos ?? 0;
    }
  }

  EventCard? _findCardById(String? id) {
    if (id == null) return null;
    final custom = _customBoard;
    if (custom != null) {
      for (final c in custom.customChanceCards) {
        if (c.id == id) return c;
      }
      for (final c in custom.customChestCards) {
        if (c.id == id) return c;
      }
    }
    for (final c in BelyBoardRepository.chanceCards) {
      if (c.id == id) return c;
    }
    for (final c in BelyBoardRepository.chestCards) {
      if (c.id == id) return c;
    }
    for (final c in MoscowBoardRepository.chanceCards) {
      if (c.id == id) return c;
    }
    for (final c in MoscowBoardRepository.chestCards) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Called by UI pointer/touch listener to confirm the local player is
  /// actively interacting with the game while it is their turn to act.
  void notifyLocalUserActivity() {
    if (!_isMultiplayer) return;
    final awaited = awaitedMultiplayerHumanPlayer;
    if (awaited == null || awaited.id != _localPlayerId) return;

    final now = DateTime.now();
    if (_lastLocalActivityPingAt != null &&
        now.difference(_lastLocalActivityPingAt!) <
            const Duration(seconds: 3)) {
      return;
    }
    _lastLocalActivityPingAt = now;

    if (_isMultiplayerHost) {
      recordPlayerActivity(_localPlayerId!);
    } else {
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'activity_ping'),
      );
    }
  }

  /// Resets the 60-second inactivity clock on the Host when [playerId]
  /// performs an action or sends an activity heartbeat.
  void recordPlayerActivity(String playerId) {
    if (!_isMultiplayer || !_isMultiplayerHost) return;
    final awaited = awaitedMultiplayerHumanPlayer;
    if (awaited == null || awaited.id != playerId) return;
    _armHostInactivityDeadline();
    _safeNotify();
  }

  Future<void> handleAuthorizedRemoteAction(
    String playerId,
    RemotePlayerAction action,
  ) async {
    if (!_isMultiplayer || !_isMultiplayerHost) return;

    if (action.type == 'activity_ping') {
      recordPlayerActivity(playerId);
      return;
    }
    if (action.type == 'reaction') {
      final kindIdx = (action.amount ?? 0).clamp(
        0,
        QuickReactionKind.values.length - 1,
      );
      _triggerPlayerReaction(
        playerId,
        QuickReactionKind.values[kindIdx],
        broadcast: true,
      );
      return;
    }

    recordPlayerActivity(playerId);

    switch (action.type) {
      case 'roll_order':
        if (_phase == TurnPhase.determiningOrder &&
            _rollOffState?.activeRollerId == playerId) {
          await rollForTurnOrder();
        }
        return;
      case 'auction_bid':
        if (_phase == TurnPhase.auction &&
            _auctionState?.currentBidderId == playerId) {
          placeAuctionBid(increment: action.amount ?? 10);
        }
        return;
      case 'auction_pass':
        if (_phase == TurnPhase.auction &&
            _auctionState?.currentBidderId == playerId) {
          passAuction();
        }
        return;
      case 'accept_trade':
        if (_phase == TurnPhase.awaitingTradeResponse &&
            _activeTradeOffer?.recipientId == playerId) {
          acceptActiveTrade();
        }
        return;
      case 'decline_trade':
        if (_phase == TurnPhase.awaitingTradeResponse &&
            _activeTradeOffer?.recipientId == playerId) {
          declineActiveTrade();
        }
        return;
      case 'counter_trade':
        if (_phase == TurnPhase.awaitingTradeResponse &&
            _activeTradeOffer?.recipientId == playerId &&
            action.payload != null) {
          final parsed = TradeOffer.fromJson(action.payload!);
          if (parsed.proposerId == playerId &&
              parsed.recipientId == _activeTradeOffer!.proposerId) {
            counterActiveTrade(parsed);
          }
        }
        return;
      case 'cancel_trade':
        if (_phase == TurnPhase.awaitingTradeResponse &&
            _activeTradeOffer?.proposerId == playerId) {
          cancelActiveTrade();
        }
        return;
      case 'propose_trade':
        if (currentPlayer?.id == playerId && action.payload != null) {
          proposeTrade(TradeOffer.fromJson(action.payload!));
        }
        return;
      case 'resolve_mortgage_transfer':
        if (_phase == TurnPhase.resolvingMortgageTransfer &&
            activeMortgageTransfer?.ownerId == playerId) {
          resolvePendingMortgageTransfer(
            unmortgageNow: (action.amount ?? 0) > 0,
          );
        }
        return;
    }

    if (currentPlayer?.id != playerId) return;

    switch (action.type) {
      case 'roll':
        await rollDiceAndMove();
      case 'choose_bus':
        if (action.amount != null) {
          await chooseBusMove(action.amount!);
        }
      case 'play_action_card':
        if (action.amount != null &&
            action.amount! >= 0 &&
            action.amount! < ActionCardKind.values.length) {
          await playActionCard(ActionCardKind.values[action.amount!]);
        }
      case 'buy':
        buyCurrentProperty();
      case 'skip_buy':
        skipBuyingProperty();
      case 'resolve_card':
        await resolveActiveEventCard();
      case 'end_turn':
        endTurn();
      case 'build':
        if (action.tileIndex != null) buildStructure(action.tileIndex!);
      case 'sell_building':
        if (action.tileIndex != null) sellStructure(action.tileIndex!);
      case 'mortgage':
        if (action.tileIndex != null) mortgageProperty(action.tileIndex!);
      case 'unmortgage':
        if (action.tileIndex != null) unmortgageProperty(action.tileIndex!);
      case 'pay_jail_fine':
        payJailFine();
      case 'use_jail_card':
        useJailFreeCard();
      case 'auto_liquidate':
        autoLiquidateToCoverDebt();
      case 'bankrupt':
        declareBankruptcy();
    }
  }

  void convertDisconnectedPlayerToBot(
    String playerId, {
    bool isInactivityKick = false,
    bool scheduleBotActions = true,
  }) {
    if (!_isMultiplayer || !_isMultiplayerHost) return;
    final p = playerById(playerId);
    if (p == null || p.isBot || p.isBankrupt) return;
    final idx = _players.indexWhere((pl) => pl.id == playerId);
    if (idx == -1) return;

    final cleanBaseName = p.name.endsWith(' (ИИ)')
        ? p.name.substring(0, p.name.length - 5)
        : p.name;

    final asBot = Player(
      id: p.id,
      name: '$cleanBaseName (ИИ)',
      isBot: true,
      colorValue: p.colorValue,
      token: p.token,
      cash: p.cash,
      position: p.position,
      inJail: p.inJail,
      jailTurns: p.jailTurns,
      jailFreeCards: p.jailFreeCards,
      isBankrupt: p.isBankrupt,
    );
    _players = List<Player>.of(_players)..[idx] = asBot;

    if (isInactivityKick) {
      _emitBanner(
        tag: 'ТАЙМ-АУТ 60 СЕК',
        title: '$cleanBaseName исключён за неактивность',
        subtitle: 'Управление передано автопилоту ИИ',
        tone: ConsoleBannerTone.alert,
      );
      _recordEvent(
        actor: asBot,
        category: ChronicleCategory.system,
        title: '$cleanBaseName исключён за неактивность — играет ИИ',
        details:
            'Участник не проявлял активности в течение 60 секунд и покинул сетевую партию. Управление передано ИИ.',
        balanceAfter: asBot.cash,
      );
    } else {
      _recordEvent(
        actor: asBot,
        category: ChronicleCategory.system,
        title: '$cleanBaseName отключился — играет ИИ',
        details: 'Управление активами участника передано автопилоту ИИ.',
        balanceAfter: asBot.cash,
      );
    }
    _safeNotify();

    if (scheduleBotActions) {
      _resumeBotControlIfNeeded();
    }
  }

  void _resumeBotControlIfNeeded() {
    if (_phase == TurnPhase.determiningOrder) {
      _scheduleBotRollOffIfNeeded();
      return;
    }
    if (_phase == TurnPhase.resolvingMortgageTransfer) {
      _scheduleBotMortgageTransferIfNeeded();
      return;
    }
    if (_phase == TurnPhase.auction) {
      final bidder = activeAuctionBidder;
      if (bidder != null && bidder.isBot) {
        _scheduleBotAuctionStepIfNeeded();
      }
      return;
    }
    if (_phase == TurnPhase.awaitingTradeResponse && _activeTradeOffer != null) {
      final recipient = playerById(_activeTradeOffer!.recipientId);
      final proposer = playerById(_activeTradeOffer!.proposerId);
      if (recipient != null && recipient.isBot) {
        _scheduleBotTradeResponse(recipient, _activeTradeOffer!);
        return;
      }
      if (proposer != null && proposer.isBot) {
        cancelActiveTrade();
        return;
      }
    }

    final active = currentPlayer;
    if (active != null && active.isBot && !active.isBankrupt) {
      if (_phase == TurnPhase.waitingForRoll) {
        _scheduleBotIfNeeded();
      } else if (_phase == TurnPhase.awaitingBuyDecision) {
        _executeBotBuyDecision(active, tiles[active.position]);
      } else if (_phase == TurnPhase.showingEventCard) {
        resolveActiveEventCard();
      } else if (_phase == TurnPhase.resolvingDebt) {
        _enterDebtOrBankruptcy();
      } else if (_phase == TurnPhase.readyToEndTurn) {
        _scheduleBotEndTurn();
      }
    }
  }

  bool ownsFullDistrict(String playerId, DistrictGroup group) {
    final groupTiles = _tilesInGroup(group);
    return groupTiles.every(
      (tile) => propertyStateOf(tile.index).ownerId == playerId,
    );
  }

  bool districtHasNoMortgages(DistrictGroup group) {
    final groupTiles = _tilesInGroup(group);
    return groupTiles.every((tile) => !propertyStateOf(tile.index).isMortgaged);
  }

  int calculateRent(int tileIndex, {int? diceRoll}) {
    final tile = tiles[tileIndex];
    if (!tile.isPurchasable) return 0;
    final state = propertyStateOf(tileIndex);
    final ownerId = state.ownerId;
    if (ownerId == null || state.isMortgaged) return 0;
    if (_rulesConfig.noRentInJail && playerById(ownerId)?.inJail == true) {
      return 0;
    }

    switch (tile.type) {
      case TileType.street:
        if (state.level > 0) {
          return tile.rents[state.level.clamp(0, tile.rents.length - 1)];
        }
        final baseRent = tile.rents.first;
        final group = tile.group;
        if (group != null &&
            ownsFullDistrict(ownerId, group) &&
            districtHasNoMortgages(group)) {
          return baseRent * 2;
        }
        return baseRent;

      case TileType.transport:
        final ownedCount = tiles
            .where(
              (t) =>
                  t.type == TileType.transport &&
                  propertyStateOf(t.index).ownerId == ownerId &&
                  !propertyStateOf(t.index).isMortgaged,
            )
            .length;
        if (ownedCount <= 0) return 0;
        return 25 * (1 << (ownedCount - 1));

      case TileType.utility:
        final ownedCount = tiles
            .where(
              (t) =>
                  t.type == TileType.utility &&
                  propertyStateOf(t.index).ownerId == ownerId &&
                  !propertyStateOf(t.index).isMortgaged,
            )
            .length;
        final roll = diceRoll ?? diceTotal;
        if (ownedCount >= 2) return roll * 10;
        if (ownedCount == 1) return roll * 4;
        return 0;

      default:
        return 0;
    }
  }

  String describeRentCalculation(int tileIndex, {int? diceRoll}) {
    final tile = tiles[tileIndex];
    final state = propertyStateOf(tileIndex);
    final ownerId = state.ownerId;
    if (ownerId == null) return 'Объект свободен.';
    if (state.isMortgaged) return 'Объект в залоге — рента не взимается.';

    final rent = calculateRent(tileIndex, diceRoll: diceRoll);
    switch (tile.type) {
      case TileType.street:
        if (state.level >= 5) {
          return 'Открыт Бизнес-центр ★ — ставка аренды $rent млн.';
        }
        if (state.level > 0) {
          return 'Открыто филиалов: ${state.level} — ставка аренды $rent млн.';
        }
        final group = tile.group;
        if (group != null &&
            ownsFullDistrict(ownerId, group) &&
            districtHasNoMortgages(group)) {
          return 'Владелец собрал весь квартал «${group.title}» — базовая аренда удвоена (${tile.rents.first} млн × 2 = $rent млн).';
        }
        return 'Базовая аренда объекта без филиалов ($rent млн).';

      case TileType.transport:
        final ownedCount = tiles
            .where(
              (t) =>
                  t.type == TileType.transport &&
                  propertyStateOf(t.index).ownerId == ownerId &&
                  !propertyStateOf(t.index).isMortgaged,
            )
            .length;
        return 'У владельца $ownedCount из 4 транспортных узлов города — тариф $rent млн.';

      case TileType.utility:
        final ownedCount = tiles
            .where(
              (t) =>
                  t.type == TileType.utility &&
                  propertyStateOf(t.index).ownerId == ownerId &&
                  !propertyStateOf(t.index).isMortgaged,
            )
            .length;
        final mult = ownedCount >= 2 ? 10 : 4;
        final roll = diceRoll ?? diceTotal;
        return 'У владельца $ownedCount из 2 сервисных сетей — тариф $mult× от суммы кубиков ($roll × $mult = $rent млн).';

      default:
        return '';
    }
  }

  bool canBuildOn(int tileIndex, [String? forPlayerId]) {
    final actorId = forPlayerId ?? currentPlayer?.id;
    if (actorId == null) return false;
    final actor = playerById(actorId);
    if (actor == null || actor.isBankrupt) return false;

    final tile = tiles[tileIndex];
    if (tile.type != TileType.street || tile.group == null) return false;
    final state = propertyStateOf(tileIndex);
    if (state.ownerId != actorId || state.isMortgaged || state.level >= 5) {
      return false;
    }
    final buildCost = actor.buildDiscountActive
        ? (tile.houseCost ~/ 2)
        : tile.houseCost;
    if (actor.cash < buildCost) return false;
    if (state.level < 4 && availableCityBranches <= 0) return false;
    if (state.level == 4 && availableCityCenters <= 0) return false;

    final group = tile.group!;
    if (!_rulesConfig.buildWithoutMonopoly) {
      if (!ownsFullDistrict(actorId, group) || !districtHasNoMortgages(group)) {
        return false;
      }
      final groupStates = _tilesInGroup(group)
          .map((t) => propertyStateOf(t.index).level);
      final minLevel = groupStates.reduce(min);
      return state.level <= minLevel;
    } else {
      final ownedGroupLevels = _tilesInGroup(group)
          .where((t) => propertyStateOf(t.index).ownerId == actorId)
          .map((t) => propertyStateOf(t.index).level);
      final minLevel = ownedGroupLevels.reduce(min);
      return state.level <= minLevel;
    }
  }

  bool canSellBuildingOn(int tileIndex, [String? forPlayerId]) {
    final actorId = forPlayerId ?? currentPlayer?.id;
    if (actorId == null) return false;
    final tile = tiles[tileIndex];
    if (tile.type != TileType.street || tile.group == null) return false;
    final state = propertyStateOf(tileIndex);
    if (state.ownerId != actorId || state.level <= 0) return false;

    final groupStates = _tilesInGroup(tile.group!)
        .map((t) => propertyStateOf(t.index).level);
    final maxLevel = groupStates.reduce(max);
    return state.level >= maxLevel;
  }

  bool canMortgage(int tileIndex, [String? forPlayerId]) {
    final actorId = forPlayerId ?? currentPlayer?.id;
    if (actorId == null) return false;
    final tile = tiles[tileIndex];
    if (!tile.isPurchasable) return false;
    final state = propertyStateOf(tileIndex);
    if (state.ownerId != actorId || state.isMortgaged || state.level > 0) {
      return false;
    }
    if (tile.group != null) {
      final anyBuildings = _tilesInGroup(tile.group!)
          .any((t) => propertyStateOf(t.index).level > 0);
      if (anyBuildings) return false;
    }
    return true;
  }

  bool canUnmortgage(int tileIndex, [String? forPlayerId]) {
    final actorId = forPlayerId ?? currentPlayer?.id;
    if (actorId == null) return false;
    final actor = playerById(actorId);
    if (actor == null) return false;
    final tile = tiles[tileIndex];
    if (!tile.isPurchasable) return false;
    final state = propertyStateOf(tileIndex);
    return state.ownerId == actorId &&
        state.isMortgaged &&
        actor.cash >= tile.unmortgageCost;
  }

  bool buildStructure(int tileIndex) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'build', tileIndex: tileIndex),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null || !canBuildOn(tileIndex, actor.id)) return false;
    final tile = tiles[tileIndex];
    final state = propertyStateOf(tileIndex);
    final nextLevel = state.level + 1;
    final buildCost = actor.buildDiscountActive
        ? (tile.houseCost ~/ 2)
        : tile.houseCost;
    final updatedActor = actor.copyWith(
      cash: actor.cash - buildCost,
      buildDiscountActive: false,
    );

    _updatePlayer(updatedActor);
    _properties[tileIndex] = state.copyWith(level: nextLevel);

    final newRent = calculateRent(tileIndex);
    final label = nextLevel == 5 ? 'Бизнес-центр ★' : 'филиал №$nextLevel';
    if (nextLevel == 5) {
      _emitCameraFocus(
        tileIndex: tileIndex,
        reason: 'business_center',
      );
    }
    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.building,
      title: 'Открытие: $label на «${tile.shortName}»',
      details:
          'Квартал «${tile.group?.title ?? ""}». Теперь аренда на «${tile.name}» выросла до $newRent млн.',
      amountBadge: '-$buildCost млн',
      isPositiveAmount: false,
      balanceAfter: updatedActor.cash,
      tileIndex: tileIndex,
    );
    _checkSpecialGoalVictory();
    _persistState();
    _safeNotify();
    return true;
  }

  bool sellStructure(int tileIndex) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'sell_building', tileIndex: tileIndex),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null || !canSellBuildingOn(tileIndex, actor.id)) return false;
    final tile = tiles[tileIndex];
    final state = propertyStateOf(tileIndex);
    var levelsSold = 1;
    if (state.level == 5 && availableCityBranches < 4) {
      // Official shortage rule: if fewer than 4 branches remain in bank,
      // liquidate the entire Business Center down to an unimproved lot.
      levelsSold = 5;
    }
    final refund = levelsSold * (tile.houseCost ~/ 2);
    final updatedActor = actor.copyWith(cash: actor.cash + refund);

    _updatePlayer(updatedActor);
    _properties[tileIndex] = state.copyWith(level: state.level - levelsSold);
    final newRent = calculateRent(tileIndex);

    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.building,
      title: 'Продажа филиала: «${tile.shortName}»',
      details:
          'Возвращено 50% стоимости объекта (+$refund млн). Текущая аренда: $newRent млн.',
      amountBadge: '+$refund млн',
      isPositiveAmount: true,
      balanceAfter: updatedActor.cash,
      tileIndex: tileIndex,
    );
    _checkDebtClearedIfResolving();
    _persistState();
    _safeNotify();
    return true;
  }

  bool mortgageProperty(int tileIndex) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'mortgage', tileIndex: tileIndex),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null || !canMortgage(tileIndex, actor.id)) return false;
    final tile = tiles[tileIndex];
    final state = propertyStateOf(tileIndex);
    final updatedActor = actor.copyWith(cash: actor.cash + tile.mortgageValue);

    _updatePlayer(updatedActor);
    _properties[tileIndex] = state.copyWith(isMortgaged: true);

    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.purchase,
      title: 'Передача в залог: «${tile.shortName}»',
      details:
          'Получен кредит ${tile.mortgageValue} млн под залог объекта. Пока объект в залоге, аренда не взимается (выкуп: ${tile.unmortgageCost} млн).',
      amountBadge: '+${tile.mortgageValue} млн',
      isPositiveAmount: true,
      balanceAfter: updatedActor.cash,
      tileIndex: tileIndex,
    );
    _checkDebtClearedIfResolving();
    _persistState();
    _safeNotify();
    return true;
  }

  bool unmortgageProperty(int tileIndex) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'unmortgage', tileIndex: tileIndex),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null || !canUnmortgage(tileIndex, actor.id)) return false;
    final tile = tiles[tileIndex];
    final state = propertyStateOf(tileIndex);
    final updatedActor = actor.copyWith(cash: actor.cash - tile.unmortgageCost);

    _updatePlayer(updatedActor);
    _properties[tileIndex] = state.copyWith(isMortgaged: false);
    final activeRent = calculateRent(tileIndex);

    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.purchase,
      title: 'Выкуп из залога: «${tile.shortName}»',
      details:
          'Погашен залог с комиссией 10% (${tile.unmortgageCost} млн). Объект снова приносит доход ($activeRent млн).',
      amountBadge: '-${tile.unmortgageCost} млн',
      isPositiveAmount: false,
      balanceAfter: updatedActor.cash,
      tileIndex: tileIndex,
    );
    _persistState();
    _safeNotify();
    return true;
  }

  bool payJailFine() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'pay_jail_fine'),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null ||
        awaitingTurnHandoff ||
        !actor.inJail ||
        _phase != TurnPhase.waitingForRoll ||
        actor.cash < 50) {
      return false;
    }
    final updatedActor = actor.copyWith(
      cash: actor.cash - 50,
      inJail: false,
      jailTurns: 0,
    );
    _updatePlayer(updatedActor);
    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.jail,
      title: 'Оплата штрафа в отделе полиции',
      details:
          'Внесён административный штраф 50 млн перед броском кубиков. Участник продолжает маршрут.',
      amountBadge: '-50 млн',
      isPositiveAmount: false,
      balanceAfter: updatedActor.cash,
      tileIndex: 10,
    );
    _persistState();
    _safeNotify();
    return true;
  }

  bool useJailFreeCard() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'use_jail_card'),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null ||
        awaitingTurnHandoff ||
        !actor.inJail ||
        _phase != TurnPhase.waitingForRoll ||
        actor.jailFreeCards <= 0) {
      return false;
    }
    final updatedActor = actor.copyWith(
      inJail: false,
      jailTurns: 0,
      jailFreeCards: actor.jailFreeCards - 1,
    );
    _updatePlayer(updatedActor);
    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.jail,
      title: 'Помощь корпоративного юриста',
      details:
          'Адвокат урегулировал вопрос в Отделе полиции (осталось карт юриста: ${updatedActor.jailFreeCards}).',
      balanceAfter: updatedActor.cash,
      tileIndex: 10,
    );
    _persistState();
    _safeNotify();
    return true;
  }

  Future<void> rollDiceAndMove({int? forcedDie1, int? forcedDie2}) async {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'roll'));
      return;
    }
    final actor = currentPlayer;
    if (actor == null ||
        awaitingTurnHandoff ||
        _phase != TurnPhase.waitingForRoll) {
      return;
    }
    if (!actor.isBot) {
      _lastHumanTouchPlayerId = actor.id;
    }
    final gen = _sessionGeneration;

    _phase = TurnPhase.rolling;
    _extraRollGranted = false;
    _speedDieFace = null;
    _pendingTycoonRush = false;
    _safeNotify();

    if (enableAnimations) {
      for (var i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 85));
        if (!_isValidSession(gen)) return;
        _die1 = _random.nextInt(6) + 1;
        _die2 = _random.nextInt(6) + 1;
        _safeNotify();
      }
    }

    _die1 = forcedDie1 ?? (_random.nextInt(6) + 1);
    _die2 = forcedDie2 ?? (_random.nextInt(6) + 1);
    if (_rulesConfig.speedDieEnabled && actor.hasPassedGoOnce && !actor.inJail) {
      const speedFaces = <SpeedDieFace>[
        SpeedDieFace.one,
        SpeedDieFace.three,
        SpeedDieFace.bus,
        SpeedDieFace.bus,
        SpeedDieFace.tycoon,
        SpeedDieFace.tycoon,
      ];
      _speedDieFace = speedFaces[_random.nextInt(speedFaces.length)];
    }
    _safeNotify();

    if (enableAnimations) {
      // Brief readable pause after dice settle before token begins moving
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!_isValidSession(gen)) return;
    }

    if (actor.inJail) {
      await _handleJailRoll(actor, gen);
      return;
    }

    if (_rulesConfig.snakeEyesBonus && _die1 == 1 && _die2 == 1) {
      final rewarded = currentPlayer!.copyWith(cash: currentPlayer!.cash + 500);
      _updatePlayer(rewarded);
      _emitBanner(
        tag: 'ЗМЕИНЫЕ ГЛАЗА 1:1',
        title: '${rewarded.name} получает +500 млн!',
        subtitle: 'Редкий дубль единиц по домашнему правилу',
        tone: ConsoleBannerTone.deal,
      );
      _recordEvent(
        actor: rewarded,
        category: ChronicleCategory.tax,
        title: 'Змеиные глаза (1:1): бонус +500 млн',
        details: 'Домашнее правило принесло +500 млн за дубль единиц.',
        amountBadge: '+500 млн',
        isPositiveAmount: true,
        balanceAfter: rewarded.cash,
        tileIndex: rewarded.position,
      );
    }

    final liveActor = currentPlayer!;
    var moveStepsCount = diceTotal;
    if (_speedDieFace == SpeedDieFace.one) {
      moveStepsCount += 1;
    } else if (_speedDieFace == SpeedDieFace.three) {
      moveStepsCount += 3;
    } else if (_speedDieFace == SpeedDieFace.tycoon) {
      _pendingTycoonRush = true;
    }

    final startTile = tiles[liveActor.position];
    final targetIndex = (liveActor.position + moveStepsCount) % 40;
    final targetTile = tiles[targetIndex];

    if (isDoubles) {
      _consecutiveDoubles++;
      if (_consecutiveDoubles >= 3) {
        _pendingTycoonRush = false;
        _sendToJail(liveActor);
        _emitBanner(
          tag: 'ПАТРУЛЬ ДПС',
          title: '3 дубля подряд!',
          subtitle: '${liveActor.name} отправляется в Отдел полиции',
          tone: ConsoleBannerTone.alert,
        );
        _recordEvent(
          actor: currentPlayer!,
          category: ChronicleCategory.jail,
          title: '3 дубля подряд ($_die1:$_die2) — в отдел полиции!',
          details:
              'Выпал третий дубль за один ход. За превышение скорости патруль ДПС отправляет вас в Отдел полиции.',
          balanceAfter: currentPlayer!.cash,
          tileIndex: 10,
        );
        _finishPostLandingPhase();
        return;
      }
      _extraRollGranted = true;
      _emitBanner(
        tag: 'ДУБЛЬ $_die1:$_die2',
        title: 'Повторный ход для ${liveActor.name}!',
        subtitle: 'Переход на «${targetTile.shortName}»',
        tone: ConsoleBannerTone.info,
      );
      _recordEvent(
        actor: liveActor,
        category: ChronicleCategory.move,
        title: 'Дубль $_die1:$_die2 ($moveStepsCount) → «${targetTile.shortName}»',
        details:
            'Бросок $_die1 + $_die2${_speedDieFace != null ? ' (${_speedDieFace!.label})' : ''} = $moveStepsCount. Переход с «${startTile.shortName}» на «${targetTile.name}». За дубль положен повторный бросок!',
        tileIndex: targetIndex,
      );
    } else {
      _consecutiveDoubles = 0;
      if (_speedDieFace != SpeedDieFace.bus) {
        _recordEvent(
          actor: liveActor,
          category: ChronicleCategory.move,
          title:
              'Бросок $_die1 + $_die2${_speedDieFace != null ? ' (+${_speedDieFace!.label})' : ''} = $moveStepsCount → «${targetTile.shortName}»',
          details:
              'Перемещение на $moveStepsCount ${_pluralCells(moveStepsCount)}: «${startTile.shortName}» → «${targetTile.name}».',
          tileIndex: targetIndex,
        );
      }
    }

    if (_speedDieFace == SpeedDieFace.bus) {
      if (liveActor.isBot) {
        final chosen = _chooseBotBusMove(liveActor);
        _recordEvent(
          actor: liveActor,
          category: ChronicleCategory.move,
          title: 'Автобус: ${liveActor.name} выбирает ход на $chosen кл.',
          details:
              'Грань «Автобус» на скоростном кубике: выбран шаг $chosen из ($_die1, $_die2, $diceTotal).',
          tileIndex: (liveActor.position + chosen) % 40,
        );
        await _moveSteps(chosen, gen);
      } else {
        _phase = TurnPhase.choosingBusMove;
        _emitBanner(
          tag: 'АВТОБУС',
          title: 'Выберите дистанцию хода',
          subtitle: 'Можно пойти на $_die1, $_die2 или сумму $diceTotal кл.',
          tone: ConsoleBannerTone.info,
        );
        _persistState();
        _safeNotify();
      }
      return;
    }

    await _moveSteps(moveStepsCount, gen);
  }

  Future<void> chooseBusMove(int steps) async {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'choose_bus', amount: steps),
      );
      return;
    }
    final actor = currentPlayer;
    if (actor == null || _phase != TurnPhase.choosingBusMove) return;
    if (steps != _die1 && steps != _die2 && steps != diceTotal) return;
    final dest = tiles[(actor.position + steps) % 40];
    _recordEvent(
      actor: actor,
      category: ChronicleCategory.move,
      title: 'Автобус: ход на $steps → «${dest.shortName}»',
      details:
          'Выбрано перемещение на $steps ${_pluralCells(steps)} по грани «Автобус».',
      tileIndex: dest.index,
    );
    await _moveSteps(steps, _sessionGeneration);
  }

  int _chooseBotBusMove(Player bot) {
    final candidates = <int>{_die1, _die2, diceTotal}.toList(growable: false);
    if (bot.difficulty == BotDifficulty.veryEasy) {
      return diceTotal;
    }
    var bestSteps = diceTotal;
    var bestScore = -100000;
    for (final steps in candidates) {
      final idx = (bot.position + steps) % 40;
      final tile = tiles[idx];
      var score = steps;
      if (tile.type == TileType.goToJail) {
        score -= 500;
      } else if (tile.isPurchasable) {
        final st = propertyStateOf(idx);
        if (st.ownerId == null) {
          score += bot.cash >= tile.price ? 220 : 20;
        } else if (st.ownerId != bot.id && !st.isMortgaged) {
          score -= calculateRent(idx) * 2;
        } else if (st.ownerId == bot.id) {
          score += 40;
        }
      } else if (tile.type == TileType.tax) {
        score -= tile.taxAmount;
      }
      if (score > bestScore) {
        bestScore = score;
        bestSteps = steps;
      }
    }
    return bestSteps;
  }

  Future<void> _handleJailRoll(Player actor, int gen) async {
    if (isDoubles) {
      final freed = actor.copyWith(inJail: false, jailTurns: 0);
      _updatePlayer(freed);
      _consecutiveDoubles = 0;
      _extraRollGranted = false;
      final dest = tiles[(freed.position + diceTotal) % 40];
      _recordEvent(
        actor: freed,
        category: ChronicleCategory.jail,
        title: 'Освобождение по дублю $_die1:$_die2!',
        details:
            'Выпал дубль ($_die1 + $_die2 = $diceTotal) — выход из Отдела полиции без штрафа и переход на «${dest.name}».',
        balanceAfter: freed.cash,
        tileIndex: dest.index,
      );
      await _moveSteps(diceTotal, gen);
      return;
    }

    final nextTurns = actor.jailTurns + 1;
    if (nextTurns >= 3) {
      final updated = actor.copyWith(
        cash: actor.cash - 50,
        inJail: false,
        jailTurns: 0,
      );
      _updatePlayer(updated);
      final dest = tiles[(updated.position + diceTotal) % 40];
      _recordEvent(
        actor: updated,
        category: ChronicleCategory.jail,
        title: '3-й ход в полиции: оплата штрафа и выход',
        details:
            'Дубль не выпал ($_die1:$_die2). По истечении 3 ходов списан штраф 50 млн, переход на $diceTotal кл. → «${dest.name}».',
        amountBadge: '-50 млн',
        isPositiveAmount: false,
        balanceAfter: updated.cash,
        tileIndex: dest.index,
      );
      if (currentPlayer!.cash < 0) {
        _pendingCreditorId = null;
        _enterDebtOrBankruptcy();
        return;
      }
      await _moveSteps(diceTotal, gen);
      return;
    }

    final updated = actor.copyWith(jailTurns: nextTurns);
    _updatePlayer(updated);
    _recordEvent(
      actor: updated,
      category: ChronicleCategory.jail,
      title: 'Задержка в отделе полиции (ход $nextTurns из 3)',
      details:
          'Выпало $_die1 и $_die2 (для бесплатного выхода нужен дубль). На следующем ходу можно снова бросать или оплатить штраф 50 млн.',
      balanceAfter: updated.cash,
      tileIndex: 10,
    );
    _extraRollGranted = false;
    _finishPostLandingPhase();
  }

  Future<void> _moveSteps(
    int steps,
    int gen, {
    int stepDelayMs = 365,
  }) async {
    _phase = TurnPhase.moving;
    _safeNotify();

    final count = steps.abs();
    final direction = steps >= 0 ? 1 : -1;

    for (var i = 0; i < count; i++) {
      final actor = currentPlayer!;
      final prevPos = actor.position;
      final nextPos = (prevPos + direction + 40) % 40;
      var updated = actor.copyWith(position: nextPos);
      if (direction > 0 && nextPos == 0) {
        updated = updated.copyWith(
          cash: updated.cash + 200,
          hasPassedGoOnce: true,
        );
        _emitBanner(
          tag: 'СТАРТ +200 млн',
          title: '${updated.name} завершил круг!',
          subtitle: 'Начислен оборотный бонус +200 млн',
          tone: ConsoleBannerTone.deal,
        );
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.tax,
          title: 'Пройден «Въезд в Белый» (Старт)',
          details:
              'Завершён полный круг по городу Белый — начислен оборотный доход +200 млн.',
          amountBadge: '+200 млн',
          isPositiveAmount: true,
          balanceAfter: updated.cash,
          tileIndex: 0,
        );
      }
      _updatePlayer(updated);
      _selectedTileIndex = nextPos;
      _safeNotify();

      if (enableAnimations) {
        await Future<void>.delayed(Duration(milliseconds: stepDelayMs));
        if (!_isValidSession(gen)) return;
      }
    }

    if (enableAnimations) {
      await Future<void>.delayed(const Duration(milliseconds: 220));
      if (!_isValidSession(gen)) return;
    }

    await _evaluateLandedTile(gen);
  }

  Future<void> _moveDirectlyToTile(
    int targetTile, {
    required bool awardPassStart,
    required int gen,
  }) async {
    final actor = currentPlayer!;
    final distance = (targetTile - actor.position + 40) % 40;
    if (distance == 0) {
      await _evaluateLandedTile(gen);
      return;
    }
    if (awardPassStart) {
      // Calm step-by-step walk even on card moves; slightly brisker if far (>12 tiles)
      final delay = distance <= 12 ? 330 : 210;
      await _moveSteps(distance, gen, stepDelayMs: delay);
      return;
    }

    final updated = actor.copyWith(position: targetTile);
    _updatePlayer(updated);
    _selectedTileIndex = targetTile;
    _safeNotify();
    if (enableAnimations) {
      await Future<void>.delayed(const Duration(milliseconds: 680));
      if (!_isValidSession(gen)) return;
    }
    await _evaluateLandedTile(gen);
  }

  Future<void> _evaluateLandedTile(int gen) async {
    if (!_isValidSession(gen)) return;
    final actor = currentPlayer!;
    final tile = tiles[actor.position];
    _selectedTileIndex = tile.index;

    switch (tile.type) {
      case TileType.start:
        if (_rulesConfig.doubleStartLandingBonus) {
          final boosted = actor.copyWith(cash: actor.cash + 200);
          _updatePlayer(boosted);
          _emitBanner(
            tag: 'СТАРТ ×2',
            title: '${boosted.name} точно на старте!',
            subtitle: 'Дополнительный бонус +200 млн (итого +400 млн)',
            tone: ConsoleBannerTone.deal,
          );
          _recordEvent(
            actor: boosted,
            category: ChronicleCategory.tax,
            title: 'Точное попадание на Старт (+200 млн)',
            details:
                'По домашнему правилу начислен дополнительный бонус +200 млн.',
            amountBadge: '+200 млн',
            isPositiveAmount: true,
            balanceAfter: boosted.cash,
            tileIndex: 0,
          );
        }
        _finishPostLandingPhase();

      case TileType.jail:
        _recordEvent(
          actor: actor,
          category: ChronicleCategory.move,
          title: 'Визит в Отдел полиции',
          details: 'Обычная проверка документов без задержания и штрафов.',
          balanceAfter: actor.cash,
          tileIndex: 10,
        );
        _finishPostLandingPhase();

      case TileType.freeParking:
        if (_rulesConfig.freeParkingJackpot && _freeParkingPot > 0) {
          final pot = _freeParkingPot;
          _freeParkingPot = 0;
          final rewarded = actor.copyWith(cash: actor.cash + pot);
          _updatePlayer(rewarded);
          _emitBanner(
            tag: 'БАНК ПАРКОВКИ',
            title: '${rewarded.name} забирает $pot млн!',
            subtitle: 'Накопленные налоги и штрафы достаются игроку',
            tone: ConsoleBannerTone.deal,
          );
          _recordEvent(
            actor: rewarded,
            category: ChronicleCategory.tax,
            title: 'Банк Бесплатной парковки: +$pot млн',
            details: 'Вы забрали весь накопленный банк штрафов и налогов.',
            amountBadge: '+$pot млн',
            isPositiveAmount: true,
            balanceAfter: rewarded.cash,
            tileIndex: 20,
          );
        } else {
          _recordEvent(
            actor: actor,
            category: ChronicleCategory.move,
            title: 'Отдых: «Лаунж-сквер у набережной»',
            details: 'Бесплатная парковка и отдых.',
            balanceAfter: actor.cash,
            tileIndex: 20,
          );
        }
        _finishPostLandingPhase();

      case TileType.goToJail:
        _sendToJail(actor);
        _emitBanner(
          tag: 'ПАТРУЛЬ ДПС',
          title: 'Инспекция на маршруте!',
          subtitle: '${actor.name} доставлен в Отдел полиции',
          tone: ConsoleBannerTone.alert,
        );
        _recordEvent(
          actor: currentPlayer!,
          category: ChronicleCategory.jail,
          title: 'Патруль ДПС! Отправка в отдел полиции',
          details:
              'Клетка №30 «Инспекция»: перемещение в Отдел полиции без начисления 200 млн за круг.',
          balanceAfter: currentPlayer!.cash,
          tileIndex: 10,
        );
        if (enableAnimations) {
          await Future<void>.delayed(const Duration(milliseconds: 650));
          if (!_isValidSession(gen)) return;
        }
        _finishPostLandingPhase();

      case TileType.tax:
        if (_rulesConfig.freeParkingJackpot) {
          _freeParkingPot += tile.taxAmount;
        }
        final afterCash = actor.cash - tile.taxAmount;
        _recordEvent(
          actor: actor,
          category: ChronicleCategory.tax,
          title: 'Налог: «${tile.name}»',
          details:
              'Обязательный платёж ${tile.taxAmount} млн в бюджет города Белый.',
          amountBadge: '-${tile.taxAmount} млн',
          isPositiveAmount: false,
          balanceAfter: afterCash,
          tileIndex: tile.index,
        );
        _applyCharge(actor, tile.taxAmount, creditorId: null);

      case TileType.chance:
        final card = _drawCard(_chanceDeck, _chanceDeckSource);
        _activeEventCard = card;
        _phase = TurnPhase.showingEventCard;
        _safeNotify();
        if (actor.isBot) {
          if (enableAnimations) {
            await Future<void>.delayed(const Duration(milliseconds: 1250));
          }
          if (_isValidSession(gen)) {
            await resolveActiveEventCard();
          }
        }

      case TileType.chest:
        final card = _drawCard(_chestDeck, _chestDeckSource);
        _activeEventCard = card;
        _phase = TurnPhase.showingEventCard;
        _safeNotify();
        if (actor.isBot) {
          if (enableAnimations) {
            await Future<void>.delayed(const Duration(milliseconds: 1250));
          }
          if (_isValidSession(gen)) {
            await resolveActiveEventCard();
          }
        }

      case TileType.street:
      case TileType.transport:
      case TileType.utility:
        final prop = propertyStateOf(tile.index);
        if (prop.ownerId == null) {
          _phase = TurnPhase.awaitingBuyDecision;
          _safeNotify();
          if (_rulesConfig.alwaysAuction) {
            skipBuyingProperty();
            return;
          }
          if (actor.isBot) {
            if (enableAnimations) {
              await Future<void>.delayed(const Duration(milliseconds: 850));
            }
            if (_isValidSession(gen)) {
              _executeBotBuyDecision(actor, tile);
            }
          }
        } else if (prop.ownerId == actor.id) {
          _recordEvent(
            actor: actor,
            category: ChronicleCategory.move,
            title: 'Своё владение: «${tile.shortName}»',
            details:
                'Игрок остановился на собственном объекте — рента не платится.',
            balanceAfter: actor.cash,
            tileIndex: tile.index,
          );
          _finishPostLandingPhase();
        } else if (prop.isMortgaged) {
          final owner = playerById(prop.ownerId);
          _recordEvent(
            actor: actor,
            category: ChronicleCategory.rent,
            title: 'Рента 0 млн: «${tile.shortName}» в залоге',
            details:
                'Объект принадлежит участнику ${owner?.name ?? ""}, но находится в залоге, поэтому плата не взимается.',
            balanceAfter: actor.cash,
            tileIndex: tile.index,
          );
          _finishPostLandingPhase();
        } else if (actor.rentShieldActive) {
          final owner = playerById(prop.ownerId);
          _updatePlayer(actor.copyWith(rentShieldActive: false));
          _emitBanner(
            tag: 'ЮРИДИЧЕСКИЙ ЩИТ',
            title: '${actor.name} освобождён от ренты!',
            subtitle: 'Карта действия защитила от оплаты «${tile.shortName}»',
            tone: ConsoleBannerTone.deal,
          );
          _recordEvent(
            actor: currentPlayer!,
            category: ChronicleCategory.rent,
            title: 'Юридический щит: рента 0 млн (${owner?.name ?? ""})',
            details:
                'Использована защита от оплаты аренды за «${tile.shortName}».',
            balanceAfter: currentPlayer!.cash,
            tileIndex: tile.index,
          );
          _finishPostLandingPhase();
        } else {
          final rent = calculateRent(tile.index);
          final reason = describeRentCalculation(tile.index);
          final owner = playerById(prop.ownerId);
          final afterCash = actor.cash - rent;
          if (rent >= 300) {
            _emitCameraFocus(
              tileIndex: tile.index,
              reason: 'high_rent',
            );
          }
          _recordEvent(
            actor: actor,
            category: ChronicleCategory.rent,
            title: 'Рента за «${tile.shortName}» → ${owner?.name ?? ""}',
            details:
                'Остановка на чужом объекте (владелец: ${owner?.name ?? ""}). $reason',
            amountBadge: '-$rent млн → ${owner?.name ?? ""}',
            isPositiveAmount: false,
            balanceAfter: afterCash,
            tileIndex: tile.index,
          );
          _applyCharge(
            actor,
            rent,
            creditorId: prop.ownerId,
            rentTileIndex: tile.index,
          );
        }
    }
  }

  EventCard _drawCard(List<EventCard> deck, List<EventCard> source) {
    if (deck.isEmpty) {
      deck
        ..addAll(source)
        ..shuffle(_random);
    }
    return deck.removeAt(0);
  }

  Future<void> resolveActiveEventCard() async {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'resolve_card'),
      );
      return;
    }
    final card = _activeEventCard;
    final actor = currentPlayer;
    if (card == null || actor == null || _phase != TurnPhase.showingEventCard) {
      return;
    }
    final gen = _sessionGeneration;
    _activeEventCard = null;
    final deckLabel = deckTitleFor(card.deck);

    switch (card.effectType) {
      case EventEffectType.cashDelta:
        final afterCash = actor.cash + card.amount;
        _recordEvent(
          actor: actor,
          category: ChronicleCategory.card,
          title: '$deckLabel: «${card.title}»',
          details: card.description,
          amountBadge: card.amount >= 0
              ? '+${card.amount} млн'
              : '${card.amount} млн',
          isPositiveAmount: card.amount >= 0,
          balanceAfter: afterCash,
          tileIndex: actor.position,
        );
        if (card.amount >= 0) {
          _updatePlayer(actor.copyWith(cash: afterCash));
          _finishPostLandingPhase();
        } else {
          _applyCharge(actor, -card.amount, creditorId: null);
        }

      case EventEffectType.moveToTile:
        final dest = tiles[card.targetTile];
        _recordEvent(
          actor: actor,
          category: ChronicleCategory.card,
          title: '$deckLabel: «${card.title}»',
          details: '${card.description} (Маршрут к кл. «${dest.name}»).',
          balanceAfter: actor.cash,
          tileIndex: card.targetTile,
        );
        await _moveDirectlyToTile(
          card.targetTile,
          awardPassStart: card.passStartBonus,
          gen: gen,
        );

      case EventEffectType.moveRelative:
        final destIndex = (actor.position + card.amount + 40) % 40;
        final dest = tiles[destIndex];
        _recordEvent(
          actor: actor,
          category: ChronicleCategory.card,
          title: '$deckLabel: «${card.title}»',
          details: '${card.description} (Переход на «${dest.name}»).',
          balanceAfter: actor.cash,
          tileIndex: destIndex,
        );
        await _moveSteps(card.amount, gen);

      case EventEffectType.goToJail:
        _sendToJail(actor);
        _recordEvent(
          actor: currentPlayer!,
          category: ChronicleCategory.jail,
          title: '$deckLabel: «${card.title}»',
          details:
              '${card.description} Перемещение в Отдел полиции.',
          balanceAfter: currentPlayer!.cash,
          tileIndex: 10,
        );
        if (enableAnimations) {
          await Future<void>.delayed(const Duration(milliseconds: 650));
          if (!_isValidSession(gen)) return;
        }
        _finishPostLandingPhase();

      case EventEffectType.jailFreeCard:
        final updated =
            actor.copyWith(jailFreeCards: actor.jailFreeCards + 1);
        _updatePlayer(updated);
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.card,
          title: '$deckLabel: «${card.title}»',
          details:
              'Получена карта помощи юриста для бесплатного выхода из Отдела полиции (на руках: ${updated.jailFreeCards}).',
          balanceAfter: updated.cash,
          tileIndex: updated.position,
        );
        _finishPostLandingPhase();

      case EventEffectType.repairs:
        var houses = 0;
        var hotels = 0;
        for (final prop in _properties.values) {
          if (prop.ownerId == actor.id) {
            if (prop.level == 5) {
              hotels++;
            } else if (prop.level > 0) {
              houses += prop.level;
            }
          }
        }
        final cost = houses * card.amount + hotels * card.secondaryAmount;
        if (cost <= 0) {
          _recordEvent(
            actor: actor,
            category: ChronicleCategory.card,
            title: '$deckLabel: «${card.title}»',
            details:
                'У игрока пока нет открытых филиалов и бизнес-центров — расходы составили 0 млн.',
            amountBadge: '0 млн',
            isPositiveAmount: true,
            balanceAfter: actor.cash,
            tileIndex: actor.position,
          );
          _finishPostLandingPhase();
        } else {
          final afterCash = actor.cash - cost;
          _recordEvent(
            actor: actor,
            category: ChronicleCategory.card,
            title: '$deckLabel: «${card.title}»',
            details:
                'Расчёт обслуживания: филиалов $houses × ${card.amount} млн, бизнес-центров $hotels × ${card.secondaryAmount} млн = $cost млн.',
            amountBadge: '-$cost млн',
            isPositiveAmount: false,
            balanceAfter: afterCash,
            tileIndex: actor.position,
          );
          _applyCharge(actor, cost, creditorId: null);
        }

      case EventEffectType.collectFromEachPlayer:
        var collected = 0;
        var payersCount = 0;
        for (final other in _players) {
          if (other.id == actor.id || other.isBankrupt) continue;
          final payment = min(other.cash, card.amount);
          _updatePlayer(other.copyWith(cash: other.cash - payment));
          collected += payment;
          payersCount++;
        }
        final refreshed = currentPlayer!;
        final updated = refreshed.copyWith(cash: refreshed.cash + collected);
        _updatePlayer(updated);
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.card,
          title: '$deckLabel: «${card.title}»',
          details:
              '${card.description} Получено от соперников ($payersCount чел.): +$collected млн.',
          amountBadge: '+$collected млн',
          isPositiveAmount: true,
          balanceAfter: updated.cash,
          tileIndex: updated.position,
        );
        _finishPostLandingPhase();
    }
  }

  bool buyCurrentProperty() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'buy'));
      return true;
    }
    final actor = currentPlayer;
    if (actor == null || _phase != TurnPhase.awaitingBuyDecision) return false;
    final tile = tiles[actor.position];
    final state = propertyStateOf(tile.index);
    if (!tile.isPurchasable || state.ownerId != null || actor.cash < tile.price) {
      return false;
    }

    final updatedActor = actor.copyWith(cash: actor.cash - tile.price);
    _updatePlayer(updatedActor);
    _properties[tile.index] = state.copyWith(ownerId: actor.id);

    final typeInfo = tile.group != null
        ? 'Квартал «${tile.group!.title}».'
        : (tile.type == TileType.transport
            ? 'Транспортный узел города.'
            : 'Инфраструктурная сеть.');
    final completedMonopoly =
        tile.group != null && ownsFullDistrict(actor.id, tile.group!);
    final currentRent = calculateRent(tile.index);

    if (completedMonopoly) {
      _emitBanner(
        tag: 'МОНОПОЛИЯ!',
        title: 'Собран квартал «${tile.group!.title}»',
        subtitle: '${updatedActor.name}: базовая аренда ×2 и открыты филиалы!',
        tone: ConsoleBannerTone.monopoly,
      );
    }

    _recordEvent(
      actor: updatedActor,
      category: ChronicleCategory.purchase,
      title: 'Покупка: «${tile.name}»',
      details: completedMonopoly
          ? '$typeInfo Собран весь квартал! Базовая аренда удвоена ($currentRent млн), открыто строительство филиалов.'
          : '$typeInfo Актив оформлен в собственность (текущая аренда: $currentRent млн).',
      amountBadge: '-${tile.price} млн',
      isPositiveAmount: false,
      balanceAfter: updatedActor.cash,
      tileIndex: tile.index,
    );
    _finishPostLandingPhase();
    return true;
  }

  /// Declines direct purchase at face value and immediately opens a live
  /// auction among all solvent players (classic & Nintendo Switch Monopoly rule).
  void skipBuyingProperty() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'skip_buy'));
      return;
    }
    final actor = currentPlayer;
    if (actor == null || _phase != TurnPhase.awaitingBuyDecision) return;
    final tile = tiles[actor.position];
    final state = propertyStateOf(tile.index);
    if (!tile.isPurchasable || state.ownerId != null) {
      _finishPostLandingPhase();
      return;
    }

    _startPropertyAuction(tile, declinedBy: actor);
  }

  void _startPropertyAuction(BoardTile tile, {required Player declinedBy}) {
    final orderedParticipants = <String>[];
    final initialPassed = <String>{};

    for (var offset = 0; offset < _players.length; offset++) {
      final p = _players[(_currentPlayerIndex + offset) % _players.length];
      if (p.isBankrupt) continue;
      orderedParticipants.add(p.id);
      if (p.cash < 10) {
        initialPassed.add(p.id);
      }
    }

    final activeBidders = orderedParticipants
        .where((id) => !initialPassed.contains(id))
        .toList();

    if (activeBidders.isEmpty) {
      _recordEvent(
        actor: declinedBy,
        category: ChronicleCategory.purchase,
        title: 'Торги не состоялись: «${tile.shortName}»',
        details:
            'Ни у одного участника нет минимум 10 млн для участия в аукционе. Объект остаётся свободным.',
        balanceAfter: declinedBy.cash,
        tileIndex: tile.index,
      );
      _finishPostLandingPhase();
      return;
    }

    _auctionState = AuctionState(
      tileIndex: tile.index,
      participantIds: orderedParticipants,
      passedIds: initialPassed,
      currentBidderId: activeBidders.first,
      currentBid: 0,
      highestBidderId: null,
    );
    _phase = TurnPhase.auction;

    _emitBanner(
      tag: 'АУКЦИОН!',
      title: 'Торги за «${tile.shortName}»',
      subtitle: 'Госцена ${tile.price} млн • Ставки от 10 млн',
      tone: ConsoleBannerTone.auction,
    );

    _recordEvent(
      actor: declinedBy,
      category: ChronicleCategory.purchase,
      title: 'Аукцион: «${tile.name}» выставлен на торги',
      details:
          '${declinedBy.name} отказался покупать за ${tile.price} млн. Начинаются открытые торги со стартовой ставки 10 млн.',
      balanceAfter: declinedBy.cash,
      tileIndex: tile.index,
    );

    _safeNotify();
    _scheduleBotAuctionStepIfNeeded();
  }

  bool placeAuctionBid({int increment = 10}) {
    final normalizedIncrement = max(10, increment);
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlAuctionTurn) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'auction_bid', amount: normalizedIncrement),
      );
      return true;
    }

    final auction = _auctionState;
    if (_phase != TurnPhase.auction || auction == null) return false;
    final bidder = playerById(auction.currentBidderId);
    if (bidder == null || bidder.isBankrupt) return false;

    final newBid = auction.currentBid <= 0
        ? normalizedIncrement
        : auction.currentBid + normalizedIncrement;
    if (newBid < auction.minimumNextBid || bidder.cash < newBid) {
      return false;
    }

    final nextMin = newBid + 10;
    final updatedPassed = Set<String>.of(auction.passedIds);
    for (final pid in auction.participantIds) {
      if (pid == bidder.id || updatedPassed.contains(pid)) continue;
      final other = playerById(pid);
      if (other == null || other.isBankrupt || other.cash < nextMin) {
        updatedPassed.add(pid);
      }
    }

    _auctionState = auction.copyWith(
      currentBid: newBid,
      highestBidderId: bidder.id,
      passedIds: updatedPassed,
    );

    _advanceOrConcludeAuction(afterActorId: bidder.id);
    return true;
  }

  bool passAuction() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlAuctionTurn) return false;
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'auction_pass'),
      );
      return true;
    }

    final auction = _auctionState;
    if (_phase != TurnPhase.auction || auction == null) return false;
    final passerId = auction.currentBidderId;

    final updatedPassed = Set<String>.of(auction.passedIds)..add(passerId);
    _auctionState = auction.copyWith(passedIds: updatedPassed);

    _advanceOrConcludeAuction(afterActorId: passerId);
    return true;
  }

  void _advanceOrConcludeAuction({required String afterActorId}) {
    final auction = _auctionState;
    if (auction == null) return;
    final tile = tiles[auction.tileIndex];

    final remaining = auction.participantIds
        .where((id) => !auction.passedIds.contains(id))
        .toList();

    if (auction.highestBidderId != null) {
      final challengers =
          remaining.where((id) => id != auction.highestBidderId).toList();
      if (challengers.isEmpty) {
        _concludeAuctionWinner(
          winnerId: auction.highestBidderId!,
          winningBid: auction.currentBid,
          tile: tile,
        );
        return;
      }
      final nextBidder = _pickNextClockwiseId(
        ordered: auction.participantIds,
        eligible: challengers.toSet(),
        afterId: afterActorId,
      );
      _auctionState = auction.copyWith(currentBidderId: nextBidder);
      _safeNotify();
      _scheduleBotAuctionStepIfNeeded();
      return;
    }

    // Nobody has placed a bid yet
    if (remaining.isEmpty) {
      _auctionState = null;
      _recordEvent(
        category: ChronicleCategory.purchase,
        title: 'Аукцион закрыт без ставок: «${tile.shortName}»',
        details: 'Все участники спасовали — объект остаётся свободным.',
        tileIndex: tile.index,
      );
      _finishPostLandingPhase();
      return;
    }

    final nextBidder = _pickNextClockwiseId(
      ordered: auction.participantIds,
      eligible: remaining.toSet(),
      afterId: afterActorId,
    );
    _auctionState = auction.copyWith(currentBidderId: nextBidder);
    _safeNotify();
    _scheduleBotAuctionStepIfNeeded();
  }

  String _pickNextClockwiseId({
    required List<String> ordered,
    required Set<String> eligible,
    required String afterId,
  }) {
    final startIdx = max(0, ordered.indexOf(afterId));
    for (var step = 1; step <= ordered.length; step++) {
      final candidate = ordered[(startIdx + step) % ordered.length];
      if (eligible.contains(candidate)) return candidate;
    }
    return eligible.first;
  }

  void _concludeAuctionWinner({
    required String winnerId,
    required int winningBid,
    required BoardTile tile,
  }) {
    _auctionState = null;
    final winner = playerById(winnerId);
    if (winner == null) {
      _finishPostLandingPhase();
      return;
    }

    final updatedWinner = winner.copyWith(cash: winner.cash - winningBid);
    _updatePlayer(updatedWinner);
    final prevState = propertyStateOf(tile.index);
    _properties[tile.index] = prevState.copyWith(ownerId: updatedWinner.id);

    final completedMonopoly =
        tile.group != null && ownsFullDistrict(updatedWinner.id, tile.group!);
    final currentRent = calculateRent(tile.index);
    _emitCameraFocus(
      tileIndex: tile.index,
      reason: 'auction_win',
    );

    if (completedMonopoly) {
      _emitBanner(
        tag: 'МОНОПОЛИЯ!',
        title: '${updatedWinner.name} собрал «${tile.group!.title}»!',
        subtitle: 'Победа на аукционе за $winningBid млн • Аренда ×2',
        tone: ConsoleBannerTone.monopoly,
      );
    } else {
      _emitBanner(
        tag: 'ПРОДАНО ЗА $winningBid млн!',
        title: '«${tile.shortName}» → ${updatedWinner.name}',
        subtitle: 'Выиграно на торгах (госцена ${tile.price} млн)',
        tone: ConsoleBannerTone.auction,
      );
    }

    _recordEvent(
      actor: updatedWinner,
      category: ChronicleCategory.purchase,
      title: 'Победа на аукционе: «${tile.name}» за $winningBid млн',
      details: completedMonopoly
          ? 'Лот выигран на торгах (госцена ${tile.price} млн). Собран весь квартал «${tile.group!.title}» — аренда удвоена ($currentRent млн)!'
          : 'Лот выигран на торгах за $winningBid млн (госцена ${tile.price} млн, текущая аренда: $currentRent млн).',
      amountBadge: '-$winningBid млн',
      isPositiveAmount: false,
      balanceAfter: updatedWinner.cash,
      tileIndex: tile.index,
    );

    _finishPostLandingPhase();
  }

  void _scheduleBotAuctionStepIfNeeded() {
    final auction = _auctionState;
    if (_phase != TurnPhase.auction || auction == null) return;
    final bidder = playerById(auction.currentBidderId);
    if (bidder == null || !bidder.isBot) return;

    final gen = _sessionGeneration;
    final expectedBidderId = bidder.id;
    final expectedBid = auction.currentBid;

    Future<void>(() async {
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 520));
      }
      if (!_isValidSession(gen) || _phase != TurnPhase.auction) return;
      final liveAuction = _auctionState;
      if (liveAuction == null ||
          liveAuction.currentBidderId != expectedBidderId ||
          liveAuction.currentBid != expectedBid) {
        return;
      }
      final bot = playerById(expectedBidderId);
      if (bot == null || !bot.isBot || bot.isBankrupt) return;

      final tile = tiles[liveAuction.tileIndex];
      final maxWilling = _computeBotMaxAuctionBid(bot, tile);
      final minNext = liveAuction.minimumNextBid;

      if (minNext <= maxWilling && bot.cash >= minNext) {
        final headroom = maxWilling - liveAuction.currentBid;
        final step = (headroom >= 90 &&
                bot.cash >= liveAuction.currentBid + 50 &&
                liveAuction.currentBid < tile.price ~/ 2)
            ? 50
            : 10;
        placeAuctionBid(increment: step);
      } else {
        passAuction();
      }
    });
  }

  int _computeBotMaxAuctionBid(Player bot, BoardTile tile) {
    var diffMultiplier = 1.0;
    var blockMultiplier = 1.22;
    var monoMultiplier = 1.45;
    switch (bot.difficulty) {
      case BotDifficulty.veryEasy:
        diffMultiplier = 0.72;
        blockMultiplier = 0.90;
        monoMultiplier = 1.15;
      case BotDifficulty.easy:
        diffMultiplier = 0.86;
        blockMultiplier = 1.05;
        monoMultiplier = 1.28;
      case BotDifficulty.normal:
        break;
      case BotDifficulty.hard:
        diffMultiplier = 1.12;
        blockMultiplier = 1.38;
        monoMultiplier = 1.62;
    }

    var valuation = (tile.price * 0.92 * diffMultiplier).round();

    if (tile.group != null) {
      final groupTiles = _tilesInGroup(tile.group!);
      final myCount = groupTiles
          .where((t) => propertyStateOf(t.index).ownerId == bot.id)
          .length;
      final completesMine = myCount == groupTiles.length - 1;
      final blocksOpponent = _players.any((other) {
        if (other.id == bot.id || other.isBankrupt) return false;
        final theirCount = groupTiles
            .where((t) => propertyStateOf(t.index).ownerId == other.id)
            .length;
        return theirCount == groupTiles.length - 1;
      });

      if (completesMine) {
        valuation = (tile.price * monoMultiplier).round();
      } else if (blocksOpponent) {
        valuation = (tile.price * blockMultiplier).round();
      } else if (myCount > 0) {
        valuation = (tile.price * 1.05 * diffMultiplier).round();
      }
    } else if (tile.type == TileType.transport) {
      final ownedTransports = tiles
          .where(
            (t) =>
                t.type == TileType.transport &&
                propertyStateOf(t.index).ownerId == bot.id,
          )
          .length;
      valuation =
          (tile.price * (0.85 + ownedTransports * 0.22) * diffMultiplier)
              .round();
    }

    final baseReserve = switch (bot.difficulty) {
      BotDifficulty.veryEasy => 150,
      BotDifficulty.easy => 100,
      BotDifficulty.normal => 75,
      BotDifficulty.hard => 40,
    };
    final safetyReserve = valuation > tile.price ? min(30, baseReserve) : baseReserve;
    final affordableCap = max(0, bot.cash - safetyReserve);
    return min(valuation, affordableCap);
  }

  // ---------------------------------------------------------------------------
  // Player-to-Player & AI Trading (Nintendo Switch style)
  // ---------------------------------------------------------------------------

  /// Returns properties owned by [playerId] that can currently be traded
  /// (official rule: no buildings may stand on any tile of that district).
  List<BoardTile> tradablePropertiesOf(String playerId) {
    return ownedPropertiesOf(playerId).where((tile) {
      if (tile.group == null) return true;
      return _tilesInGroup(tile.group!)
          .every((t) => propertyStateOf(t.index).level == 0);
    }).toList(growable: false);
  }

  bool isTradeOfferValid(TradeOffer offer) {
    if (offer.proposerId == offer.recipientId) return false;
    if (!offer.hasAnyAssetsOrCash || offer.isPureCashOnly) return false;

    final proposer = playerById(offer.proposerId);
    final recipient = playerById(offer.recipientId);
    if (proposer == null ||
        recipient == null ||
        proposer.isBankrupt ||
        recipient.isBankrupt) {
      return false;
    }

    if (offer.offeredCash < 0 || offer.offeredCash > proposer.cash) {
      return false;
    }
    if (offer.requestedCash < 0 || offer.requestedCash > recipient.cash) {
      return false;
    }
    if (offer.offeredJailCards < 0 ||
        offer.offeredJailCards > proposer.jailFreeCards) {
      return false;
    }
    if (offer.requestedJailCards < 0 ||
        offer.requestedJailCards > recipient.jailFreeCards) {
      return false;
    }

    final proposerTradable =
        tradablePropertiesOf(proposer.id).map((t) => t.index).toSet();
    final recipientTradable =
        tradablePropertiesOf(recipient.id).map((t) => t.index).toSet();

    if (!offer.offeredTileIndices.every(proposerTradable.contains)) {
      return false;
    }
    if (!offer.requestedTileIndices.every(recipientTradable.contains)) {
      return false;
    }
    return true;
  }

  bool proposeTrade(TradeOffer offer) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canInitiateTrade) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'propose_trade', payload: offer.toJson()),
      );
      return true;
    }

    if (_phase != TurnPhase.waitingForRoll &&
        _phase != TurnPhase.readyToEndTurn) {
      return false;
    }
    if (!isTradeOfferValid(offer)) return false;

    final recipient = playerById(offer.recipientId)!;
    _phaseBeforeTrade = _phase;
    _activeTradeOffer = offer;
    _phase = TurnPhase.awaitingTradeResponse;
    _safeNotify();

    if (recipient.isBot) {
      _scheduleBotTradeResponse(recipient, offer);
    }
    return true;
  }

  bool acceptActiveTrade() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canRespondToActiveTrade) return false;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'accept_trade'));
      return true;
    }

    final offer = _activeTradeOffer;
    if (_phase != TurnPhase.awaitingTradeResponse || offer == null) {
      return false;
    }
    if (!isTradeOfferValid(offer)) {
      _activeTradeOffer = null;
      _phase = _phaseBeforeTrade;
      _safeNotify();
      return false;
    }

    _executeAcceptedTrade(offer);
    return true;
  }

  bool declineActiveTrade({String? customReason}) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canRespondToActiveTrade) return false;
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'decline_trade'),
      );
      return true;
    }

    final offer = _activeTradeOffer;
    if (_phase != TurnPhase.awaitingTradeResponse || offer == null) {
      return false;
    }

    final proposer = playerById(offer.proposerId);
    final recipient = playerById(offer.recipientId);
    _activeTradeOffer = null;
    _phase = _phaseBeforeTrade;

    _emitBanner(
      tag: 'СДЕЛКА ОТКЛОНЕНА',
      title: '${recipient?.name ?? "Игрок"} отклонил обмен',
      subtitle: customReason ?? 'Условия не устроили вторую сторону',
      tone: ConsoleBannerTone.alert,
    );

    _recordEvent(
      actor: recipient,
      category: ChronicleCategory.purchase,
      title: 'Отказ от сделки с ${proposer?.name ?? ""}',
      details: customReason ??
          '${recipient?.name ?? "Участник"} отклонил предложенные условия обмена.',
      balanceAfter: recipient?.cash,
    );

    _persistState();
    _safeNotify();
    _resumeBotAfterTradeIfNeeded();
    return true;
  }

  void cancelActiveTrade() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canCancelActiveTrade) return;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'cancel_trade'));
      return;
    }
    if (_phase != TurnPhase.awaitingTradeResponse) return;
    _activeTradeOffer = null;
    _phase = _phaseBeforeTrade;
    _safeNotify();
    _resumeBotAfterTradeIfNeeded();
  }

  /// Sends a modified counter-offer back to the previous proposer, flipping
  /// `proposerId` and `recipientId` while staying in `awaitingTradeResponse`.
  bool counterActiveTrade(TradeOffer counterOffer) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canRespondToActiveTrade) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(
          type: 'counter_trade',
          payload: counterOffer.toJson(),
        ),
      );
      return true;
    }

    final currentOffer = _activeTradeOffer;
    if (_phase != TurnPhase.awaitingTradeResponse || currentOffer == null) {
      return false;
    }
    if (counterOffer.proposerId != currentOffer.recipientId ||
        counterOffer.recipientId != currentOffer.proposerId) {
      return false;
    }

    final normalized = TradeOffer(
      proposerId: counterOffer.proposerId,
      recipientId: counterOffer.recipientId,
      offeredTileIndices: List<int>.of(counterOffer.offeredTileIndices),
      requestedTileIndices: List<int>.of(counterOffer.requestedTileIndices),
      offeredCash: counterOffer.offeredCash,
      requestedCash: counterOffer.requestedCash,
      offeredJailCards: counterOffer.offeredJailCards,
      requestedJailCards: counterOffer.requestedJailCards,
      counterRound: currentOffer.counterRound + 1,
    );
    if (!isTradeOfferValid(normalized)) return false;

    final proposer = playerById(normalized.proposerId)!;
    final recipient = playerById(normalized.recipientId)!;
    _activeTradeOffer = normalized;

    _emitBanner(
      tag: 'ВСТРЕЧНОЕ ПРЕДЛОЖЕНИЕ',
      title: '${proposer.name} изменил условия!',
      subtitle:
          'Раунд переговоров #${normalized.counterRound} • Ждём ответа от ${recipient.name}',
      tone: ConsoleBannerTone.deal,
    );

    final summary = _describeTradeSummary(
      proposerName: proposer.name,
      recipientName: recipient.name,
      offer: normalized,
    );
    _recordEvent(
      actor: proposer,
      category: ChronicleCategory.purchase,
      title: 'Встречное предложение от ${proposer.name}',
      details:
          'Контр-оффер (раунд #${normalized.counterRound}) для ${recipient.name}: $summary',
      balanceAfter: proposer.cash,
    );

    _safeNotify();
    if (recipient.isBot) {
      _scheduleBotTradeResponse(recipient, normalized);
    }
    return true;
  }

  void _executeAcceptedTrade(TradeOffer offer) {
    final proposer = playerById(offer.proposerId)!;
    final recipient = playerById(offer.recipientId)!;

    final monopoliesBeforeProposer = DistrictGroup.values
        .where((g) => ownsFullDistrict(proposer.id, g))
        .toSet();
    final monopoliesBeforeRecipient = DistrictGroup.values
        .where((g) => ownsFullDistrict(recipient.id, g))
        .toSet();

    final updatedProposer = proposer.copyWith(
      cash: proposer.cash - offer.offeredCash + offer.requestedCash,
      jailFreeCards: proposer.jailFreeCards -
          offer.offeredJailCards +
          offer.requestedJailCards,
    );
    final updatedRecipient = recipient.copyWith(
      cash: recipient.cash + offer.offeredCash - offer.requestedCash,
      jailFreeCards: recipient.jailFreeCards +
          offer.offeredJailCards -
          offer.requestedJailCards,
    );

    _updatePlayer(updatedProposer);
    _updatePlayer(updatedRecipient);

    final pendingMortgages = <PendingMortgageTransfer>[];
    for (final idx in offer.offeredTileIndices) {
      final prevState = propertyStateOf(idx);
      _properties[idx] = prevState.copyWith(ownerId: updatedRecipient.id);
      if (prevState.isMortgaged) {
        pendingMortgages.add(
          PendingMortgageTransfer(
            ownerId: updatedRecipient.id,
            tileIndex: idx,
            source: MortgageTransferSource.trade,
          ),
        );
      }
    }
    for (final idx in offer.requestedTileIndices) {
      final prevState = propertyStateOf(idx);
      _properties[idx] = prevState.copyWith(ownerId: updatedProposer.id);
      if (prevState.isMortgaged) {
        pendingMortgages.add(
          PendingMortgageTransfer(
            ownerId: updatedProposer.id,
            tileIndex: idx,
            source: MortgageTransferSource.trade,
          ),
        );
      }
    }

    _activeTradeOffer = null;

    final newMonoProposer = DistrictGroup.values
        .where(
          (g) =>
              !monopoliesBeforeProposer.contains(g) &&
              ownsFullDistrict(updatedProposer.id, g),
        )
        .toList();
    final newMonoRecipient = DistrictGroup.values
        .where(
          (g) =>
              !monopoliesBeforeRecipient.contains(g) &&
              ownsFullDistrict(updatedRecipient.id, g),
        )
        .toList();

    if (newMonoProposer.isNotEmpty || newMonoRecipient.isNotEmpty) {
      final monoGroup = newMonoProposer.isNotEmpty
          ? newMonoProposer.first
          : newMonoRecipient.first;
      final monoOwner =
          newMonoProposer.isNotEmpty ? updatedProposer : updatedRecipient;
      _emitBanner(
        tag: 'МОНОПОЛИЯ ПО СДЕЛКЕ!',
        title: '${monoOwner.name} собрал «${monoGroup.title}»',
        subtitle:
            'Сделка между ${updatedProposer.name} и ${updatedRecipient.name}',
        tone: ConsoleBannerTone.monopoly,
      );
    } else {
      _emitBanner(
        tag: 'СДЕЛКА ЗАКЛЮЧЕНА!',
        title: '${updatedProposer.name} ⇄ ${updatedRecipient.name}',
        subtitle: 'Обмен активами успешно подписан',
        tone: ConsoleBannerTone.deal,
      );
    }

    final summary = _describeTradeSummary(
      proposerName: updatedProposer.name,
      recipientName: updatedRecipient.name,
      offer: offer,
    );

    _recordEvent(
      actor: updatedProposer,
      category: ChronicleCategory.purchase,
      title: 'Сделка: ${updatedProposer.name} ⇄ ${updatedRecipient.name}',
      details: summary,
      balanceAfter: updatedProposer.cash,
    );

    if (_checkSpecialGoalVictory()) {
      return;
    }

    if (pendingMortgages.isNotEmpty) {
      _startPendingMortgageTransfers(
        pendingMortgages,
        phaseAfter: _phaseBeforeTrade,
        advanceTurnAfter: false,
      );
      return;
    }

    _phase = _phaseBeforeTrade;
    _persistState();
    _safeNotify();
    _resumeBotAfterTradeIfNeeded();
  }

  String _describeTradeSummary({
    required String proposerName,
    required String recipientName,
    required TradeOffer offer,
  }) {
    String sideText(List<int> tileIdxs, int cash, int cards) {
      final parts = <String>[];
      if (tileIdxs.isNotEmpty) {
        parts.add(tileIdxs.map((i) => '«${tiles[i].shortName}»').join(', '));
      }
      if (cash > 0) parts.add('$cash млн');
      if (cards > 0) parts.add('карт юриста: $cards');
      return parts.isEmpty ? 'ничего' : parts.join(' + ');
    }

    final gave = sideText(
      offer.offeredTileIndices,
      offer.offeredCash,
      offer.offeredJailCards,
    );
    final got = sideText(
      offer.requestedTileIndices,
      offer.requestedCash,
      offer.requestedJailCards,
    );
    return '$proposerName передал [$gave] и получил от $recipientName [$got].';
  }

  void _scheduleBotTradeResponse(Player bot, TradeOffer offer) {
    final gen = _sessionGeneration;
    Future<void>(() async {
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
      }
      if (!_isValidSession(gen) ||
          _phase != TurnPhase.awaitingTradeResponse ||
          _activeTradeOffer != offer) {
        return;
      }

      final evaluation = evaluateTradeForBot(bot.id, offer);
      if (evaluation.accepted) {
        acceptActiveTrade();
        return;
      }

      final smartCounter = _tryBuildBotCounterOffer(bot, offer);
      if (smartCounter != null && counterActiveTrade(smartCounter)) {
        return;
      }
      declineActiveTrade(customReason: evaluation.reason);
    });
  }

  /// If [offer] is fairly close to AI's threshold (shortfall <= 80 млн) on the
  /// initial round, builds a reasonable cash-adjusted counter-offer from [bot].
  TradeOffer? _tryBuildBotCounterOffer(Player bot, TradeOffer offer) {
    if (offer.counterRound >= 1) return null;
    final proposer = playerById(offer.proposerId);
    if (proposer == null || proposer.isBankrupt) return null;

    for (var delta = 10; delta <= 80; delta += 10) {
      final reduceBotCash = min(offer.requestedCash, delta);
      final newRequestedFromBot = offer.requestedCash - reduceBotCash;
      final extraFromProposer = delta - reduceBotCash;
      final newOfferedByProposer = offer.offeredCash + extraFromProposer;

      if (proposer.cash - newOfferedByProposer < 50) {
        break;
      }

      final hypotheticalFromProposer = TradeOffer(
        proposerId: proposer.id,
        recipientId: bot.id,
        offeredTileIndices: offer.offeredTileIndices,
        requestedTileIndices: offer.requestedTileIndices,
        offeredCash: newOfferedByProposer,
        requestedCash: newRequestedFromBot,
        offeredJailCards: offer.offeredJailCards,
        requestedJailCards: offer.requestedJailCards,
      );

      if (evaluateTradeForBot(bot.id, hypotheticalFromProposer).accepted) {
        final counterFromBot = TradeOffer(
          proposerId: bot.id,
          recipientId: proposer.id,
          offeredTileIndices: List<int>.of(offer.requestedTileIndices),
          requestedTileIndices: List<int>.of(offer.offeredTileIndices),
          offeredCash: newRequestedFromBot,
          requestedCash: newOfferedByProposer,
          offeredJailCards: offer.requestedJailCards,
          requestedJailCards: offer.offeredJailCards,
          counterRound: offer.counterRound + 1,
        );
        if (isTradeOfferValid(counterFromBot)) {
          return counterFromBot;
        }
      }
    }
    return null;
  }

  /// Strategic trade evaluator for AI opponents.
  ({bool accepted, String reason}) evaluateTradeForBot(
    String botId,
    TradeOffer offer,
  ) {
    final bot = playerById(botId);
    final proposer = playerById(offer.proposerId);
    if (bot == null || proposer == null) {
      return (accepted: false, reason: 'Участник недоступен.');
    }

    // Never leave AI dangerously illiquid after paying cash
    if (offer.requestedCash > 0 && bot.cash - offer.requestedCash < 60) {
      return (
        accepted: false,
        reason: '${bot.name} не готов отдавать последние оборотные средства.',
      );
    }

    var valueReceived = offer.offeredCash + offer.offeredJailCards * 45;
    var valueGiven = offer.requestedCash + offer.requestedJailCards * 45;

    var completesBotMonopoly = false;
    var handsProposerMonopoly = false;

    for (final idx in offer.offeredTileIndices) {
      final tile = tiles[idx];
      final st = propertyStateOf(idx);
      final baseVal = st.isMortgaged
          ? (tile.mortgageValue - tile.mortgageTransferFee)
          : tile.price;
      valueReceived += baseVal;

      if (tile.group != null) {
        final groupTiles = _tilesInGroup(tile.group!);
        final botWillOwnAll = groupTiles.every(
          (t) =>
              propertyStateOf(t.index).ownerId == bot.id ||
              offer.offeredTileIndices.contains(t.index),
        );
        if (botWillOwnAll) {
          completesBotMonopoly = true;
          valueReceived += (tile.price * 0.95).round();
        }
      } else if (tile.type == TileType.transport) {
        final botTransports = tiles
            .where(
              (t) =>
                  t.type == TileType.transport &&
                  propertyStateOf(t.index).ownerId == bot.id,
            )
            .length;
        if (botTransports > 0) {
          valueReceived += 35 * botTransports;
        }
      }
    }

    for (final idx in offer.requestedTileIndices) {
      final tile = tiles[idx];
      final st = propertyStateOf(idx);
      final baseVal = st.isMortgaged ? tile.mortgageValue : tile.price;
      valueGiven += baseVal;

      if (tile.group != null) {
        // Breaking AI's existing full monopoly is heavily penalized
        if (ownsFullDistrict(bot.id, tile.group!)) {
          return (
            accepted: false,
            reason:
                '${bot.name} не намерен разрушать свой собранный квартал «${tile.group!.title}».',
          );
        }

        final groupTiles = _tilesInGroup(tile.group!);
        final proposerWillOwnAll = groupTiles.every(
          (t) =>
              propertyStateOf(t.index).ownerId == proposer.id ||
              offer.requestedTileIndices.contains(t.index),
        );
        if (proposerWillOwnAll) {
          handsProposerMonopoly = true;
          // Demand substantial strategic premium unless AI also completes a monopoly
          valueGiven += completesBotMonopoly
              ? (tile.price * 0.45).round()
              : (tile.price * 1.15).round();
        } else {
          final botOwnedInGroup = groupTiles
              .where((t) => propertyStateOf(t.index).ownerId == bot.id)
              .length;
          if (botOwnedInGroup >= 2) {
            valueGiven += (tile.price * 0.40).round();
          }
        }
      }
    }

    final netScore = valueReceived - valueGiven;
    final minAcceptedScore = switch (bot.difficulty) {
      BotDifficulty.veryEasy => -95,
      BotDifficulty.easy => -40,
      BotDifficulty.normal => -5,
      BotDifficulty.hard => 25,
    };
    if (netScore >= minAcceptedScore) {
      return (accepted: true, reason: 'Выгодное сотрудничество!');
    }

    if (handsProposerMonopoly && !completesBotMonopoly) {
      return (
        accepted: false,
        reason:
            'Этот объект даёт вам полную монополию квартала — ${bot.name} ждёт более щедрой доплаты или встречного участка.',
      );
    }

    return (
      accepted: false,
      reason:
          '${bot.name} считает предложение неравноценным (не хватает около ${-netScore} млн выгоды).',
    );
  }

  void _resumeBotAfterTradeIfNeeded() {
    final actor = currentPlayer;
    if (actor == null || !actor.isBot) return;
    if (_phase == TurnPhase.waitingForRoll) {
      _scheduleBotIfNeeded();
    } else if (_phase == TurnPhase.readyToEndTurn) {
      _scheduleBotEndTurn();
    }
  }

  void _emitBanner({
    required String tag,
    required String title,
    required String subtitle,
    required ConsoleBannerTone tone,
  }) {
    _bannerSeq++;
    _latestBanner = ConsoleBannerEvent(
      seq: _bannerSeq,
      tag: tag,
      title: title,
      subtitle: subtitle,
      tone: tone,
    );
  }

  void _emitCameraFocus({
    required int tileIndex,
    required String reason,
    double zoom = 1.85,
    double holdSeconds = 1.0,
  }) {
    _cameraFocusSeq++;
    _latestCameraFocus = CameraFocusEvent(
      seq: _cameraFocusSeq,
      tileIndex: tileIndex,
      reason: reason,
      zoom: zoom,
      holdSeconds: holdSeconds,
    );
  }

  void _applyCharge(
    Player debtor,
    int amount, {
    required String? creditorId,
    int? rentTileIndex,
  }) {
    final updatedCash = debtor.cash - amount;
    _updatePlayer(debtor.copyWith(cash: updatedCash));

    if (creditorId != null) {
      final creditor = playerById(creditorId);
      if (creditor != null && !creditor.isBankrupt) {
        final actualImmediate = amount + min<int>(0, updatedCash);
        if (actualImmediate > 0) {
          _updatePlayer(
            creditor.copyWith(
              cash: creditor.cash + actualImmediate,
              totalRentCollected:
                  creditor.totalRentCollected + (rentTileIndex != null ? actualImmediate : 0),
            ),
          );
          if (rentTileIndex != null) {
            _rentEarnedByTile[rentTileIndex] =
                (_rentEarnedByTile[rentTileIndex] ?? 0) + actualImmediate;
          }
        }
      }
    }

    if (updatedCash < 0) {
      _pendingCreditorId = creditorId;
      _pendingRentTileIndex = rentTileIndex;
      _enterDebtOrBankruptcy();
      return;
    }

    _finishPostLandingPhase();
  }

  void _enterDebtOrBankruptcy() {
    final actor = currentPlayer!;
    if (actor.isBot) {
      autoLiquidateToCoverDebt();
      if (currentPlayer!.cash < 0) {
        declareBankruptcy();
      } else {
        _finishPostLandingPhase();
      }
      return;
    }
    _recordEvent(
      actor: actor,
      category: ChronicleCategory.tax,
      title: 'Нехватка наличных: долг ${-actor.cash} млн',
      details:
          'Чтобы продолжить партию, продайте филиалы или заложите активы на сумму не менее ${-actor.cash} млн.',
      amountBadge: 'Долг ${-actor.cash} млн',
      isPositiveAmount: false,
      balanceAfter: actor.cash,
      tileIndex: actor.position,
    );
    _phase = TurnPhase.resolvingDebt;
    _persistState();
    _safeNotify();
  }

  void autoLiquidateToCoverDebt() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(
        const RemotePlayerAction(type: 'auto_liquidate'),
      );
      return;
    }
    var actor = currentPlayer;
    if (actor == null) return;
    final shortfallBefore = -actor.cash;
    if (shortfallBefore <= 0) return;

    var soldHouses = 0;
    var mortgagedProps = 0;

    // 1. Sell buildings starting from highest levels
    var soldSomething = true;
    while (actor!.cash < 0 && soldSomething) {
      soldSomething = false;
      for (final tile in tiles.reversed) {
        if (canSellBuildingOn(tile.index, actor!.id)) {
          final st = propertyStateOf(tile.index);
          final refund = tile.houseCost ~/ 2;
          _properties[tile.index] = st.copyWith(level: st.level - 1);
          actor = actor.copyWith(cash: actor.cash + refund);
          _updatePlayer(actor);
          _transferRecoveredDebtToCreditor(refund, actor.cash);
          soldHouses++;
          soldSomething = true;
          if (actor.cash >= 0) break;
        }
      }
    }

    // 2. Mortgage unimproved properties (non-monopolies first)
    final owned = ownedPropertiesOf(actor.id)
      ..sort((a, b) {
        final aMono = a.group != null && ownsFullDistrict(actor!.id, a.group!);
        final bMono = b.group != null && ownsFullDistrict(actor!.id, b.group!);
        if (aMono != bMono) return aMono ? 1 : -1;
        return a.price.compareTo(b.price);
      });

    for (final tile in owned) {
      if (actor!.cash >= 0) break;
      if (canMortgage(tile.index, actor.id)) {
        final st = propertyStateOf(tile.index);
        _properties[tile.index] = st.copyWith(isMortgaged: true);
        actor = actor.copyWith(cash: actor.cash + tile.mortgageValue);
        _updatePlayer(actor);
        _transferRecoveredDebtToCreditor(tile.mortgageValue, actor.cash);
        mortgagedProps++;
      }
    }

    if (soldHouses > 0 || mortgagedProps > 0) {
      _recordEvent(
        actor: actor,
        category: ChronicleCategory.purchase,
        title: 'Антикризисная распродажа активов',
        details:
            'Для покрытия долга продано построек: $soldHouses, заложено объектов: $mortgagedProps.',
        balanceAfter: actor!.cash,
      );
    }

    _checkDebtClearedIfResolving();
    _safeNotify();
  }

  void _transferRecoveredDebtToCreditor(int raisedAmount, int newActorCash) {
    final creditor = playerById(_pendingCreditorId);
    if (creditor == null || creditor.isBankrupt) return;
    final neededPart =
        newActorCash >= 0 ? raisedAmount - newActorCash : raisedAmount;
    if (neededPart > 0) {
      _updatePlayer(creditor.copyWith(cash: creditor.cash + neededPart));
      final rentIdx = _pendingRentTileIndex;
      if (rentIdx != null) {
        _rentEarnedByTile[rentIdx] =
            (_rentEarnedByTile[rentIdx] ?? 0) + neededPart;
      }
    }
  }

  void _checkDebtClearedIfResolving() {
    final actor = currentPlayer;
    if (actor == null || _phase != TurnPhase.resolvingDebt) return;
    if (actor.cash >= 0) {
      _pendingCreditorId = null;
      _pendingRentTileIndex = null;
      _recordEvent(
        actor: actor,
        category: ChronicleCategory.system,
        title: 'Задолженность полностью погашена',
        details: 'Игрок восстановил платёжеспособность и продолжает партию.',
        balanceAfter: actor.cash,
      );
      _finishPostLandingPhase();
    }
  }

  void _startPendingMortgageTransfers(
    List<PendingMortgageTransfer> transfers, {
    required TurnPhase phaseAfter,
    required bool advanceTurnAfter,
  }) {
    if (transfers.isEmpty) return;
    _pendingMortgageTransfers = List<PendingMortgageTransfer>.of(transfers);
    _mortgageTransferBatchTotal = transfers.length;
    _phaseAfterMortgageTransfers = phaseAfter;
    _advanceTurnAfterMortgageTransfers = advanceTurnAfter;
    _phase = TurnPhase.resolvingMortgageTransfer;
    _selectedTileIndex = transfers.first.tileIndex;

    final firstOwner = playerById(transfers.first.ownerId);
    final firstTile = tiles[transfers.first.tileIndex];
    _emitBanner(
      tag: 'ПЕРЕДАЧА ЗАЛОГА (10%)',
      title: '«${firstTile.shortName}» → ${firstOwner?.name ?? "Игрок"}',
      subtitle:
          'Выкупить сразу (${firstTile.unmortgageCost} млн) или комиссия 10% (${firstTile.mortgageTransferFee} млн)',
      tone: ConsoleBannerTone.info,
    );

    _safeNotify();
    _scheduleBotMortgageTransferIfNeeded();
  }

  /// Resolves the active [PendingMortgageTransfer] according to the classic
  /// Monopoly 10% mortgaged-property transfer rule:
  /// - [unmortgageNow] == `true`: pay principal + 10% (`tile.unmortgageCost`)
  ///   immediately and clear the mortgage without paying 10% twice.
  /// - [unmortgageNow] == `false`: pay only the 10% bank transfer commission
  ///   (`tile.mortgageTransferFee`) now and keep the property mortgaged.
  bool resolvePendingMortgageTransfer({required bool unmortgageNow}) {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlMortgageTransfer) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(
          type: 'resolve_mortgage_transfer',
          amount: unmortgageNow ? 1 : 0,
        ),
      );
      return true;
    }

    if (_phase != TurnPhase.resolvingMortgageTransfer ||
        _pendingMortgageTransfers.isEmpty) {
      return false;
    }

    final item = _pendingMortgageTransfers.first;
    var owner = playerById(item.ownerId);
    final tile = tiles[item.tileIndex];
    final propState = propertyStateOf(item.tileIndex);

    if (owner == null || owner.isBankrupt || !propState.isMortgaged) {
      _pendingMortgageTransfers.removeAt(0);
      _advanceOrFinishMortgageTransfers();
      return true;
    }

    if (unmortgageNow) {
      if (owner.cash < tile.unmortgageCost) {
        return false;
      }
      owner = owner.copyWith(cash: owner.cash - tile.unmortgageCost);
      _updatePlayer(owner);
      _properties[tile.index] = propState.copyWith(isMortgaged: false);

      final sourceText = item.source == MortgageTransferSource.trade
          ? 'полученный по сделке'
          : 'перешедший от банкрота';
      _recordEvent(
        actor: owner,
        category: ChronicleCategory.purchase,
        title: 'Сразу выкуплен залог: «${tile.name}»',
        details:
            '${owner.name} сразу погасил залог и 10% комиссии банка (${tile.unmortgageCost} млн) за объект, $sourceText. Рента снова активна!',
        amountBadge: '-${tile.unmortgageCost} млн',
        isPositiveAmount: false,
        balanceAfter: owner.cash,
        tileIndex: tile.index,
      );
    } else {
      final fee = tile.mortgageTransferFee;
      final updatedCash = owner.cash - fee;
      owner = owner.copyWith(cash: updatedCash);
      _updatePlayer(owner);

      if (updatedCash < 0 &&
          (owner.id != currentPlayer?.id ||
              _advanceTurnAfterMortgageTransfers)) {
        _autoRaiseCashForPlayer(owner.id);
        owner = playerById(owner.id)!;
        if (owner.cash < 0) {
          owner = owner.copyWith(cash: 0);
          _updatePlayer(owner);
        }
      }

      final sourceText = item.source == MortgageTransferSource.trade
          ? 'по сделке'
          : 'от обанкротившегося должника';
      _recordEvent(
        actor: owner,
        category: ChronicleCategory.tax,
        title: 'Комиссия 10% за залог: «${tile.name}»',
        details:
            '${owner.name} оставил объект ($sourceText) в залоге и уплатил банку 10% комиссии за переоформление ($fee млн). Позже выкуп составит ${tile.unmortgageCost} млн.',
        amountBadge: '-$fee млн',
        isPositiveAmount: false,
        balanceAfter: owner.cash,
        tileIndex: tile.index,
      );
    }

    _pendingMortgageTransfers.removeAt(0);
    _advanceOrFinishMortgageTransfers();
    return true;
  }

  void _advanceOrFinishMortgageTransfers() {
    if (_pendingMortgageTransfers.isNotEmpty) {
      final next = _pendingMortgageTransfers.first;
      _selectedTileIndex = next.tileIndex;
      _safeNotify();
      _scheduleBotMortgageTransferIfNeeded();
      return;
    }

    _mortgageTransferBatchTotal = 0;
    final shouldAdvance = _advanceTurnAfterMortgageTransfers;
    final nextPhase = _phaseAfterMortgageTransfers;
    _advanceTurnAfterMortgageTransfers = false;

    if (shouldAdvance) {
      _advanceToNextPlayer();
      return;
    }

    final active = currentPlayer;
    if (active != null && active.cash < 0) {
      _pendingCreditorId = null;
      _enterDebtOrBankruptcy();
      return;
    }

    _phase = nextPhase;
    _persistState();
    _safeNotify();
    _resumeBotAfterTradeIfNeeded();
  }

  void _autoRaiseCashForPlayer(String playerId) {
    var target = playerById(playerId);
    if (target == null || target.cash >= 0) return;

    var soldSomething = true;
    while (target!.cash < 0 && soldSomething) {
      soldSomething = false;
      for (final tile in tiles.reversed) {
        if (canSellBuildingOn(tile.index, target!.id)) {
          final st = propertyStateOf(tile.index);
          final refund = tile.houseCost ~/ 2;
          _properties[tile.index] = st.copyWith(level: st.level - 1);
          target = target.copyWith(cash: target.cash + refund);
          _updatePlayer(target);
          soldSomething = true;
          if (target.cash >= 0) break;
        }
      }
    }

    final owned = ownedPropertiesOf(target.id)
      ..sort((a, b) => a.price.compareTo(b.price));
    for (final tile in owned) {
      if (target!.cash >= 0) break;
      if (canMortgage(tile.index, target.id)) {
        final st = propertyStateOf(tile.index);
        _properties[tile.index] = st.copyWith(isMortgaged: true);
        target = target.copyWith(cash: target.cash + tile.mortgageValue);
        _updatePlayer(target);
      }
    }
  }

  void _scheduleBotMortgageTransferIfNeeded() {
    if (_phase != TurnPhase.resolvingMortgageTransfer ||
        _pendingMortgageTransfers.isEmpty) {
      return;
    }
    final activeItem = _pendingMortgageTransfers.first;
    final bot = playerById(activeItem.ownerId);
    if (bot == null || !bot.isBot || bot.isBankrupt) return;

    final gen = _sessionGeneration;
    final expectedOwnerId = activeItem.ownerId;
    final expectedTileIdx = activeItem.tileIndex;
    final expectedRemaining = _pendingMortgageTransfers.length;

    Future<void>(() async {
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 520));
      }
      if (!_isValidSession(gen) ||
          _phase != TurnPhase.resolvingMortgageTransfer ||
          _pendingMortgageTransfers.length != expectedRemaining) {
        return;
      }
      final currentItem = _pendingMortgageTransfers.first;
      if (currentItem.ownerId != expectedOwnerId ||
          currentItem.tileIndex != expectedTileIdx) {
        return;
      }
      final liveBot = playerById(expectedOwnerId);
      if (liveBot == null || !liveBot.isBot || liveBot.isBankrupt) return;

      final tile = tiles[expectedTileIdx];
      final ownsFull =
          tile.group != null && ownsFullDistrict(liveBot.id, tile.group!);
      final safetyReserve = ownsFull ? 90 : 180;
      final shouldUnmortgageNow =
          liveBot.cash >= tile.unmortgageCost + safetyReserve;
      resolvePendingMortgageTransfer(unmortgageNow: shouldUnmortgageNow);
    });
  }

  void declareBankruptcy() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'bankrupt'));
      return;
    }
    final actor = currentPlayer;
    if (actor == null) return;
    final creditor = playerById(_pendingCreditorId);
    var transferredCount = 0;
    final inheritedMortgaged = <PendingMortgageTransfer>[];

    for (final entry in _properties.entries.toList()) {
      final state = entry.value;
      if (state.ownerId != actor.id) continue;
      final tile = tiles[entry.key];
      transferredCount++;

      if (creditor != null && !creditor.isBankrupt) {
        if (state.level > 0) {
          final liquidateHouses = state.level * (tile.houseCost ~/ 2);
          final refreshedCreditor = playerById(creditor.id)!;
          _updatePlayer(
            refreshedCreditor.copyWith(
              cash: refreshedCreditor.cash + liquidateHouses,
            ),
          );
        }
        _properties[entry.key] = state.copyWith(
          ownerId: creditor.id,
          level: 0,
        );
        if (state.isMortgaged) {
          inheritedMortgaged.add(
            PendingMortgageTransfer(
              ownerId: creditor.id,
              tileIndex: entry.key,
              source: MortgageTransferSource.bankruptcy,
            ),
          );
        }
      } else {
        _properties[entry.key] = PropertyState(tileIndex: entry.key);
      }
    }

    final bankrupted = actor.copyWith(
      cash: 0,
      isBankrupt: true,
      inJail: false,
      jailTurns: 0,
    );
    _updatePlayer(bankrupted);
    _pendingCreditorId = null;
    _pendingRentTileIndex = null;
    _extraRollGranted = false;
    _consecutiveDoubles = 0;

    _recordEvent(
      actor: bankrupted,
      category: ChronicleCategory.system,
      title: 'Банкротство участника ${actor.name}',
      details: creditor != null
          ? 'Игрок не смог оплатить долг. Все владения ($transferredCount шт.) перешли кредитору ${creditor.name}.'
          : 'Игрок выбывает из партии. Все его активы ($transferredCount шт.) возвращены на городской рынок.',
      balanceAfter: 0,
    );

    final activePlayers = _players.where((p) => !p.isBankrupt).toList();
    if (_rulesConfig.quickMode == QuickGameMode.firstBankruptcy ||
        activePlayers.length <= 1) {
      if (_rulesConfig.quickMode == QuickGameMode.firstBankruptcy &&
          activePlayers.length > 1) {
        finishMatchByNetWorth();
        return;
      }
      _winner = activePlayers.isEmpty ? bankrupted : activePlayers.first;
      _finalizeMatchAnalyticsBeforeGameOver();
      _phase = TurnPhase.gameOver;
      _completedMatchStatsToken++;
      _recordEvent(
        actor: _winner,
        category: ChronicleCategory.system,
        title: 'Победа! Лидер бизнеса г. Белый — ${_winner!.name}',
        details:
            'Итоговый капитал победителя: ${calculateNetWorth(_winner!.id)} млн.',
        balanceAfter: _winner!.cash,
      );
      _storageService.clearSavedGame();
      _hasSavedSession = false;
      _safeNotify();
      return;
    }

    if (inheritedMortgaged.isNotEmpty) {
      _startPendingMortgageTransfers(
        inheritedMortgaged,
        phaseAfter: TurnPhase.waitingForRoll,
        advanceTurnAfter: true,
      );
      return;
    }

    _advanceToNextPlayer();
  }

  void _applyFastStartDistribution() {
    final pool = tiles.where((t) => t.isPurchasable).toList()..shuffle(_random);
    for (var i = 0; i < _players.length; i++) {
      var player = _players[i];
      var dealt = 0;
      for (final tile in pool) {
        if (dealt >= 2) break;
        final state = _properties[tile.index];
        if (state == null || state.ownerId != null) continue;
        if (player.cash - tile.price < 200) continue;
        player = player.copyWith(cash: player.cash - tile.price);
        _properties[tile.index] = state.copyWith(ownerId: player.id);
        dealt++;
      }
      _players[i] = player;
    }
  }

  void finishMatchByNetWorth() {
    final activePlayers = _players.where((p) => !p.isBankrupt).toList();
    if (activePlayers.isEmpty) return;
    activePlayers.sort(
      (a, b) => calculateNetWorth(b.id).compareTo(calculateNetWorth(a.id)),
    );
    _winner = activePlayers.first;
    _finalizeMatchAnalyticsBeforeGameOver();
    _phase = TurnPhase.gameOver;
    _completedMatchStatsToken++;
    _recordEvent(
      actor: _winner,
      category: ChronicleCategory.system,
      title: 'Итоги по капиталу: победил ${_winner!.name}!',
      details:
          'Совокупная стоимость наличных, недвижимости и филиалов победителя составила ${calculateNetWorth(_winner!.id)} млн.',
      balanceAfter: _winner!.cash,
    );
    _storageService.clearSavedGame();
    _hasSavedSession = false;
    _safeNotify();
  }

  void _sendToJail(Player actor) {
    _updatePlayer(
      actor.copyWith(
        position: 10,
        inJail: true,
        jailTurns: 0,
      ),
    );
    _selectedTileIndex = 10;
    _extraRollGranted = false;
    _consecutiveDoubles = 0;
  }

  void _finishPostLandingPhase() {
    final actor = currentPlayer;
    if (actor == null) return;

    if (_checkSpecialGoalVictory()) {
      return;
    }

    if (_pendingTycoonRush &&
        !actor.inJail &&
        !actor.isBankrupt &&
        _phase != TurnPhase.gameOver) {
      _pendingTycoonRush = false;
      final targetIdx = _findNextTycoonRushTarget(actor);
      if (targetIdx != null) {
        final targetTile = tiles[targetIdx];
        _emitBanner(
          tag: 'КУБИК МАГНАТА',
          title: '${actor.name} устремляется вперёд!',
          subtitle: 'Перелёт к объекту «${targetTile.shortName}»',
          tone: ConsoleBannerTone.info,
        );
        _recordEvent(
          actor: actor,
          category: ChronicleCategory.move,
          title: 'Скоростной кубик (Магнат) → «${targetTile.shortName}»',
          details:
              'Грань «Магнат» переносит игрока к следующему доступному или приносящему ренту участку.',
          tileIndex: targetIdx,
        );
        final gen = _sessionGeneration;
        Future<void>(() async {
          if (enableAnimations) {
            await Future<void>.delayed(const Duration(milliseconds: 350));
          }
          if (_isValidSession(gen)) {
            await _moveDirectlyToTile(
              targetIdx,
              awardPassStart: true,
              gen: gen,
            );
          }
        });
        return;
      }
    }

    if (_extraRollGranted && !actor.inJail && !actor.isBankrupt) {
      _extraRollGranted = false;
      _phase = TurnPhase.waitingForRoll;
      _persistState();
      _safeNotify();
      _scheduleBotIfNeeded();
      return;
    }

    _phase = TurnPhase.readyToEndTurn;
    _persistState();
    _safeNotify();
    if (actor.isBot) {
      _scheduleBotEndTurn();
    }
  }

  int? _findNextTycoonRushTarget(Player actor) {
    for (var offset = 1; offset < 40; offset++) {
      final idx = (actor.position + offset) % 40;
      final tile = tiles[idx];
      if (!tile.isPurchasable) continue;
      if (propertyStateOf(idx).ownerId == null) {
        return idx;
      }
    }
    for (var offset = 1; offset < 40; offset++) {
      final idx = (actor.position + offset) % 40;
      final tile = tiles[idx];
      if (!tile.isPurchasable) continue;
      final st = propertyStateOf(idx);
      if (st.ownerId != null && st.ownerId != actor.id && !st.isMortgaged) {
        return idx;
      }
    }
    return null;
  }

  List<ActionCardKind> _dealInitialActionCards(GameRulesConfig rulesConfig) {
    if (!rulesConfig.actionCardsEnabled) return const <ActionCardKind>[];
    final pool = List<ActionCardKind>.of(ActionCardKind.values)..shuffle(_random);
    return pool.take(3).toList(growable: false);
  }

  Future<bool> playActionCard(ActionCardKind card) async {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return false;
      _onSendRemoteAction?.call(
        RemotePlayerAction(type: 'play_action_card', amount: card.index),
      );
      return true;
    }
    final actor = currentPlayer;
    if (actor == null ||
        awaitingTurnHandoff ||
        (_phase != TurnPhase.waitingForRoll &&
            _phase != TurnPhase.readyToEndTurn)) {
      return false;
    }
    final cardIdx = actor.actionCards.indexOf(card);
    if (cardIdx == -1) return false;

    final remaining = List<ActionCardKind>.of(actor.actionCards)
      ..removeAt(cardIdx);
    var updated = actor.copyWith(actionCards: remaining);

    switch (card) {
      case ActionCardKind.rentShield:
        updated = updated.copyWith(rentShieldActive: true);
        _updatePlayer(updated);
        _emitBanner(
          tag: 'КАРТА ДЕЙСТВИЯ',
          title: '${updated.name}: Юридический щит!',
          subtitle: 'Следующая оплата ренты сопернику составит 0 млн',
          tone: ConsoleBannerTone.deal,
        );
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.card,
          title: 'Применена карта: ${card.title}',
          details: card.description,
          balanceAfter: updated.cash,
        );
        _persistState();
        _safeNotify();
        return true;

      case ActionCardKind.buildDiscount:
        updated = updated.copyWith(buildDiscountActive: true);
        _updatePlayer(updated);
        _emitBanner(
          tag: 'КАРТА ДЕЙСТВИЯ',
          title: '${updated.name}: Субсидия 50%!',
          subtitle: 'Следующая постройка филиала или БЦ в 2 раза дешевле',
          tone: ConsoleBannerTone.deal,
        );
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.card,
          title: 'Применена карта: ${card.title}',
          details: card.description,
          balanceAfter: updated.cash,
        );
        _persistState();
        _safeNotify();
        return true;

      case ActionCardKind.auditLeader:
        _updatePlayer(updated);
        final opponents = _players
            .where((p) => p.id != updated.id && !p.isBankrupt)
            .toList()
          ..sort(
            (a, b) =>
                calculateNetWorth(b.id).compareTo(calculateNetWorth(a.id)),
          );
        if (opponents.isNotEmpty) {
          final leader = opponents.first;
          final transfer = min(100, max(0, leader.cash));
          _updatePlayer(leader.copyWith(cash: leader.cash - transfer));
          _updatePlayer(updated.copyWith(cash: updated.cash + transfer));
          _emitBanner(
            tag: 'АУДИТ ЛИДЕРА',
            title: '${leader.name} выплачивает $transfer млн!',
            subtitle: 'В пользу игрока ${updated.name}',
            tone: ConsoleBannerTone.deal,
          );
          _recordEvent(
            actor: currentPlayer!,
            category: ChronicleCategory.tax,
            title: 'Аудит лидера: +$transfer млн от ${leader.name}',
            details: card.description,
            amountBadge: '+$transfer млн',
            isPositiveAmount: true,
            balanceAfter: currentPlayer!.cash,
          );
          _checkSpecialGoalVictory();
        }
        _persistState();
        _safeNotify();
        return true;

      case ActionCardKind.sabotageVisit:
        _updatePlayer(updated);
        final opponents = _players
            .where((p) => p.id != updated.id && !p.isBankrupt)
            .toList()
          ..sort(
            (a, b) =>
                calculateNetWorth(b.id).compareTo(calculateNetWorth(a.id)),
          );
        if (opponents.isNotEmpty) {
          final target = opponents.first;
          _updatePlayer(target.copyWith(position: 10));
          _emitBanner(
            tag: 'ПЕРЕХВАТ МАРШРУТА',
            title: '${target.name} перенаправлен к Отделу полиции!',
            subtitle: 'Просто визит — без задержания, но маршрут сбит',
            tone: ConsoleBannerTone.alert,
          );
          _recordEvent(
            actor: updated,
            category: ChronicleCategory.card,
            title: 'Перехват: ${target.name} → клетка Полиции',
            details: card.description,
            balanceAfter: updated.cash,
            tileIndex: 10,
          );
        }
        _persistState();
        _safeNotify();
        return true;

      case ActionCardKind.dashBoost:
        _updatePlayer(updated);
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.card,
          title: 'Применена карта: ${card.title}',
          details: card.description,
          balanceAfter: updated.cash,
        );
        await _moveSteps(3, _sessionGeneration);
        return true;

      case ActionCardKind.teleportFree:
        _updatePlayer(updated);
        int? freeIdx;
        for (var offset = 1; offset < 40; offset++) {
          final idx = (updated.position + offset) % 40;
          if (tiles[idx].isPurchasable && propertyStateOf(idx).ownerId == null) {
            freeIdx = idx;
            break;
          }
        }
        _recordEvent(
          actor: updated,
          category: ChronicleCategory.card,
          title: freeIdx != null
              ? 'Экспресс-лот → «${tiles[freeIdx].shortName}»'
              : 'Применена карта: ${card.title}',
          details: card.description,
          balanceAfter: updated.cash,
          tileIndex: freeIdx,
        );
        if (freeIdx != null) {
          await _moveDirectlyToTile(
            freeIdx,
            awardPassStart: true,
            gen: _sessionGeneration,
          );
        } else {
          _persistState();
          _safeNotify();
        }
        return true;
    }
  }

  bool _checkSpecialGoalVictory() {
    if (_rulesConfig.quickMode != QuickGameMode.specialGoal ||
        _phase == TurnPhase.gameOver) {
      return false;
    }
    Player? achievedBy;
    for (final p in _players) {
      if (p.isBankrupt) continue;
      final met = switch (_rulesConfig.specialGoalKind) {
        SpecialGoalKind.firstBusinessCenter => tiles.any(
            (t) =>
                t.isPurchasable &&
                propertyStateOf(t.index).ownerId == p.id &&
                propertyStateOf(t.index).level >= 5,
          ),
        SpecialGoalKind.propertyCount => ownedPropertiesOf(p.id).length >= 8,
        SpecialGoalKind.rentCollected => p.totalRentCollected >= 600,
        SpecialGoalKind.netWorthTarget => calculateNetWorth(p.id) >= 2500,
        SpecialGoalKind.monopolySets => DistrictGroup.values
                .where((g) => ownsFullDistrict(p.id, g))
                .length >=
            2,
      };
      if (met) {
        achievedBy = p;
        break;
      }
    }
    if (achievedBy == null) return false;

    _winner = achievedBy;
    _finalizeMatchAnalyticsBeforeGameOver();
    _phase = TurnPhase.gameOver;
    _completedMatchStatsToken++;
    _storageService.clearSavedGame();
    _hasSavedSession = false;
    _emitBanner(
      tag: 'ЦЕЛЬ ДОСТИГНУТА!',
      title: '${achievedBy.name} выполнил цель «${_rulesConfig.specialGoalKind.title}»!',
      subtitle: _rulesConfig.specialGoalKind.description,
      tone: ConsoleBannerTone.monopoly,
    );
    _recordEvent(
      actor: achievedBy,
      category: ChronicleCategory.system,
      title: 'Победа по особой цели: ${_rulesConfig.specialGoalKind.title}',
      details: _rulesConfig.specialGoalKind.description,
      balanceAfter: achievedBy.cash,
    );
    _safeNotify();
    return true;
  }

  void endTurn() {
    if (_isMultiplayer && !_isMultiplayerHost) {
      if (!canControlCurrentTurn) return;
      _onSendRemoteAction?.call(const RemotePlayerAction(type: 'end_turn'));
      return;
    }
    if (_phase != TurnPhase.readyToEndTurn) return;
    _advanceToNextPlayer();
  }

  void _advanceToNextPlayer() {
    final activeCount = _players.where((p) => !p.isBankrupt).length;
    if (activeCount <= 1) {
      final remaining = _players.where((p) => !p.isBankrupt).toList();
      _winner = remaining.isEmpty ? _players.first : remaining.first;
      _finalizeMatchAnalyticsBeforeGameOver();
      _phase = TurnPhase.gameOver;
      _completedMatchStatsToken++;
      _storageService.clearSavedGame();
      _hasSavedSession = false;
      _safeNotify();
      return;
    }

    final outgoing = currentPlayer;
    if (outgoing != null && !outgoing.isBot) {
      _lastHumanTouchPlayerId = outgoing.id;
    }

    var nextIndex = _currentPlayerIndex;
    var advancedRound = false;
    for (var i = 0; i < _players.length; i++) {
      nextIndex = (nextIndex + 1) % _players.length;
      if (nextIndex == 0) {
        _turnNumber++;
        advancedRound = true;
      }
      if (!_players[nextIndex].isBankrupt) {
        break;
      }
    }
    if (advancedRound) {
      _captureNetWorthRoundPoint(_turnNumber);
      if (_rulesConfig.quickMode == QuickGameMode.roundLimit &&
          _turnNumber > _rulesConfig.roundLimit) {
        finishMatchByNetWorth();
        return;
      }
    }

    _currentPlayerIndex = nextIndex;
    _consecutiveDoubles = 0;
    _extraRollGranted = false;
    _activeEventCard = null;
    _auctionState = null;
    _activeTradeOffer = null;
    _pendingMortgageTransfers = <PendingMortgageTransfer>[];
    _mortgageTransferBatchTotal = 0;
    _advanceTurnAfterMortgageTransfers = false;
    _pendingCreditorId = null;
    _pendingRentTileIndex = null;
    _phase = TurnPhase.waitingForRoll;
    _selectedTileIndex = currentPlayer?.position ?? 0;
    _maybeArmTurnHandoff(currentPlayer);

    _persistState();
    _safeNotify();
    _scheduleBotIfNeeded();
  }

  void _executeBotBuyDecision(Player bot, BoardTile tile) {
    final completesDistrict = tile.group != null &&
        _tilesInGroup(tile.group!)
                .where((t) => propertyStateOf(t.index).ownerId == bot.id)
                .length ==
            _tilesInGroup(tile.group!).length - 1;

    final baseReserve = switch (bot.difficulty) {
      BotDifficulty.veryEasy => 220,
      BotDifficulty.easy => 150,
      BotDifficulty.normal => 110,
      BotDifficulty.hard => 50,
    };
    final safetyReserve = completesDistrict ? min(40, baseReserve) : baseReserve;
    if (bot.cash >= tile.price + safetyReserve ||
        (bot.cash >= tile.price && tile.price <= 200)) {
      buyCurrentProperty();
    } else {
      skipBuyingProperty();
    }
  }

  void _performBotManagement() {
    var bot = currentPlayer;
    if (bot == null || !bot.isBot || bot.isBankrupt) return;

    final reserve = switch (bot.difficulty) {
      BotDifficulty.veryEasy => 340,
      BotDifficulty.easy => 280,
      BotDifficulty.normal => 240,
      BotDifficulty.hard => 140,
    };

    for (final tile in tiles) {
      bot = currentPlayer!;
      if (bot.cash > tile.unmortgageCost + reserve + 40 &&
          canUnmortgage(tile.index, bot.id)) {
        unmortgageProperty(tile.index);
      }
    }

    var built = true;
    while (built) {
      built = false;
      for (final tile in tiles) {
        bot = currentPlayer!;
        if (bot.cash > tile.houseCost + reserve &&
            canBuildOn(tile.index, bot.id)) {
          buildStructure(tile.index);
          built = true;
        }
      }
    }
  }

  Future<void> _maybeBotPlayActionCard() async {
    final bot = currentPlayer;
    if (bot == null ||
        !bot.isBot ||
        bot.isBankrupt ||
        bot.actionCards.isEmpty ||
        _phase != TurnPhase.waitingForRoll) {
      return;
    }
    if (bot.difficulty == BotDifficulty.veryEasy && _random.nextInt(4) != 0) {
      return;
    }
    if (bot.actionCards.contains(ActionCardKind.auditLeader) && _turnNumber >= 2) {
      await playActionCard(ActionCardKind.auditLeader);
      return;
    }
    if (bot.actionCards.contains(ActionCardKind.rentShield) &&
        !bot.rentShieldActive &&
        bot.cash < 450) {
      await playActionCard(ActionCardKind.rentShield);
      return;
    }
    if (bot.actionCards.contains(ActionCardKind.buildDiscount) &&
        !bot.buildDiscountActive &&
        DistrictGroup.values.any((g) => ownsFullDistrict(bot.id, g))) {
      await playActionCard(ActionCardKind.buildDiscount);
      return;
    }
    if (bot.actionCards.contains(ActionCardKind.teleportFree) &&
        bot.cash >= 350 &&
        tiles.any(
          (t) => t.isPurchasable && propertyStateOf(t.index).ownerId == null,
        )) {
      await playActionCard(ActionCardKind.teleportFree);
      return;
    }
  }

  void _scheduleBotIfNeeded() {
    final actor = currentPlayer;
    if (actor == null || !actor.isBot || _phase != TurnPhase.waitingForRoll) {
      return;
    }
    final gen = _sessionGeneration;
    Future<void>(() async {
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 1050));
      }
      if (!_isValidSession(gen) || _phase != TurnPhase.waitingForRoll) return;
      final refreshed = currentPlayer!;
      if (refreshed.inJail) {
        if (refreshed.jailFreeCards > 0) {
          useJailFreeCard();
        } else if (refreshed.cash >= 260) {
          payJailFine();
        }
      }
      _performBotManagement();
      await _maybeBotPlayActionCard();
      if (_isValidSession(gen) && _phase == TurnPhase.waitingForRoll) {
        await rollDiceAndMove();
      }
    });
  }

  void _scheduleBotEndTurn() {
    final gen = _sessionGeneration;
    Future<void>(() async {
      _performBotManagement();
      if (enableAnimations &&
          _phase == TurnPhase.readyToEndTurn &&
          _tryBotProposeSmartTrade()) {
        // Wait for recipient (human or AI) to accept/decline;
        // _resumeBotAfterTradeIfNeeded() will re-enter _scheduleBotEndTurn().
        return;
      }
      if (enableAnimations) {
        await Future<void>.delayed(const Duration(milliseconds: 950));
      }
      if (_isValidSession(gen) && _phase == TurnPhase.readyToEndTurn) {
        endTurn();
      }
    });
  }

  /// Occasionally lets an AI bot propose a fair monopoly-completing deal
  /// (cash buyout at 150% face price or mutual tile swap), just like Switch AI.
  bool _tryBotProposeSmartTrade() {
    final bot = currentPlayer;
    if (bot == null || !bot.isBot || bot.isBankrupt || bot.inJail) return false;
    if (_turnNumber < 3) return false;
    final lastAttempt = _lastBotTradeTurnByPlayer[bot.id] ?? -10;
    if (_turnNumber - lastAttempt < 3) return false;

    final botTradable = tradablePropertiesOf(bot.id).map((t) => t.index).toSet();

    for (final group in DistrictGroup.values) {
      final groupTiles = _tilesInGroup(group);
      final ownedByBot = groupTiles
          .where((t) => propertyStateOf(t.index).ownerId == bot.id)
          .toList();
      if (ownedByBot.length != groupTiles.length - 1) continue;

      final missingTile = groupTiles.firstWhere(
        (t) => propertyStateOf(t.index).ownerId != bot.id,
      );
      final targetOwnerId = propertyStateOf(missingTile.index).ownerId;
      if (targetOwnerId == null) continue;
      final targetOwner = playerById(targetOwnerId);
      if (targetOwner == null || targetOwner.isBankrupt) continue;

      final targetTradable =
          tradablePropertiesOf(targetOwner.id).map((t) => t.index).toSet();
      if (!targetTradable.contains(missingTile.index)) continue;

      // Option 1: Mutual swap if bot holds a single spare tile from a district
      // where targetOwner already owns at least 1 tile (and bot owns only 1).
      int? spareSwapTileIdx;
      for (final candidateIdx in botTradable) {
        final cand = tiles[candidateIdx];
        if (cand.group == null || cand.group == group) continue;
        final cgTiles = _tilesInGroup(cand.group!);
        final botInCg = cgTiles
            .where((t) => propertyStateOf(t.index).ownerId == bot.id)
            .length;
        final targetInCg = cgTiles
            .where((t) => propertyStateOf(t.index).ownerId == targetOwner.id)
            .length;
        if (botInCg == 1 && targetInCg >= 1) {
          spareSwapTileIdx = candidateIdx;
          break;
        }
      }

      TradeOffer? candidateOffer;
      if (spareSwapTileIdx != null) {
        final swapTile = tiles[spareSwapTileIdx];
        final diff = missingTile.price - swapTile.price;
        final cashTopUp = diff > 0 ? min(bot.cash - 120, diff + 30) : 0;
        if (cashTopUp >= 0) {
          candidateOffer = TradeOffer(
            proposerId: bot.id,
            recipientId: targetOwner.id,
            offeredTileIndices: <int>[spareSwapTileIdx],
            requestedTileIndices: <int>[missingTile.index],
            offeredCash: max(0, cashTopUp),
          );
        }
      } else {
        final generousCash = (missingTile.price * 1.5).round();
        if (bot.cash >= generousCash + 220) {
          candidateOffer = TradeOffer(
            proposerId: bot.id,
            recipientId: targetOwner.id,
            requestedTileIndices: <int>[missingTile.index],
            offeredCash: generousCash,
          );
        }
      }

      if (candidateOffer != null && isTradeOfferValid(candidateOffer)) {
        _lastBotTradeTurnByPlayer[bot.id] = _turnNumber;
        return proposeTrade(candidateOffer);
      }
    }
    return false;
  }

  void _updatePlayer(Player updated) {
    final idx = _players.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      _players = List<Player>.of(_players)..[idx] = updated;
    }
  }

  void _recordEvent({
    required ChronicleCategory category,
    required String title,
    required String details,
    Player? actor,
    String? amountBadge,
    bool? isPositiveAmount,
    int? balanceAfter,
    int? tileIndex,
  }) {
    _chronicle.insert(
      0,
      ChronicleEntry(
        turnNumber: _turnNumber,
        category: category,
        title: title,
        details: details,
        actorName: actor?.name,
        actorColorValue: actor?.colorValue,
        amountBadge: amountBadge,
        isPositiveAmount: isPositiveAmount,
        balanceAfter: balanceAfter,
        tileIndex: tileIndex,
      ),
    );
    if (_chronicle.length > 80) {
      _chronicle.removeLast();
    }
  }

  String _pluralCells(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'клетку';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'клетки';
    }
    return 'клеток';
  }

  void _captureNetWorthRoundPoint([int? explicitRound]) {
    if (_players.isEmpty) return;
    final r = explicitRound ?? _turnNumber;
    final snapshotMap = <String, int>{
      for (final p in _players)
        p.id: p.isBankrupt ? 0 : max(0, calculateNetWorth(p.id)),
    };
    if (_netWorthHistory.isNotEmpty && _netWorthHistory.last.round == r) {
      _netWorthHistory[_netWorthHistory.length - 1] = NetWorthRoundPoint(
        round: r,
        netWorthByPlayer: snapshotMap,
      );
    } else {
      _netWorthHistory.add(
        NetWorthRoundPoint(
          round: r,
          netWorthByPlayer: snapshotMap,
        ),
      );
    }
  }

  void _finalizeMatchAnalyticsBeforeGameOver() {
    if (_players.isEmpty) return;
    if (_netWorthHistory.isEmpty) {
      _captureNetWorthRoundPoint(1);
    }
    final lastRecordedRound = _netWorthHistory.last.round;
    final finalRound = _netWorthHistory.length == 1
        ? max(_turnNumber, lastRecordedRound + 1)
        : max(_turnNumber, lastRecordedRound);
    final finalMap = <String, int>{
      for (final p in _players)
        p.id: p.isBankrupt ? 0 : max(0, calculateNetWorth(p.id)),
    };
    if (_netWorthHistory.length >= 2 &&
        _netWorthHistory.last.round == finalRound) {
      _netWorthHistory[_netWorthHistory.length - 1] = NetWorthRoundPoint(
        round: finalRound,
        netWorthByPlayer: finalMap,
      );
    } else {
      _netWorthHistory.add(
        NetWorthRoundPoint(
          round: finalRound,
          netWorthByPlayer: finalMap,
        ),
      );
    }
  }

  Future<void> _persistState() async {
    if (_isMultiplayer) return;
    if (_phase == TurnPhase.setup ||
        _phase == TurnPhase.determiningOrder ||
        _phase == TurnPhase.resolvingMortgageTransfer ||
        _phase == TurnPhase.gameOver) {
      return;
    }
    final payload = <String, dynamic>{
      'players': _players.map((p) => p.toJson()).toList(),
      'properties': _properties.values.map((p) => p.toJson()).toList(),
      'currentPlayerIndex': _currentPlayerIndex,
      'die1': _die1,
      'die2': _die2,
      'turnNumber': _turnNumber,
      'boardId': _selectedBoardId.code,
      'customBoard': _customBoard?.toJson(),
      'phase': _phase.index,
      'passDeviceHandoffEnabled': _passDeviceHandoffEnabled,
      'chronicle': _chronicle.take(35).map((e) => e.toJson()).toList(),
      'netWorthHistory': _netWorthHistory.map((p) => p.toJson()).toList(),
      'rentEarnedByTile': <String, int>{
        for (final entry in _rentEarnedByTile.entries)
          entry.key.toString(): entry.value,
      },
    };
    await _storageService.saveGame(payload);
    _hasSavedSession = true;
  }

  bool _isValidSession(int gen) => !_disposed && gen == _sessionGeneration;

  void _cancelInactivityTimer() {
    _inactivityCheckTimer?.cancel();
    _inactivityCheckTimer = null;
    _inactivityDeadline = null;
    _trackedAwaitedKey = null;
    _turnRemainingSeconds = null;
  }

  int _computeCeilSeconds(Duration d) {
    if (d.inMilliseconds <= 0) return 0;
    return (d.inMilliseconds / 1000).ceil();
  }

  void _armHostInactivityDeadline() {
    final now = DateTime.now();
    _inactivityDeadline = now.add(multiplayerInactivityTimeout);
    _turnRemainingSeconds = _computeCeilSeconds(multiplayerInactivityTimeout);
    _ensureHostInactivityTicker();
  }

  void _ensureHostInactivityTicker() {
    if (_inactivityCheckTimer != null) return;
    final interval = multiplayerInactivityTimeout < const Duration(seconds: 2)
        ? const Duration(milliseconds: 25)
        : const Duration(seconds: 1);
    _inactivityCheckTimer = Timer.periodic(interval, (_) {
      if (_disposed || !_isMultiplayer || !_isMultiplayerHost) {
        _cancelInactivityTimer();
        return;
      }
      final awaited = awaitedMultiplayerHumanPlayer;
      final deadline = _inactivityDeadline;
      if (awaited == null || deadline == null) {
        if (_turnRemainingSeconds != null) {
          _cancelInactivityTimer();
          notifyListeners();
        }
        return;
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining.inMilliseconds <= 0) {
        final timedOutPlayerId = awaited.id;
        _cancelInactivityTimer();
        if (_onPlayerInactivityTimeout != null) {
          _onPlayerInactivityTimeout!(timedOutPlayerId);
        } else {
          convertDisconnectedPlayerToBot(
            timedOutPlayerId,
            isInactivityKick: true,
          );
        }
        return;
      }
      final nextSec = _computeCeilSeconds(remaining);
      if (nextSec != _turnRemainingSeconds) {
        _turnRemainingSeconds = nextSec;
        notifyListeners();
      }
    });
  }

  void _armClientCountdownDisplay(Duration remaining) {
    _inactivityDeadline = DateTime.now().add(remaining);
    _turnRemainingSeconds = _computeCeilSeconds(remaining);
    if (_inactivityCheckTimer != null) return;
    final interval = remaining < const Duration(seconds: 2)
        ? const Duration(milliseconds: 40)
        : const Duration(seconds: 1);
    _inactivityCheckTimer = Timer.periodic(interval, (_) {
      if (_disposed || !_isMultiplayer || _isMultiplayerHost) {
        _cancelInactivityTimer();
        return;
      }
      final deadline = _inactivityDeadline;
      if (deadline == null || awaitedMultiplayerHumanPlayer == null) {
        _cancelInactivityTimer();
        return;
      }
      final rem = deadline.difference(DateTime.now());
      final nextSec = _computeCeilSeconds(rem);
      if (nextSec != _turnRemainingSeconds) {
        _turnRemainingSeconds = nextSec;
        notifyListeners();
      }
    });
  }

  void _syncHostInactivityWatchdogBeforeBroadcast() {
    if (!_isMultiplayer || !_isMultiplayerHost) return;
    final awaited = awaitedMultiplayerHumanPlayer;
    if (awaited == null) {
      _cancelInactivityTimer();
      return;
    }
    final key =
        '${awaited.id}|${_phase.index}|$_turnNumber|${awaited.cash}|${awaited.jailFreeCards}|$usedCityBranches|$usedCityCenters|${_auctionState?.currentBid ?? -1}|${_auctionState?.passedIds.length ?? 0}|${_activeTradeOffer?.proposerId ?? ""}|${_activeTradeOffer?.counterRound ?? 0}|${_pendingMortgageTransfers.length}|${activeMortgageTransfer?.ownerId ?? ""}|${activeMortgageTransfer?.tileIndex ?? -1}|${_rollOffState?.round ?? 0}|${_rollOffState?.activeRollerId ?? ""}';
    if (key != _trackedAwaitedKey) {
      _trackedAwaitedKey = key;
      _armHostInactivityDeadline();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      if (_isMultiplayer &&
          _isMultiplayerHost &&
          _phase != TurnPhase.setup) {
        _syncHostInactivityWatchdogBeforeBroadcast();
        if (_onBroadcastSnapshot != null) {
          _onBroadcastSnapshot!(exportMultiplayerSnapshot());
        }
      }
      notifyListeners();
    }
  }

  void pauseTimersOnScreenDispose() {
    _inactivityCheckTimer?.cancel();
    _inactivityCheckTimer = null;
    for (final t in _reactionTimers.values) {
      t.cancel();
    }
    _reactionTimers.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelInactivityTimer();
    for (final t in _reactionTimers.values) {
      t.cancel();
    }
    _reactionTimers.clear();
    super.dispose();
  }
}
