import 'dart:math' as math;

import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/custom_board_service.dart';
import '../../../../data/services/local_auth_database.dart';
import '../../../../data/services/multiplayer_service.dart';
import '../../../../data/services/pwa_install_service.dart';
import '../../../../data/services/room_invite_helper.dart';
import '../../../../data/services/settings_service.dart';
import '../../../../data/services/sound_feedback_service.dart';
import '../../../../domain/models/chronicle_entry.dart';
import '../../../../domain/models/event_card.dart';
import '../../../../domain/models/multiplayer_models.dart';
import '../../../../domain/models/player.dart';
import '../../../../domain/models/player_reaction.dart';
import '../../../../domain/models/trade_and_auction_models.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../../../core/widgets/qr_code_view.dart';
import '../flame/bely_monopoly_game.dart';
import '../view_models/game_view_model.dart';
import 'auction_overlay.dart';
import 'board_constructor_view.dart';
import 'chronicle_sheet.dart';
import 'console_banner_overlay.dart';
import 'main_menu_view.dart';
import 'mortgage_transfer_overlay.dart';
import 'multiplayer_lobby_view.dart';
import 'player_portfolio_sheet.dart';
import 'rules_guide_sheet.dart';
import 'settings_view.dart';
import 'setup_lobby_view.dart';
import 'tile_details_sheet.dart';
import 'trade_sheet.dart';
import 'turn_handoff_overlay.dart';
import 'turn_order_overlay.dart';
import 'victory_analytics_overlay.dart';

enum _MenuSection {
  mainMenu,
  singlePlayer,
  multiplayer,
  constructor,
  settings,
}

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.viewModel,
    required this.pwaService,
    required this.settingsService,
    required this.multiplayerService,
    this.customBoardService,
    this.authDatabase,
    this.initialInviteRoomCode,
  });

  final GameViewModel viewModel;
  final PwaInstallService pwaService;
  final SettingsService settingsService;
  final MultiplayerService multiplayerService;
  final CustomBoardService? customBoardService;
  final LocalAuthDatabase? authDatabase;
  final String? initialInviteRoomCode;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final BelyMonopolyGame _flameGame;
  late final CustomBoardService _customBoardService;
  late final bool _ownsCustomBoardService;
  _MenuSection _section = _MenuSection.mainMenu;
  bool _handledInitialInviteRoute = false;
  bool _reactionWheelOpen = false;
  final Set<String> _dismissedHints = <String>{};
  static const SoundFeedbackService _sound = SoundFeedbackService();
  TurnPhase? _lastSoundPhase;
  int _lastBannerSeqSound = 0;
  int? _lastSoundPlayerPos;
  int _lastChronicleLenSound = 0;

  @override
  void initState() {
    super.initState();
    _ownsCustomBoardService = widget.customBoardService == null;
    _customBoardService = widget.customBoardService ?? CustomBoardService();
    if (_ownsCustomBoardService) {
      _customBoardService.initialize();
    }
    _lastSoundPhase = widget.viewModel.phase;
    _lastBannerSeqSound = widget.viewModel.latestBanner?.seq ?? 0;
    widget.viewModel.addListener(_handleSoundFeedback);
    _flameGame = BelyMonopolyGame(
      viewModel: widget.viewModel,
      settingsService: widget.settingsService,
      onInspectTile: (tileIndex) {
        if (!mounted) return;
        showTileDetailsSheet(
          context,
          viewModel: widget.viewModel,
          tileIndex: tileIndex,
        );
      },
    );
  }

  void _handleSoundFeedback() {
    final enabled = widget.settingsService.soundEnabled;
    if (!enabled) return;
    final vm = widget.viewModel;
    if (vm.phase != _lastSoundPhase) {
      final prevPhase = _lastSoundPhase;
      _lastSoundPhase = vm.phase;
      if (vm.phase == TurnPhase.rolling) {
        _sound.playDiceRoll(enabled: true);
      } else if (vm.phase == TurnPhase.auction) {
        _sound.playAuctionTap(enabled: true);
      } else if (vm.phase == TurnPhase.gameOver) {
        _sound.playVictoryFanfare(enabled: true);
      } else if (prevPhase == TurnPhase.awaitingBuyDecision &&
          vm.phase != TurnPhase.auction) {
        _sound.playDealChime(enabled: true);
      }
    }
    final activePos = vm.currentPlayer?.position;
    if (vm.phase == TurnPhase.moving &&
        activePos != null &&
        activePos != _lastSoundPlayerPos) {
      _lastSoundPlayerPos = activePos;
      _sound.playStepTick(enabled: true);
    } else if (vm.phase != TurnPhase.moving) {
      _lastSoundPlayerPos = activePos;
    }
    if (vm.chronicle.length != _lastChronicleLenSound) {
      _lastChronicleLenSound = vm.chronicle.length;
      if (vm.chronicle.isNotEmpty &&
          vm.chronicle.first.category == ChronicleCategory.building) {
        _sound.playBuildHammer(enabled: true);
      }
    }
    final banner = vm.latestBanner;
    if (banner != null && banner.seq != _lastBannerSeqSound) {
      _lastBannerSeqSound = banner.seq;
      if (banner.tone == ConsoleBannerTone.monopoly) {
        _sound.playMonopolyFanfare(enabled: true);
      } else if (banner.tone == ConsoleBannerTone.alert) {
        _sound.playAlert(enabled: true);
      } else if (banner.tone == ConsoleBannerTone.deal) {
        _sound.playDealChime(enabled: true);
      }
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_handleSoundFeedback);
    widget.viewModel.pauseTimersOnScreenDispose();
    widget.multiplayerService.pauseTimersOnScreenDispose();
    if (_ownsCustomBoardService) {
      _customBoardService.dispose();
    }
    super.dispose();
  }

  Future<void> _goToMainMenu() async {
    if (widget.viewModel.isMultiplayer) {
      await widget.multiplayerService.leaveRoom();
    }
    if (widget.viewModel.phase != TurnPhase.setup) {
      await widget.viewModel.returnToSetup();
    }
    if (!mounted) return;
    setState(() {
      _section = _MenuSection.mainMenu;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.viewModel,
        widget.multiplayerService,
        widget.settingsService,
      ]),
      builder: (context, _) {
        if (widget.viewModel.phase == TurnPhase.setup) {
          final mpStatus = widget.multiplayerService.status;
          final shouldAutoShowMultiplayer = mpStatus ==
                  MultiplayerStatus.connecting ||
              mpStatus == MultiplayerStatus.inLobby ||
              (!_handledInitialInviteRoute &&
                  widget.initialInviteRoomCode != null);
          if (shouldAutoShowMultiplayer && _section == _MenuSection.mainMenu) {
            _handledInitialInviteRoute = true;
            _section = _MenuSection.multiplayer;
          }

          Widget menuScreen;
          if (_section == _MenuSection.settings) {
            menuScreen = SettingsView(
              settingsService: widget.settingsService,
              authDatabase: widget.authDatabase,
              customBoardService: _customBoardService,
              onBack: () => setState(() => _section = _MenuSection.mainMenu),
            );
          } else if (_section == _MenuSection.constructor) {
            menuScreen = BoardConstructorView(
              customBoardService: _customBoardService,
              onBack: () => setState(() => _section = _MenuSection.mainMenu),
            );
          } else if (_section == _MenuSection.multiplayer) {
            menuScreen = MultiplayerLobbyView(
              viewModel: widget.viewModel,
              multiplayerService: widget.multiplayerService,
              settingsService: widget.settingsService,
              customBoardService: _customBoardService,
              initialRoomCode: widget.initialInviteRoomCode,
              onOpenConstructor: () =>
                  setState(() => _section = _MenuSection.constructor),
              onBackToMainMenu: () => setState(() {
                _handledInitialInviteRoute = true;
                _section = _MenuSection.mainMenu;
              }),
            );
          } else if (_section == _MenuSection.singlePlayer) {
            menuScreen = SetupLobbyView(
              viewModel: widget.viewModel,
              settingsService: widget.settingsService,
              customBoardService: _customBoardService,
              onOpenConstructor: () =>
                  setState(() => _section = _MenuSection.constructor),
              onBackToMainMenu: () =>
                  setState(() => _section = _MenuSection.mainMenu),
            );
          } else {
            menuScreen = MainMenuView(
              settingsService: widget.settingsService,
              pwaService: widget.pwaService,
              hasSavedSession: widget.viewModel.hasSavedSession,
              onResumeSession: widget.viewModel.hasSavedSession
                  ? () => widget.viewModel.resumeSavedGame()
                  : null,
              onSinglePlayer: () =>
                  setState(() => _section = _MenuSection.singlePlayer),
              onMultiplayer: () =>
                  setState(() => _section = _MenuSection.multiplayer),
              onOpenConstructor: () =>
                  setState(() => _section = _MenuSection.constructor),
              onOpenSettings: () =>
                  setState(() => _section = _MenuSection.settings),
            );
          }

          final kickMsg = widget.multiplayerService.kickedNoticeMessage;
          if (kickMsg == null) {
            return menuScreen;
          }
          return Stack(
            children: <Widget>[
              Positioned.fill(child: menuScreen),
              Positioned.fill(child: _buildKickedNoticeOverlay(kickMsg)),
            ],
          );
        }

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.space): () {
              final vm = widget.viewModel;
              if (vm.phase == TurnPhase.determiningOrder &&
                  vm.canControlCurrentTurn) {
                vm.rollForTurnOrder();
              } else if (vm.phase == TurnPhase.waitingForRoll &&
                  vm.canControlCurrentTurn &&
                  !vm.awaitingTurnHandoff) {
                vm.rollDiceAndMove();
              } else if (vm.phase == TurnPhase.readyToEndTurn &&
                  vm.canControlCurrentTurn) {
                vm.endTurn();
              }
            },
            const SingleActivator(LogicalKeyboardKey.keyB): () {
              final vm = widget.viewModel;
              if (vm.phase == TurnPhase.awaitingBuyDecision &&
                  vm.canControlCurrentTurn) {
                vm.buyCurrentProperty();
              }
            },
            const SingleActivator(LogicalKeyboardKey.keyA): () {
              final vm = widget.viewModel;
              if (vm.phase == TurnPhase.awaitingBuyDecision &&
                  vm.canControlCurrentTurn) {
                vm.skipBuyingProperty();
              }
            },
            const SingleActivator(LogicalKeyboardKey.keyT): () {
              final vm = widget.viewModel;
              if (vm.canInitiateTrade) {
                showTradeBuilderSheet(context, viewModel: vm);
              }
            },
            const SingleActivator(LogicalKeyboardKey.keyJ): () {
              showChronicleSheet(context, viewModel: widget.viewModel);
            },
            const SingleActivator(LogicalKeyboardKey.digit0): () {
              if (widget.viewModel.cameraFollowActive) {
                widget.viewModel.toggleCameraFollow();
              }
              _flameGame.resetCameraOverview();
            },
            const SingleActivator(LogicalKeyboardKey.numpad0): () {
              if (widget.viewModel.cameraFollowActive) {
                widget.viewModel.toggleCameraFollow();
              }
              _flameGame.resetCameraOverview();
            },
          },
          child: Focus(
            autofocus: true,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                _sound.unlock(enabled: widget.settingsService.soundEnabled);
                widget.viewModel.notifyLocalUserActivity();
              },
              child: Scaffold(
                body: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (widget.viewModel.isSpectator) {
                        return _buildSpectatorTvTableLayout(context);
                      }
                      final isWide = constraints.maxWidth >= 880;
                      if (isWide) {
                        return _buildWideLayout(context);
                      }
                      return _buildCompactMobileLayout(context);
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSpectatorTvTableLayout(BuildContext context) {
    final vm = widget.viewModel;
    final actor = vm.currentPlayer;
    final code = vm.roomCode ?? '------';

    return Column(
      children: <Widget>[
        // Big-Screen TV Broadcast Header
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
          decoration: const BoxDecoration(
            color: AppTheme.surfaceCard,
            border: Border(bottom: BorderSide(color: Colors.white12)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.amberLight.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.amberLight.withValues(alpha: 0.55),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.tv_rounded,
                      size: 16,
                      color: AppTheme.amberLight,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'ИГРОВОЙ СТОЛ • ТВ',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: AppTheme.amberLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'РУССКИЙ МИЛЛИОНЕР • ${vm.activeBoardTitle} • Комната #$code • Круг ${vm.turnNumber}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              if (vm.turnRemainingSeconds != null) ...<Widget>[
                _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
                const SizedBox(width: 8),
              ],
              if (vm.diceTotal > 0) ...<Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: vm.isDoubles
                        ? AppTheme.gold.withValues(alpha: 0.22)
                        : Colors.white10,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '🎲 ${vm.die1}+${vm.die2}=${vm.diceTotal}${vm.isDoubles ? " ДУБЛЬ" : ""}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: vm.isDoubles ? AppTheme.goldLight : AppTheme.ivory,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              IconButton(
                tooltip: 'QR-код комнаты на экран',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.qr_code_2_rounded,
                  color: AppTheme.amberLight,
                ),
                onPressed: () => _showSpectatorQrPopup(context, code),
              ),
              IconButton(
                tooltip: 'Журнал событий',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.receipt_long_rounded,
                  color: AppTheme.goldLight,
                ),
                onPressed: () => showChronicleSheet(
                  context,
                  viewModel: vm,
                ),
              ),
              IconButton(
                tooltip: 'В главное меню',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.logout_rounded),
                onPressed: _goToMainMenu,
              ),
            ],
          ),
        ),
        _buildPlayersHorizontalStrip(context),
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: _buildTabletopBoardViewport(),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: _buildCameraFloatingControls(),
              ),
              if (vm.activeEventCard != null)
                Positioned.fill(
                  child: _buildEventCardOverlay(vm.activeEventCard!),
                ),
              if (vm.phase == TurnPhase.determiningOrder &&
                  vm.rollOffState != null)
                Positioned.fill(
                  child: TurnOrderOverlayCard(viewModel: vm),
                ),
              if (vm.phase == TurnPhase.auction && vm.auctionState != null)
                Positioned.fill(
                  child: AuctionOverlayCard(viewModel: vm),
                ),
              if (vm.phase == TurnPhase.awaitingTradeResponse &&
                  vm.activeTradeOffer != null)
                Positioned.fill(
                  child: IncomingTradeOverlayCard(viewModel: vm),
                ),
              if (vm.phase == TurnPhase.resolvingMortgageTransfer &&
                  vm.activeMortgageTransfer != null)
                Positioned.fill(
                  child: MortgageTransferOverlayCard(viewModel: vm),
                ),
              if (vm.phase == TurnPhase.gameOver)
                Positioned.fill(child: _buildVictoryOverlay(context)),
              Positioned(
                left: 12,
                top: 58,
                right: 12,
                child: _buildBeginnerHintBanner(),
              ),
              Positioned.fill(
                child: ConsoleBannerOverlay(banner: vm.latestBanner),
              ),
            ],
          ),
        ),
        // Bottom TV Live Ticker
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: const BoxDecoration(
            color: AppTheme.surfaceCard,
            border: Border(top: BorderSide(color: AppTheme.subtleBorder)),
          ),
          child: Row(
            children: <Widget>[
              if (actor != null) ...<Widget>[
                CircleAvatar(
                  radius: 12,
                  backgroundColor: actor.color,
                  child: Icon(actor.token.icon, size: 13, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Text(
                  'Ходит: ${actor.name}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.2,
                    color: AppTheme.goldLight,
                  ),
                ),
                const SizedBox(width: 12),
                Container(width: 1, height: 18, color: Colors.white12),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  vm.chronicle.isNotEmpty
                      ? '${vm.chronicle.first.title} — ${vm.chronicle.first.details}'
                      : 'Управляйте ходами, ставками и сделками со смартфонов',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showSpectatorQrPopup(BuildContext context, String code) {
    final inviteUrl = RoomInviteLinkHelper.buildInviteUrl(code);
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: GlassPanel(
              highlighted: true,
              accentColor: AppTheme.amberLight,
              padding: const EdgeInsets.all(20),
              borderRadius: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Подключение к столу #$code',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Отсканируйте QR-код со смартфона, чтобы играть как с контроллера',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 14),
                  QrCodeView(data: inviteUrl, dimension: 216),
                  const SizedBox(height: 14),
                  GameActionButton(
                    label: 'Закрыть',
                    icon: Icons.check_rounded,
                    variant: GameButtonVariant.primary,
                    expand: true,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompactMobileLayout(BuildContext context) {
    return Column(
      children: <Widget>[
        _buildMobileTopBar(context),
        _buildPlayersHorizontalStrip(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: _buildMobileInlineTicker(
                  context,
                  heatmap: widget.viewModel.investorHeatmapActive,
                  following: widget.viewModel.cameraFollowActive,
                ),
              ),
              const SizedBox(width: 8),
              _buildCameraControlsBar(inlineMode: true),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: _buildTabletopBoardViewport(),
              ),
              Positioned(
                top: 6,
                left: 10,
                right: 10,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    ..._buildCameraFloatingPopovers(),
                    _buildBeginnerHintBanner(),
                  ],
                ),
              ),
              if (widget.viewModel.activeEventCard != null)
                Positioned.fill(
                  child: _buildEventCardOverlay(
                    widget.viewModel.activeEventCard!,
                  ),
                ),
              if (widget.viewModel.phase == TurnPhase.determiningOrder &&
                  widget.viewModel.rollOffState != null)
                Positioned.fill(
                  child: TurnOrderOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase == TurnPhase.auction &&
                  widget.viewModel.auctionState != null)
                Positioned.fill(
                  child: AuctionOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase == TurnPhase.awaitingTradeResponse &&
                  widget.viewModel.activeTradeOffer != null)
                Positioned.fill(
                  child: IncomingTradeOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase ==
                      TurnPhase.resolvingMortgageTransfer &&
                  widget.viewModel.activeMortgageTransfer != null)
                Positioned.fill(
                  child:
                      MortgageTransferOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.awaitingTurnHandoff)
                Positioned.fill(
                  child: TurnHandoffOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase == TurnPhase.gameOver)
                Positioned.fill(child: _buildVictoryOverlay(context)),
              Positioned.fill(
                child: ConsoleBannerOverlay(
                  banner: widget.viewModel.latestBanner,
                ),
              ),
            ],
          ),
        ),
        _buildMobileBottomDock(context),
      ],
    );
  }

  Widget _buildWideLayout(BuildContext context) {
    final selectedIndex = widget.viewModel.selectedTileIndex ??
        widget.viewModel.currentPlayer?.position ??
        0;

    return Row(
      children: <Widget>[
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: _buildTabletopBoardViewport(),
              ),
              Positioned(
                top: 14,
                right: 14,
                child: _buildCameraFloatingControls(),
              ),
              if (widget.viewModel.activeEventCard != null)
                Positioned.fill(
                  child: _buildEventCardOverlay(
                    widget.viewModel.activeEventCard!,
                  ),
                ),
              if (widget.viewModel.phase == TurnPhase.determiningOrder &&
                  widget.viewModel.rollOffState != null)
                Positioned.fill(
                  child: TurnOrderOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase == TurnPhase.auction &&
                  widget.viewModel.auctionState != null)
                Positioned.fill(
                  child: AuctionOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase == TurnPhase.awaitingTradeResponse &&
                  widget.viewModel.activeTradeOffer != null)
                Positioned.fill(
                  child: IncomingTradeOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase ==
                      TurnPhase.resolvingMortgageTransfer &&
                  widget.viewModel.activeMortgageTransfer != null)
                Positioned.fill(
                  child:
                      MortgageTransferOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.awaitingTurnHandoff)
                Positioned.fill(
                  child: TurnHandoffOverlayCard(viewModel: widget.viewModel),
                ),
              if (widget.viewModel.phase == TurnPhase.gameOver)
                Positioned.fill(child: _buildVictoryOverlay(context)),
              Positioned.fill(
                child: ConsoleBannerOverlay(
                  banner: widget.viewModel.latestBanner,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 424,
          decoration: const BoxDecoration(
            color: AppTheme.surfaceCard,
            border: Border(left: BorderSide(color: AppTheme.subtleBorder)),
          ),
          child: Column(
            children: <Widget>[
              _buildDesktopHeader(context),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
                  children: <Widget>[
                    _buildDesktopPlayersList(context),
                    const SizedBox(height: 12),
                    GlassPanel(
                      padding: const EdgeInsets.all(14),
                      borderRadius: 18,
                      child: _buildPrimaryActionPanel(context, compact: false),
                    ),
                    const SizedBox(height: 12),
                    _buildDesktopChronicleCard(context),
                    const SizedBox(height: 12),
                    GlassPanel(
                      padding: const EdgeInsets.all(14),
                      borderRadius: 18,
                      child: TileDetailsContent(
                        viewModel: widget.viewModel,
                        tileIndex: selectedIndex,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileTopBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceCard,
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.location_city_rounded,
              color: AppTheme.goldLight,
              size: 17,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.viewModel.isMultiplayer
                  ? '${widget.viewModel.activeBoardTitle.toUpperCase()} • #${widget.viewModel.roomCode} • Кр. ${widget.viewModel.turnNumber}'
                  : '${widget.viewModel.activeBoardTitle.toUpperCase()} • Круг ${widget.viewModel.turnNumber}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
                letterSpacing: 0.4,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Журнал событий',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.receipt_long_rounded,
              color: AppTheme.goldLight,
              size: 20,
            ),
            onPressed: () => showChronicleSheet(
              context,
              viewModel: widget.viewModel,
            ),
          ),
          IconButton(
            tooltip: 'Правила игры',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.help_outline_rounded,
              color: AppTheme.ivory,
              size: 20,
            ),
            onPressed: () => showRulesGuideSheet(context),
          ),
          if (!widget.viewModel.isMultiplayer ||
              widget.viewModel.isMultiplayerHost)
            IconButton(
              tooltip: 'Подвести итоги',
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.emoji_events_outlined,
                color: AppTheme.amberLight,
                size: 20,
              ),
              onPressed: () => _confirmFinishByNetWorth(context),
            ),
          IconButton(
            tooltip: 'В главное меню',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.home_outlined, size: 20),
            onPressed: _goToMainMenu,
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppTheme.subtleBorder),
            ),
            child: const Icon(
              Icons.location_city_rounded,
              color: AppTheme.goldLight,
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'РУССКИЙ МИЛЛИОНЕР',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                    fontSize: 15,
                  ),
                ),
                Text(
                  widget.viewModel.isMultiplayer
                      ? '${widget.viewModel.activeBoardTitle} • Комната #${widget.viewModel.roomCode} • Круг ${widget.viewModel.turnNumber}'
                      : '${widget.viewModel.activeBoardTitle} • Круг ${widget.viewModel.turnNumber}',
                  style: const TextStyle(
                    color: AppTheme.mutedText,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Журнал событий',
            icon: const Icon(
              Icons.receipt_long_rounded,
              color: AppTheme.goldLight,
            ),
            onPressed: () => showChronicleSheet(
              context,
              viewModel: widget.viewModel,
            ),
          ),
          IconButton(
            tooltip: 'Правила и механики',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => showRulesGuideSheet(context),
          ),
          if (!widget.viewModel.isMultiplayer ||
              widget.viewModel.isMultiplayerHost)
            IconButton(
              tooltip: 'Подвести итоги по капиталу',
              icon: const Icon(
                Icons.emoji_events_outlined,
                color: AppTheme.amberLight,
              ),
              onPressed: () => _confirmFinishByNetWorth(context),
            ),
          IconButton(
            tooltip: 'В главное меню',
            icon: const Icon(Icons.logout_rounded),
            onPressed: _goToMainMenu,
          ),
        ],
      ),
    );
  }

  Widget _buildMobileInlineTicker(
    BuildContext context, {
    required bool heatmap,
    required bool following,
  }) {
    final latest = widget.viewModel.chronicle.isNotEmpty
        ? widget.viewModel.chronicle.first
        : null;
    if (latest == null) {
      return Text(
        heatmap
            ? 'Тепловая карта'
            : (following ? 'Автофокус на фишке' : 'Обзор поля'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppTheme.mutedText,
        ),
      );
    }

    final accent = latest.category.accentColor;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () => showChronicleSheet(
        context,
        viewModel: widget.viewModel,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: <Widget>[
            Icon(latest.category.icon, color: accent, size: 14),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                latest.actorName != null
                    ? '${latest.actorName}: ${latest.title}'
                    : latest.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ivory,
                ),
              ),
            ),
            if (latest.amountBadge != null) ...<Widget>[
              const SizedBox(width: 4),
              Text(
                latest.amountBadge!,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: latest.isPositiveAmount == true
                      ? AppTheme.emeraldLight
                      : AppTheme.dangerLight,
                ),
              ),
            ],
            const SizedBox(width: 2),
            const Icon(
              Icons.chevron_right_rounded,
              size: 14,
              color: AppTheme.mutedText,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayersHorizontalStrip(BuildContext context) {
    final activeId = widget.viewModel.currentPlayer?.id;
    final auctionBidderId = widget.viewModel.phase == TurnPhase.auction
        ? widget.viewModel.activeAuctionBidder?.id
        : null;

    return SizedBox(
      height: 62,
      child: ListView.separated(
        clipBehavior: Clip.none,
        padding: const EdgeInsets.fromLTRB(10, 5, 10, 4),
        scrollDirection: Axis.horizontal,
        itemCount: widget.viewModel.players.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final player = widget.viewModel.players[index];
          final isActive = player.id == activeId;
          final isBidding = player.id == auctionBidderId;
          final ownedCount =
              widget.viewModel.ownedPropertiesOf(player.id).length;
          final reaction = widget.viewModel.activeReactionFor(player.id);

          return Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              InkWell(
                borderRadius: BorderRadius.circular(15),
                onTap: () => showPlayerPortfolioSheet(
                  context,
                  viewModel: widget.viewModel,
                  player: player,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: isActive
                        ? LinearGradient(
                            colors: <Color>[
                              player.color.withValues(alpha: 0.28),
                              AppTheme.surfaceElevated,
                            ],
                          )
                        : null,
                    color: isActive ? null : AppTheme.surfaceCard,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: isBidding
                          ? AppTheme.amberLight
                          : (isActive ? player.color : Colors.white12),
                      width: (isActive || isBidding) ? 1.9 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      CircleAvatar(
                        radius: 13.5,
                        backgroundColor:
                            player.isBankrupt ? Colors.grey : player.color,
                        child: Icon(
                          player.token.icon,
                          size: 15,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (widget.viewModel.phase !=
                                  TurnPhase.determiningOrder) ...<Widget>[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4.5,
                                    vertical: 0.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white10,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    '#${index + 1}',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.goldLight,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                widget.viewModel.isMultiplayer &&
                                        player.id ==
                                            widget.viewModel.localPlayerId
                                    ? '${player.name} (вы)'
                                    : player.name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  decoration: player.isBankrupt
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              if (player.isBot) ...<Widget>[
                                const SizedBox(width: 4),
                                const Text(
                              'ИИ',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 1),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            player.isBankrupt ? 'Банкрот' : '${player.cash} млн',
                            style: TextStyle(
                              fontSize: 11.8,
                              fontWeight: FontWeight.w900,
                              color: player.cash < 0
                                  ? AppTheme.dangerLight
                                  : AppTheme.goldLight,
                            ),
                          ),
                          if (!player.isBankrupt && ownedCount > 0) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 0.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '🏢 $ownedCount',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ivory,
                                ),
                              ),
                            ),
                          ],
                          if (!player.isBankrupt && player.inJail) ...<Widget>[
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.local_police_rounded,
                              size: 12,
                              color: AppTheme.amberLight,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
              if (reaction != null)
                Positioned(
                  top: -12,
                  right: 4,
                  child: IgnorePointer(
                    child: _PlayerReactionBubble(
                      label: reaction.kind.bubbleLabel,
                      accent: player.color,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDesktopPlayersList(BuildContext context) {
    final activeId = widget.viewModel.currentPlayer?.id;
    return Column(
      children: <Widget>[
        for (var idx = 0; idx < widget.viewModel.players.length; idx++)
          Builder(
            builder: (context) {
              final player = widget.viewModel.players[idx];
              final isActive = player.id == activeId;
              final ownedCount =
                  widget.viewModel.ownedPropertiesOf(player.id).length;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  gradient: isActive
                      ? LinearGradient(
                          colors: <Color>[
                            player.color.withValues(alpha: 0.22),
                            AppTheme.surfaceElevated,
                          ],
                        )
                      : null,
                  color: isActive ? null : AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isActive ? player.color : Colors.white12,
                    width: isActive ? 1.8 : 1.0,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                    onTap: () => showPlayerPortfolioSheet(
                      context,
                      viewModel: widget.viewModel,
                      player: player,
                    ),
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor:
                          player.isBankrupt ? Colors.grey : player.color,
                      child: Icon(
                        player.token.icon,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                    title: Row(
                      children: <Widget>[
                        if (widget.viewModel.phase !=
                            TurnPhase.determiningOrder) ...<Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white10,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${idx + 1}-й',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.goldLight,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            widget.viewModel.isMultiplayer &&
                                    player.id == widget.viewModel.localPlayerId
                                ? '${player.name} (вы)'
                                : '${player.name}${player.isBot ? " (ИИ)" : ""}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              decoration: player.isBankrupt
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        if (isActive) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: player.color.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'ХОД',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      'Объектов: $ownedCount'
                      '${player.jailFreeCards > 0 ? " • Юристов: ${player.jailFreeCards}" : ""}'
                      '${player.inJail ? " • В отделе полиции" : ""}',
                      style: const TextStyle(
                        fontSize: 11.8,
                        color: AppTheme.mutedText,
                      ),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          player.isBankrupt ? 'Выбыл' : '${player.cash} млн',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14.5,
                            color: player.cash < 0
                                ? AppTheme.dangerLight
                                : AppTheme.goldLight,
                          ),
                        ),
                        const Text(
                          'Портфель ›',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildBeginnerHintBanner() {
    if (!widget.settingsService.hintsEnabled ||
        widget.viewModel.isSpectator ||
        _reactionWheelOpen) {
      return const SizedBox.shrink();
    }
    final vm = widget.viewModel;
    String? key;
    String? message;
    if (vm.phase == TurnPhase.determiningOrder && vm.canControlCurrentTurn) {
      key = 'order';
      message =
          'Совет: бросьте кубики (или нажмите Пробел), чтобы определить очерёдность ходов.';
    } else if (vm.phase == TurnPhase.awaitingBuyDecision &&
        vm.canControlCurrentTurn) {
      key = 'buy';
      message =
          'Совет: отказ от покупки запускает аукцион (клавиша A), покупка — B.';
    } else if (vm.phase == TurnPhase.auction) {
      key = 'auction';
      message =
          'Совет: на аукционе можно поднять ставку (+10/+50/+100 млн) или спасовать.';
    } else if (vm.phase == TurnPhase.resolvingDebt && vm.canControlCurrentTurn) {
      key = 'debt';
      message =
          'Совет: заложите участок (50% цены) или продайте филиалы, чтобы закрыть долг.';
    } else if (vm.phase == TurnPhase.waitingForRoll &&
        vm.turnNumber <= 2 &&
        vm.canControlCurrentTurn) {
      key = 'roll';
      message =
          'Совет: соберите весь цветной квартал для ×2 ренты и строительства филиалов (Пробел — бросок).';
    }
    if (key == null || message == null || _dismissedHints.contains(key)) {
      return const SizedBox.shrink();
    }
    final hintKey = key;
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1.0,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.45)),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Colors.black45,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            const Icon(
              Icons.tips_and_updates_rounded,
              size: 16,
              color: AppTheme.amberLight,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            InkWell(
              onTap: () => setState(() => _dismissedHints.add(hintKey)),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraFloatingControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _buildCameraControlsBar(),
        ..._buildCameraFloatingPopovers(topSpacing: 6),
      ],
    );
  }

  Widget _buildCameraControlsBar({bool inlineMode = false}) {
    final following = widget.viewModel.cameraFollowActive;
    final heatmap = widget.viewModel.investorHeatmapActive;
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: heatmap
              ? AppTheme.amberLight.withValues(alpha: 0.65)
              : AppTheme.subtleBorder,
        ),
        boxShadow: inlineMode
            ? null
            : const <BoxShadow>[
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!widget.viewModel.isSpectator) ...<Widget>[
            IconButton(
              tooltip: 'Быстрые реакции',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                _reactionWheelOpen
                    ? Icons.close_rounded
                    : Icons.emoji_emotions_outlined,
                color: _reactionWheelOpen ? AppTheme.goldLight : AppTheme.ivory,
                size: 19,
              ),
              onPressed: () =>
                  setState(() => _reactionWheelOpen = !_reactionWheelOpen),
            ),
            Container(width: 1, height: 18, color: Colors.white12),
          ],
          IconButton(
            tooltip: heatmap
                ? 'Скрыть тепловую карту инвестора'
                : 'Тепловая карта инвестора',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              heatmap ? Icons.layers_rounded : Icons.layers_outlined,
              color: heatmap ? AppTheme.amberLight : AppTheme.ivory,
              size: 19,
            ),
            onPressed: widget.viewModel.toggleInvestorHeatmap,
          ),
          Container(width: 1, height: 18, color: Colors.white12),
          IconButton(
            tooltip: following ? 'Отключить автофокус' : 'Следить за фишкой',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              following
                  ? Icons.my_location_rounded
                  : Icons.location_searching_rounded,
              color: following ? AppTheme.goldLight : AppTheme.ivory,
              size: 19,
            ),
            onPressed: widget.viewModel.toggleCameraFollow,
          ),
          Container(width: 1, height: 18, color: Colors.white12),
          IconButton(
            tooltip: 'Показать всё поле',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.zoom_out_map_rounded, size: 19),
            onPressed: () {
              if (widget.viewModel.cameraFollowActive) {
                widget.viewModel.toggleCameraFollow();
              }
              _flameGame.resetCameraOverview();
            },
          ),
          if (!inlineMode) ...<Widget>[
            Container(width: 1, height: 18, color: Colors.white12),
            IconButton(
              tooltip: widget.settingsService.tabletop25DEnabled
                  ? 'Плоский вид 2D'
                  : 'Настольный ракурс 2.5D',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.view_in_ar_rounded,
                size: 19,
                color: widget.settingsService.tabletop25DEnabled
                    ? AppTheme.goldLight
                    : AppTheme.ivory,
              ),
              onPressed: () => widget.settingsService.setTabletop25DEnabled(
                !widget.settingsService.tabletop25DEnabled,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTabletopBoardViewport() {
    final tiltEnabled = widget.settingsService.tabletop25DEnabled;
    final boardWidget = GameWidget<BelyMonopolyGame>(game: _flameGame);

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.05),
          radius: 0.95,
          colors: <Color>[
            Color(0xFF162B47),
            Color(0xFF0A1423),
            Color(0xFF050A12),
          ],
          stops: <double>[0.0, 0.58, 1.0],
        ),
      ),
      child: tiltEnabled
          ? Padding(
              padding: const EdgeInsets.all(6),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.00042)
                  ..rotateX(-0.14),
                child: boardWidget,
              ),
            )
          : boardWidget,
    );
  }

  List<Widget> _buildCameraFloatingPopovers({double topSpacing = 0}) {
    final heatmap = widget.viewModel.investorHeatmapActive;
    final items = <Widget>[];
    if (_reactionWheelOpen && !widget.viewModel.isSpectator) {
      if (topSpacing > 0 || items.isNotEmpty) {
        items.add(SizedBox(height: topSpacing > 0 ? topSpacing : 6));
      }
      items.add(
        _ReactionWheelPanel(
          onSelect: (kind) {
            setState(() => _reactionWheelOpen = false);
            widget.viewModel.sendQuickReaction(kind);
          },
        ),
      );
    }
    if (heatmap) {
      items.add(SizedBox(height: items.isNotEmpty ? 6 : topSpacing));
      items.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: AppTheme.surfaceCard.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: AppTheme.amberLight.withValues(alpha: 0.45),
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Colors.black38,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _HeatmapLegendDot(
                color: Color(0xFFEF4444),
                label: 'Опасно',
              ),
              SizedBox(width: 8),
              _HeatmapLegendDot(
                color: Color(0xFFF59E0B),
                label: 'До монополии',
              ),
              SizedBox(width: 8),
              _HeatmapLegendDot(
                color: Color(0xFF10B981),
                label: 'Ваш доход',
              ),
            ],
          ),
        ),
      );
    }
    return items;
  }

  Widget _buildMobileBottomDock(BuildContext context) {
    final selectedIdx = widget.viewModel.selectedTileIndex ??
        widget.viewModel.currentPlayer?.position ??
        0;
    final tile = widget.viewModel.tiles[selectedIdx];
    final prop = widget.viewModel.propertyStateOf(selectedIdx);
    final owner = widget.viewModel.playerById(prop.ownerId);

    String levelBadge = '';
    if (prop.isMortgaged) {
      levelBadge = 'ЗАЛОГ';
    } else if (prop.level == 5) {
      levelBadge = '★ БЦ';
    } else if (prop.level > 0) {
      levelBadge = 'Фил. ×${prop.level}';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceCard,
        border: Border(top: BorderSide(color: AppTheme.subtleBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showTileDetailsSheet(
              context,
              viewModel: widget.viewModel,
              tileIndex: selectedIdx,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 8,
                    height: 22,
                    decoration: BoxDecoration(
                      color: tile.group?.color ?? AppTheme.gold,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            tile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.8,
                            ),
                          ),
                        ),
                        if (levelBadge.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.gold.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              levelBadge,
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.goldLight,
                              ),
                            ),
                          ),
                        ],
                        if (tile.isPurchasable) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            owner == null
                                ? '• ${tile.price} млн'
                                : '• ${owner.name} (${widget.viewModel.calculateRent(selectedIdx)} млн)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.mutedText,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.info_outline_rounded,
                    color: AppTheme.goldLight,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _buildPrimaryActionPanel(context, compact: true),
        ],
      ),
    );
  }

  Widget _buildTurnPhaseStatusStrip(GameViewModel vm, Player actor) {
    final phaseTitle = switch (vm.phase) {
      TurnPhase.waitingForRoll =>
        actor.inJail ? 'В отделе полиции' : 'Ожидание броска',
      TurnPhase.rolling => 'Бросок кубиков...',
      TurnPhase.choosingBusMove => 'Скоростной кубик: Автобус',
      TurnPhase.moving => 'Движение по полю',
      TurnPhase.awaitingBuyDecision => 'Свободный объект',
      TurnPhase.auction => 'Городской аукцион',
      TurnPhase.awaitingTradeResponse => 'Переговоры',
      TurnPhase.resolvingMortgageTransfer => 'Комиссия 10% за залог',
      TurnPhase.showingEventCard => 'Событие города',
      TurnPhase.resolvingDebt => 'Погашение долга',
      TurnPhase.readyToEndTurn => 'Управление активами',
      TurnPhase.determiningOrder => 'Жеребьёвка очерёдности',
      TurnPhase.setup || TurnPhase.gameOver => '',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 5,
            backgroundColor: actor.color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Ход: ${actor.name} • $phaseTitle',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.8,
                fontWeight: FontWeight.w800,
                color: AppTheme.mutedText,
              ),
            ),
          ),
          if (vm.isMultiplayer && vm.turnRemainingSeconds != null) ...<Widget>[
            _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
            const SizedBox(width: 6),
          ],
          if (vm.diceTotal > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: vm.isDoubles
                    ? AppTheme.gold.withValues(alpha: 0.18)
                    : Colors.white10,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '🎲 ${vm.die1}+${vm.die2}=${vm.diceTotal}${vm.isDoubles ? " ДУБЛЬ" : ""}',
                style: TextStyle(
                  fontSize: 10.8,
                  fontWeight: FontWeight.w800,
                  color: vm.isDoubles ? AppTheme.goldLight : AppTheme.ivory,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInactivityCountdownPill(int seconds) {
    final Color accent;
    if (seconds <= 10) {
      accent = AppTheme.dangerLight;
    } else if (seconds <= 20) {
      accent = AppTheme.amberLight;
    } else {
      accent = AppTheme.goldLight;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Text(
        '⏱ $seconds с',
        style: TextStyle(
          fontSize: 10.8,
          fontWeight: FontWeight.w900,
          color: accent,
        ),
      ),
    );
  }

  Widget _buildKickedNoticeOverlay(String message) {
    return Material(
      color: Colors.black87,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: GlassPanel(
              highlighted: true,
              accentColor: AppTheme.dangerLight,
              padding: const EdgeInsets.all(22),
              borderRadius: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppTheme.dangerLight.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.dangerLight.withValues(alpha: 0.55),
                        width: 1.8,
                      ),
                    ),
                    child: const Icon(
                      Icons.timer_off_rounded,
                      color: AppTheme.dangerLight,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Исключение за неактивность',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ivory,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.8,
                      height: 1.4,
                      color: AppTheme.mutedText,
                    ),
                  ),
                  const SizedBox(height: 18),
                  GameActionButton(
                    label: 'Понятно',
                    icon: Icons.check_rounded,
                    variant: GameButtonVariant.primary,
                    expand: true,
                    onPressed: widget.multiplayerService.clearKickedNotice,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrimaryActionPanel(
    BuildContext context, {
    required bool compact,
  }) {
    final vm = widget.viewModel;
    final actor = vm.currentPlayer;
    if (actor == null) return const SizedBox.shrink();

    if (vm.phase == TurnPhase.determiningOrder) {
      final roller = vm.activeRollOffPlayer;
      final myRollOff = vm.canControlRollOffTurn;
      final completed = vm.rollOffState?.isComplete ?? false;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: myRollOff ? AppTheme.gold : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              completed ? Icons.emoji_events_rounded : Icons.casino_rounded,
              size: 18,
              color: completed ? AppTheme.amberLight : AppTheme.goldLight,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                completed
                    ? 'Очерёдность ходов определена!'
                    : (myRollOff
                        ? 'Жеребьёвка: нажмите кнопку броска на экране'
                        : 'Жеребьёвка ходов • бросает ${roller?.name ?? "..."}'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (vm.isMultiplayer && vm.turnRemainingSeconds != null) ...<Widget>[
              const SizedBox(width: 8),
              _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
            ],
          ],
        ),
      );
    }

    if (vm.phase == TurnPhase.auction) {
      final bidder = vm.activeAuctionBidder;
      final myBidTurn = vm.canControlAuctionTurn;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: myBidTurn ? AppTheme.amberLight : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.gavel_rounded,
              size: 18,
              color: myBidTurn ? AppTheme.amberLight : AppTheme.goldLight,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                myBidTurn
                    ? 'Аукцион: ваша очередь сделать ставку на экране!'
                    : 'Городской аукцион • слово за ${bidder?.name ?? "..."}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (vm.isMultiplayer && vm.turnRemainingSeconds != null) ...<Widget>[
              const SizedBox(width: 8),
              _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
            ],
          ],
        ),
      );
    }

    if (vm.phase == TurnPhase.awaitingTradeResponse) {
      final myResponse = vm.canRespondToActiveTrade;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: myResponse ? AppTheme.emeraldLight : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.handshake_rounded,
              size: 18,
              color: myResponse ? AppTheme.emeraldLight : AppTheme.goldLight,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                myResponse
                    ? 'Вам предложена сделка — выберите решение на экране'
                    : 'Переговоры по сделке...',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (vm.isMultiplayer && vm.turnRemainingSeconds != null) ...<Widget>[
              const SizedBox(width: 8),
              _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
            ],
          ],
        ),
      );
    }

    if (vm.phase == TurnPhase.resolvingMortgageTransfer) {
      final myChoice = vm.canControlMortgageTransfer;
      final ownerName = vm.activeMortgageTransferPlayer?.name ?? '...';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: myChoice ? AppTheme.amberLight : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.account_balance_rounded,
              size: 18,
              color: myChoice ? AppTheme.amberLight : AppTheme.goldLight,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                myChoice
                    ? 'Передача залога: выберите выкуп или комиссию 10% на экране'
                    : 'Передача залога • выбирает $ownerName',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (vm.isMultiplayer && vm.turnRemainingSeconds != null) ...<Widget>[
              const SizedBox(width: 8),
              _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
            ],
          ],
        ),
      );
    }

    if (!vm.canControlCurrentTurn) {
      final statusLabel = actor.isBot
          ? 'Ходит ${actor.name} (ИИ)...'
          : 'Ходит ${actor.name} (онлайн)...';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                statusLabel,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (vm.isMultiplayer && vm.turnRemainingSeconds != null) ...<Widget>[
              const SizedBox(width: 10),
              _buildInactivityCountdownPill(vm.turnRemainingSeconds!),
            ],
          ],
        ),
      );
    }

    final ownedCount = vm.ownedPropertiesOf(actor.id).length;

    if (vm.awaitingTurnHandoff) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _buildTurnPhaseStatusStrip(vm, actor),
          GameActionButton(
            label: 'Ход: ${actor.name} — нажмите, когда готовы',
            icon: Icons.swap_horiz_rounded,
            variant: GameButtonVariant.amber,
            expand: true,
            onPressed: vm.confirmTurnHandoff,
          ),
        ],
      );
    }

    switch (vm.phase) {
      case TurnPhase.waitingForRoll:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _buildTurnPhaseStatusStrip(vm, actor),
            if (actor.inJail && (actor.cash >= 50 || actor.jailFreeCards > 0))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: <Widget>[
                    if (actor.cash >= 50)
                      Expanded(
                        child: GameActionButton(
                          label: 'Штраф 50 млн',
                          icon: Icons.payments_outlined,
                          variant: GameButtonVariant.secondary,
                          compact: true,
                          onPressed: vm.payJailFine,
                        ),
                      ),
                    if (actor.cash >= 50 && actor.jailFreeCards > 0)
                      const SizedBox(width: 8),
                    if (actor.jailFreeCards > 0)
                      Expanded(
                        child: GameActionButton(
                          label: 'Помощь юриста',
                          icon: Icons.gavel_rounded,
                          variant: GameButtonVariant.amber,
                          compact: true,
                          onPressed: vm.useJailFreeCard,
                        ),
                      ),
                  ],
                ),
              ),
            GameActionButton(
              label: actor.inJail
                  ? 'Бросить на дубль'
                  : 'Бросить кубики (${actor.name})',
              icon: Icons.casino_rounded,
              variant: GameButtonVariant.primary,
              expand: true,
              onPressed: vm.rollDiceAndMove,
            ),
            const SizedBox(height: 7),
            Row(
              children: <Widget>[
                if (vm.canInitiateTrade) ...<Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'Сделка',
                      icon: Icons.handshake_rounded,
                      variant: GameButtonVariant.secondary,
                      compact: true,
                      onPressed: () => showTradeBuilderSheet(
                        context,
                        viewModel: vm,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (actor.actionCards.isNotEmpty) ...<Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'Карты',
                      icon: Icons.style_rounded,
                      badgeText: '${actor.actionCards.length}',
                      variant: GameButtonVariant.amber,
                      compact: true,
                      onPressed: () => _showActionCardsSheet(context, vm, actor),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: GameActionButton(
                    label: 'Мои активы',
                    icon: Icons.apartment_rounded,
                    badgeText: '$ownedCount',
                    variant: GameButtonVariant.secondary,
                    compact: true,
                    onPressed: () => showPlayerPortfolioSheet(
                      context,
                      viewModel: vm,
                      player: actor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );

      case TurnPhase.choosingBusMove:
        final options = <int>{vm.die1, vm.die2, vm.diceTotal}.toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _buildTurnPhaseStatusStrip(vm, actor),
            const Text(
              'Грань «Автобус»: выберите количество клеток',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                for (var i = 0; i < options.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: GameActionButton(
                      label: '${options[i]} кл.',
                      icon: Icons.directions_bus_rounded,
                      variant: options[i] == vm.diceTotal
                          ? GameButtonVariant.primary
                          : GameButtonVariant.secondary,
                      compact: true,
                      onPressed: () => vm.chooseBusMove(options[i]),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );

      case TurnPhase.rolling:
      case TurnPhase.moving:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            vm.phase == TurnPhase.rolling
                ? 'Бросаем кубики...'
                : 'Переход по полю (${vm.die1} + ${vm.die2}${vm.speedDieFace != null ? ' • ${vm.speedDieFace!.label}' : ''})...',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTheme.goldLight,
            ),
          ),
        );

      case TurnPhase.awaitingBuyDecision:
        final tile = vm.tiles[actor.position];
        final canAfford = actor.cash >= tile.price;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Ваш баланс: ${actor.cash} млн',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.goldLight,
                    ),
                  ),
                  Text(
                    canAfford
                        ? 'Останется: ${actor.cash - tile.price} млн'
                        : 'Не хватает ${tile.price - actor.cash} млн',
                    style: TextStyle(
                      fontSize: 11.8,
                      fontWeight: FontWeight.w700,
                      color:
                          canAfford ? AppTheme.mutedText : AppTheme.dangerLight,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: GameActionButton(
                    label: canAfford
                        ? 'Купить за ${tile.price} млн'
                        : 'Недостаточно (${tile.price} млн)',
                    icon: Icons.shopping_bag_rounded,
                    variant: GameButtonVariant.emerald,
                    onPressed: canAfford ? vm.buyCurrentProperty : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: GameActionButton(
                    label: 'Аукцион',
                    icon: Icons.gavel_rounded,
                    variant: GameButtonVariant.amber,
                    onPressed: vm.skipBuyingProperty,
                  ),
                ),
              ],
            ),
          ],
        );

      case TurnPhase.showingEventCard:
        return GameActionButton(
          label: 'Принять карточку',
          icon: Icons.check_circle_outline_rounded,
          variant: GameButtonVariant.primary,
          expand: true,
          onPressed: vm.resolveActiveEventCard,
        );

      case TurnPhase.resolvingDebt:
        final canRecover = vm.calculateMaxLiquidatableCash(actor.id) >= 0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0x26EF4444),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.danger.withValues(alpha: 0.5)),
              ),
              child: Text(
                'Задолженность: ${-actor.cash} млн • Заложите объекты или продайте филиалы',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.dangerLight,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                if (canRecover) ...<Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'Авто-погашение',
                      icon: Icons.auto_fix_high_rounded,
                      variant: GameButtonVariant.emerald,
                      compact: true,
                      onPressed: vm.autoLiquidateToCoverDebt,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: GameActionButton(
                    label: 'Активы',
                    icon: Icons.apartment_rounded,
                    variant: GameButtonVariant.secondary,
                    compact: true,
                    onPressed: () => showPlayerPortfolioSheet(
                      context,
                      viewModel: vm,
                      player: actor,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: GameActionButton(
                    label: 'Банкротство',
                    icon: Icons.flag_rounded,
                    variant: GameButtonVariant.danger,
                    compact: true,
                    onPressed: vm.declareBankruptcy,
                  ),
                ),
              ],
            ),
          ],
        );

      case TurnPhase.readyToEndTurn:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _buildTurnPhaseStatusStrip(vm, actor),
            GameActionButton(
              label: 'Завершить ход',
              icon: Icons.check_circle_outline_rounded,
              variant: GameButtonVariant.primary,
              expand: true,
              onPressed: vm.endTurn,
            ),
            const SizedBox(height: 7),
            Row(
              children: <Widget>[
                if (vm.canInitiateTrade) ...<Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: compact ? 'Обмен' : 'Сделка',
                      icon: Icons.handshake_rounded,
                      variant: GameButtonVariant.secondary,
                      compact: true,
                      onPressed: () => showTradeBuilderSheet(
                        context,
                        viewModel: vm,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (actor.actionCards.isNotEmpty) ...<Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'Карты',
                      icon: Icons.style_rounded,
                      badgeText: '${actor.actionCards.length}',
                      variant: GameButtonVariant.amber,
                      compact: true,
                      onPressed: () => _showActionCardsSheet(context, vm, actor),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: GameActionButton(
                    label: 'Филиалы',
                    icon: Icons.apartment_rounded,
                    badgeText: '$ownedCount',
                    variant: GameButtonVariant.secondary,
                    compact: true,
                    onPressed: () => showPlayerPortfolioSheet(
                      context,
                      viewModel: vm,
                      player: actor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );

      case TurnPhase.determiningOrder:
      case TurnPhase.auction:
      case TurnPhase.awaitingTradeResponse:
      case TurnPhase.resolvingMortgageTransfer:
      case TurnPhase.setup:
      case TurnPhase.gameOver:
        return const SizedBox.shrink();
    }
  }

  void _showActionCardsSheet(
    BuildContext context,
    GameViewModel vm,
    Player actor,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(Icons.style_rounded, color: AppTheme.amberLight),
                    SizedBox(width: 8),
                    Text(
                      'Карты действий (Switch)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Одноразовые тактические карты. Можно разыграть в свой ход до броска или перед его завершением.',
                  style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                ),
                const SizedBox(height: 12),
                for (final card in actor.actionCards)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        vm.playActionCard(card);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: card.accentColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            CircleAvatar(
                              radius: 18,
                              backgroundColor:
                                  card.accentColor.withValues(alpha: 0.2),
                              child: Icon(
                                card.icon,
                                color: card.accentColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    card.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    card.description,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.play_arrow_rounded,
                              color: AppTheme.goldLight,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEventCardOverlay(EventCard card) {
    final isChance = card.deck == DeckType.chance;
    final accent =
        isChance ? const Color(0xFF38BDF8) : const Color(0xFF2DD4BF);

    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: TweenAnimationBuilder<double>(
          key: ValueKey<String>('event_card_${card.id}'),
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          builder: (context, t, child) {
            final clamped = t.clamp(0.0, 1.0);
            final tiltY = (1.0 - clamped) * (math.pi * 0.42);
            final scale = 0.86 + 0.14 * t;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(tiltY)
                ..scaleByDouble(scale, scale, 1.0, 1.0),
              child: Opacity(opacity: clamped, child: child),
            );
          },
          child: GlassPanel(
          highlighted: true,
          accentColor: accent,
          padding: const EdgeInsets.all(22),
          borderRadius: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      isChance
                          ? Icons.newspaper_rounded
                          : Icons.account_balance_rounded,
                      size: 16,
                      color: accent,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      widget.viewModel.deckTitleFor(card.deck).toUpperCase(),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                card.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                card.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 14.5,
                  height: 1.4,
                ),
              ),
              if (widget.viewModel.canControlCurrentTurn) ...<Widget>[
                const SizedBox(height: 20),
                GameActionButton(
                  label: 'Продолжить',
                  icon: Icons.arrow_forward_rounded,
                  variant: GameButtonVariant.primary,
                  expand: true,
                  onPressed: widget.viewModel.resolveActiveEventCard,
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildVictoryOverlay(BuildContext context) {
    final customBoard = widget.viewModel.customBoard;
    final canSaveBoard = customBoard != null &&
        _customBoardService.boardById(customBoard.id) == null;
    return VictoryAnalyticsOverlay(
      viewModel: widget.viewModel,
      onReturnToMainMenu: _goToMainMenu,
      onSaveCustomBoard: canSaveBoard
          ? () => _customBoardService.saveBoard(customBoard)
          : null,
    );
  }

  Widget _buildDesktopChronicleCard(BuildContext context) {
    final count = widget.viewModel.chronicle.length;
    return GlassPanel(
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      child: GameActionButton(
        label: count > 0
            ? 'Открыть журнал событий ($count)'
            : 'Открыть журнал событий',
        icon: Icons.receipt_long_rounded,
        variant: GameButtonVariant.secondary,
        compact: true,
        expand: true,
        onPressed: () => showChronicleSheet(
          context,
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  void _confirmFinishByNetWorth(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.subtleBorder),
        ),
        title: const Text(
          'Подвести итоги партии?',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: const Text(
          'Победителем будет объявлен участник с наибольшим совокупным капиталом (наличные + стоимость всех объектов и филиалов в городе Белый).',
          style: TextStyle(color: AppTheme.mutedText, height: 1.38),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Продолжить игру'),
          ),
          GameActionButton(
            label: 'Подвести итоги',
            icon: Icons.emoji_events_rounded,
            variant: GameButtonVariant.amber,
            compact: true,
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.viewModel.finishMatchByNetWorth();
            },
          ),
        ],
      ),
    );
  }
}

class _HeatmapLegendDot extends StatelessWidget {
  const _HeatmapLegendDot({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: color.withValues(alpha: 0.55),
                blurRadius: 4,
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.2,
            fontWeight: FontWeight.w800,
            color: AppTheme.ivory,
          ),
        ),
      ],
    );
  }
}

class _PlayerReactionBubble extends StatelessWidget {
  const _PlayerReactionBubble({
    required this.label,
    required this.accent,
  });

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.ivory,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent, width: 1.6),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Colors.black45,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ReactionWheelPanel extends StatelessWidget {
  const _ReactionWheelPanel({required this.onSelect});

  final ValueChanged<QuickReactionKind> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 270),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.45)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Colors.black54,
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: <Widget>[
          for (final kind in QuickReactionKind.values)
            Tooltip(
              message: kind.tooltip,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onSelect(kind),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    kind.bubbleLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
