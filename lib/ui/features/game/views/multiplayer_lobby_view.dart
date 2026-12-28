import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/custom_board_service.dart';
import '../../../../data/services/multiplayer_service.dart';
import '../../../../data/services/room_invite_helper.dart';
import '../../../../data/services/settings_service.dart';
import '../../../../data/services/web_platform_bridge.dart';
import '../../../../domain/models/custom_board_map.dart';
import '../../../../domain/models/game_board_map.dart';
import '../../../../domain/models/game_rules_config.dart';
import '../../../../domain/models/multiplayer_models.dart';
import '../../../../domain/models/player.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../../../core/widgets/qr_code_view.dart';
import '../view_models/game_view_model.dart';
import 'board_map_selector.dart';
import 'game_rules_card.dart';
import 'setup_lobby_view.dart';

enum _MultiplayerFlowScreen {
  modeSelect,
  sameDeviceSetup,
  onlineHome,
  onlineSelectCategory,
  onlineSelectBoard,
  onlineConfigurePlayers,
}

class MultiplayerLobbyView extends StatefulWidget {
  const MultiplayerLobbyView({
    super.key,
    required this.viewModel,
    required this.multiplayerService,
    required this.settingsService,
    required this.customBoardService,
    required this.onBackToMainMenu,
    this.onOpenConstructor,
    this.initialRoomCode,
  });

  final GameViewModel viewModel;
  final MultiplayerService multiplayerService;
  final SettingsService settingsService;
  final CustomBoardService customBoardService;
  final VoidCallback onBackToMainMenu;
  final VoidCallback? onOpenConstructor;
  final String? initialRoomCode;

  @override
  State<MultiplayerLobbyView> createState() => _MultiplayerLobbyViewState();
}

class _MultiplayerLobbyViewState extends State<MultiplayerLobbyView> {
  final TextEditingController _codeController = TextEditingController();
  int _initialMaxPlayers = 4;
  bool _createPublicRoom = false;
  BoardCategory _boardCategory = BoardCategory.classic;
  GameBoardId _selectedBoardId = GameBoardId.bely;
  String? _selectedCustomBoardId;
  GameRulesConfig _rulesConfig = const GameRulesConfig();
  late _MultiplayerFlowScreen _flowScreen;

  @override
  void initState() {
    super.initState();
    final hasInvite = widget.initialRoomCode != null &&
        widget.initialRoomCode!.trim().isNotEmpty;
    if (hasInvite) {
      _flowScreen = _MultiplayerFlowScreen.onlineHome;
      _codeController.text = widget.initialRoomCode!.trim();
    } else {
      _flowScreen = _MultiplayerFlowScreen.modeSelect;
    }
  }

  @override
  void dispose() {
    widget.multiplayerService.stopPublicRoomsDiscovery();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateRoom() async {
    final selectedCustom = _boardCategory == BoardCategory.custom
        ? widget.customBoardService.boardById(_selectedCustomBoardId)
        : null;
    final code = await widget.multiplayerService.createRoom(
      hostNickname: widget.settingsService.nickname,
      initialMaxPlayers: _initialMaxPlayers,
      isPublic: _createPublicRoom,
      boardId: _selectedBoardId,
      customBoard: selectedCustom,
    );
    if (code != null &&
        widget.settingsService.preferredToken != TokenKind.car) {
      widget.multiplayerService
          .updateMyToken(widget.settingsService.preferredToken);
    }
  }

  Future<void> _handleJoinRoom() async {
    FocusScope.of(context).unfocus();
    final joined = await widget.multiplayerService.joinRoom(
      code: _codeController.text,
      nickname: widget.settingsService.nickname,
    );
    if (joined) {
      widget.multiplayerService
          .updateMyToken(widget.settingsService.preferredToken);
    }
  }

  Future<void> _handleJoinAsSpectator() async {
    FocusScope.of(context).unfocus();
    await widget.multiplayerService.joinAsSpectator(
      code: _codeController.text,
    );
  }

  Future<void> _handleQuickJoinPublicRoom([PublicRoomListing? room]) async {
    FocusScope.of(context).unfocus();
    final joined = await widget.multiplayerService.quickJoinPublicRoom(
      nickname: widget.settingsService.nickname,
      targetRoom: room,
    );
    if (joined && widget.settingsService.preferredToken != TokenKind.car) {
      widget.multiplayerService
          .updateMyToken(widget.settingsService.preferredToken);
    }
  }

  Future<void> _pasteRoomCodeFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = (data?.text ?? '').trim();
    if (raw.isEmpty) return;

    final parsedUri = Uri.tryParse(raw);
    final fromInviteUrl = parsedUri != null
        ? RoomInviteLinkHelper.extractRoomCodeFromUri(parsedUri)
        : null;
    final digits = fromInviteUrl ?? raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    setState(() {
      _codeController.text =
          digits.length > 6 ? digits.substring(0, 6) : digits;
    });
  }

  Future<void> _shareInviteLink(BuildContext context, String code) async {
    final inviteUrl = RoomInviteLinkHelper.buildInviteUrl(code);
    final boardCity = widget.multiplayerService.boardPreset.cityTitle;
    final shared = await webPlatformBridge.shareInviteLink(
      title: 'Русский Миллионер — комната $code',
      text:
          'Присоединяйся к сетевой партии «Русский Миллионер» ($boardCity)! Код комнаты: $code',
      url: inviteUrl,
    );
    if (!shared) {
      await Clipboard.setData(ClipboardData(text: inviteUrl));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ссылка-приглашение скопирована: $inviteUrl'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _showRoomQrDialog(BuildContext context, String code) {
    final inviteUrl = RoomInviteLinkHelper.buildInviteUrl(code);
    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: GlassPanel(
              highlighted: true,
              accentColor: AppTheme.gold,
              padding: const EdgeInsets.all(20),
              borderRadius: 24,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.qr_code_2_rounded,
                          color: AppTheme.goldLight,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'QR-код приглашения',
                            style: TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Закрыть',
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Комната ${_formatSixDigitCode(code)} • Наведите камеру смартфона, чтобы войти без ввода цифр',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.2,
                        height: 1.3,
                        color: AppTheme.mutedText,
                      ),
                    ),
                    const SizedBox(height: 16),
                    QrCodeView(
                      data: inviteUrl,
                      dimension: 220,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.bgDark.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: SelectableText(
                        inviteUrl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.3,
                          color: AppTheme.goldLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    GameActionButton(
                      label: 'Скопировать ссылку',
                      icon: Icons.link_rounded,
                      variant: GameButtonVariant.primary,
                      expand: true,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: inviteUrl));
                        Navigator.of(dialogCtx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Ссылка-приглашение скопирована'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleBack() async {
    final status = widget.multiplayerService.status;
    if (status == MultiplayerStatus.inLobby ||
        status == MultiplayerStatus.connecting) {
      await widget.multiplayerService.leaveRoom();
      _flowScreen = _MultiplayerFlowScreen.onlineHome;
      widget.multiplayerService.startPublicRoomsDiscovery();
      if (mounted) setState(() {});
      return;
    }
    widget.multiplayerService.clearError();
    switch (_flowScreen) {
      case _MultiplayerFlowScreen.modeSelect:
        widget.onBackToMainMenu();
      case _MultiplayerFlowScreen.sameDeviceSetup:
        setState(() => _flowScreen = _MultiplayerFlowScreen.modeSelect);
      case _MultiplayerFlowScreen.onlineHome:
        widget.multiplayerService.stopPublicRoomsDiscovery();
        setState(() => _flowScreen = _MultiplayerFlowScreen.modeSelect);
      case _MultiplayerFlowScreen.onlineSelectCategory:
        setState(() => _flowScreen = _MultiplayerFlowScreen.onlineHome);
      case _MultiplayerFlowScreen.onlineSelectBoard:
        setState(
          () => _flowScreen = _MultiplayerFlowScreen.onlineSelectCategory,
        );
      case _MultiplayerFlowScreen.onlineConfigurePlayers:
        setState(() => _flowScreen = _MultiplayerFlowScreen.onlineSelectBoard);
    }
  }

  String get _activeOnlineBoardTitle {
    if (_boardCategory == BoardCategory.custom) {
      final custom =
          widget.customBoardService.boardById(_selectedCustomBoardId);
      if (custom != null) return custom.cityTitle;
    }
    return GameBoardPreset.byId(_selectedBoardId).cityTitle;
  }

  void _selectOnlineCategory(BoardCategory category) {
    setState(() {
      _boardCategory = category;
      if (category == BoardCategory.custom) {
        final boards = widget.customBoardService.boards;
        if (boards.isNotEmpty &&
            widget.customBoardService.boardById(_selectedCustomBoardId) ==
                null) {
          _selectedCustomBoardId = boards.first.id;
        }
      }
      _flowScreen = _MultiplayerFlowScreen.onlineSelectBoard;
    });
  }

  void _openOnlineHome() {
    setState(() => _flowScreen = _MultiplayerFlowScreen.onlineHome);
    if (widget.multiplayerService.status == MultiplayerStatus.idle) {
      widget.multiplayerService.startPublicRoomsDiscovery();
    }
  }

  String _formatSixDigitCode(String code) {
    if (code.length == 6) {
      return '${code.substring(0, 3)} ${code.substring(3)}';
    }
    return code;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.multiplayerService,
        widget.settingsService,
        widget.customBoardService,
      ]),
      builder: (context, _) {
        final mp = widget.multiplayerService;
        final inActiveRoomFlow = mp.status == MultiplayerStatus.connecting ||
            mp.status == MultiplayerStatus.inLobby;

        if (!inActiveRoomFlow &&
            _flowScreen == _MultiplayerFlowScreen.sameDeviceSetup) {
          return SetupLobbyView(
            viewModel: widget.viewModel,
            settingsService: widget.settingsService,
            customBoardService: widget.customBoardService,
            mode: LocalGameFormat.sameDevice,
            stepOneBackLabel: 'Сетевая игра',
            onOpenConstructor: widget.onOpenConstructor,
            onBackToMainMenu: () => setState(
              () => _flowScreen = _MultiplayerFlowScreen.modeSelect,
            ),
          );
        }

        final String backLabel;
        if (mp.status == MultiplayerStatus.inLobby) {
          backLabel = 'Покинуть комнату';
        } else if (mp.status == MultiplayerStatus.connecting) {
          backLabel = 'Отмена';
        } else {
          backLabel = switch (_flowScreen) {
            _MultiplayerFlowScreen.modeSelect => 'Главное меню',
            _MultiplayerFlowScreen.sameDeviceSetup => 'Сетевая игра',
            _MultiplayerFlowScreen.onlineHome => 'Сетевая игра',
            _MultiplayerFlowScreen.onlineSelectCategory => 'Через Интернет',
            _MultiplayerFlowScreen.onlineSelectBoard => 'Категория полей',
            _MultiplayerFlowScreen.onlineConfigurePlayers => 'Выбор поля',
          };
        }

        return Scaffold(
          body: Container(
            decoration: AppTheme.screenBackdropDecoration,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                    children: <Widget>[
                      SubScreenHeaderBar(
                        backLabel: backLabel,
                        onBack: _handleBack,
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                widget.settingsService.preferredToken.icon,
                                size: 15,
                                color: AppTheme.goldLight,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.settingsService.nickname,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (mp.status == MultiplayerStatus.connecting)
                        _buildConnectingCard(mp)
                      else if (mp.status == MultiplayerStatus.inLobby)
                        _buildActiveRoomLobby(context, mp)
                      else if (_flowScreen == _MultiplayerFlowScreen.modeSelect)
                        _buildMultiplayerModeSelect()
                      else if (_flowScreen ==
                          _MultiplayerFlowScreen.onlineSelectCategory)
                        _buildOnlineSelectCategoryStep()
                      else if (_flowScreen ==
                          _MultiplayerFlowScreen.onlineSelectBoard)
                        _buildOnlineSelectBoardStep()
                      else if (_flowScreen ==
                          _MultiplayerFlowScreen.onlineConfigurePlayers)
                        _buildOnlineConfigurePlayersStep()
                      else
                        _buildCreateOrJoinSelection(context, mp),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildConnectingCard(MultiplayerService mp) {
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      child: Column(
        children: <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: 18),
          Text(
            mp.isHost
                ? 'Создание сетевой комнаты...'
                : (mp.isSpectator
                    ? 'Подключение экрана зрителя (ТВ) к комнате ${mp.roomCode ?? ""}...'
                    : 'Подключение к комнате ${mp.roomCode ?? ""}...'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Устанавливаем защищённый канал связи (порт 443 + резервные узлы)',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiplayerModeSelect() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Row(
          children: <Widget>[
            CircleAvatar(
              radius: 24,
              backgroundColor: Color(0x242DD4BF),
              child: Icon(
                Icons.groups_rounded,
                color: Color(0xFF2DD4BF),
                size: 27,
              ),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'СЕТЕВАЯ ИГРА',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.1,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Выберите способ игры с друзьями и ИИ (2–6 участников)',
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 12.8),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        GlassPanel(
          padding: const EdgeInsets.all(16),
          borderRadius: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MenuModeCardButton(
                title: 'На одном устройстве',
                subtitle:
                    'Игроки и/или боты ходят по очереди с одного экрана',
                icon: Icons.devices_rounded,
                accentColor: AppTheme.gold,
                badgeText: 'ЛОКАЛЬНО',
                isPrimaryHero: true,
                onPressed: () => setState(
                  () => _flowScreen = _MultiplayerFlowScreen.sameDeviceSetup,
                ),
              ),
              const SizedBox(height: 12),
              MenuModeCardButton(
                title: 'Через Интернет',
                subtitle:
                    'Онлайн-комната по 6-значному коду, QR или открытые комнаты',
                icon: Icons.public_rounded,
                accentColor: const Color(0xFF2DD4BF),
                badgeText: 'ОНЛАЙН',
                onPressed: _openOnlineHome,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOnlineSelectCategoryStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Row(
          children: <Widget>[
            CircleAvatar(
              radius: 24,
              backgroundColor: Color(0x2638BDF8),
              child: Icon(
                Icons.category_rounded,
                size: 27,
                color: AppTheme.goldLight,
              ),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Выбор типа поля',
                    style: TextStyle(
                      fontSize: 20.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ivory,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Классические города или собственные поля из Конструктора',
                    style: TextStyle(
                      color: AppTheme.mutedText,
                      fontSize: 12.8,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GlassPanel(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              BoardCategorySelector(
                customBoardsCount: widget.customBoardService.boards.length,
                onSelectClassic: () =>
                    _selectOnlineCategory(BoardCategory.classic),
                onSelectCustom: () =>
                    _selectOnlineCategory(BoardCategory.custom),
              ),
              const SizedBox(height: 16),
              GameActionButton(
                label: 'Назад',
                icon: Icons.arrow_back_rounded,
                variant: GameButtonVariant.secondary,
                expand: true,
                onPressed: () => setState(
                  () => _flowScreen = _MultiplayerFlowScreen.onlineHome,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOnlineSelectBoardStep() {
    final isCustom = _boardCategory == BoardCategory.custom;
    final customBoards = widget.customBoardService.boards;
    final canProceed = !isCustom ||
        widget.customBoardService.boardById(_selectedCustomBoardId) != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const CircleAvatar(
              radius: 24,
              backgroundColor: Color(0x2638BDF8),
              child: Icon(
                Icons.map_rounded,
                size: 27,
                color: AppTheme.goldLight,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Выбор игрового поля',
                    style: TextStyle(
                      fontSize: 20.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ivory,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isCustom
                        ? 'Шаг 1 из 2 • Выберите пользовательское поле'
                        : 'Шаг 1 из 2 • Выберите город для онлайн-комнаты',
                    style: const TextStyle(
                      color: AppTheme.mutedText,
                      fontSize: 12.8,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GlassPanel(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                isCustom ? 'Пользовательские поля' : 'Доступные города',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.goldLight,
                ),
              ),
              const SizedBox(height: 10),
              if (isCustom)
                CustomBoardListSelector(
                  boards: customBoards,
                  selectedCustomBoardId: _selectedCustomBoardId,
                  onBoardSelected: (b) =>
                      setState(() => _selectedCustomBoardId = b.id),
                  onOpenConstructor: widget.onOpenConstructor,
                )
              else
                BoardMapSelector(
                  selectedBoardId: _selectedBoardId,
                  expanded: true,
                  onBoardSelected: (id) =>
                      setState(() => _selectedBoardId = id),
                ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'Назад',
                      icon: Icons.arrow_back_rounded,
                      variant: GameButtonVariant.secondary,
                      expand: true,
                      onPressed: () => setState(
                        () => _flowScreen =
                            _MultiplayerFlowScreen.onlineSelectCategory,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: GameActionButton(
                      label: 'Далее',
                      icon: Icons.arrow_forward_rounded,
                      variant: GameButtonVariant.primary,
                      expand: true,
                      onPressed: canProceed
                          ? () => setState(
                                () => _flowScreen =
                                    _MultiplayerFlowScreen.onlineConfigurePlayers,
                              )
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOnlineConfigurePlayersStep() {
    final selectedBoard = GameBoardPreset.byId(_selectedBoardId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const CircleAvatar(
              radius: 24,
              backgroundColor: Color(0x2638BDF8),
              child: Icon(
                Icons.groups_rounded,
                size: 27,
                color: AppTheme.goldLight,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Настройка количества игроков',
                    style: TextStyle(
                      fontSize: 20.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ivory,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Шаг 2 из 2 • Поле: $_activeOnlineBoardTitle',
                    style: const TextStyle(
                      color: AppTheme.mutedText,
                      fontSize: 12.8,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GlassPanel(
          highlighted: true,
          accentColor: AppTheme.gold,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.gold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _boardCategory == BoardCategory.custom
                          ? Icons.design_services_rounded
                          : selectedBoard.icon,
                      size: 18,
                      color: AppTheme.goldLight,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Игровое поле: $_activeOnlineBoardTitle',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ivory,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => setState(
                        () => _flowScreen =
                            _MultiplayerFlowScreen.onlineSelectBoard,
                      ),
                      child: const Text(
                        'Сменить',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  const Text(
                    'Макс. игроков:',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const <ButtonSegment<int>>[
                        ButtonSegment<int>(value: 2, label: Text('2')),
                        ButtonSegment<int>(value: 3, label: Text('3')),
                        ButtonSegment<int>(value: 4, label: Text('4')),
                        ButtonSegment<int>(value: 5, label: Text('5')),
                        ButtonSegment<int>(value: 6, label: Text('6')),
                      ],
                      selected: <int>{_initialMaxPlayers},
                      onSelectionChanged: (sel) {
                        setState(() => _initialMaxPlayers = sel.first);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    setState(() => _createPublicRoom = !_createPublicRoom),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: _createPublicRoom
                        ? AppTheme.emeraldLight.withValues(alpha: 0.14)
                        : AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _createPublicRoom
                          ? AppTheme.emeraldLight.withValues(alpha: 0.55)
                          : Colors.white12,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _createPublicRoom,
                          activeColor: AppTheme.emeraldLight,
                          onChanged: (val) => setState(
                            () => _createPublicRoom = val ?? false,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Открытая комната',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ivory,
                              ),
                            ),
                            Text(
                              'Показывать в списке открытых комнат для быстрой игры',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'Назад',
                      icon: Icons.arrow_back_rounded,
                      variant: GameButtonVariant.secondary,
                      expand: true,
                      onPressed: () => setState(
                        () => _flowScreen =
                            _MultiplayerFlowScreen.onlineSelectBoard,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: GameActionButton(
                      label: 'Создать игру',
                      icon: Icons.meeting_room_rounded,
                      variant: GameButtonVariant.primary,
                      expand: true,
                      onPressed: _handleCreateRoom,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCreateOrJoinSelection(
    BuildContext context,
    MultiplayerService mp,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Row(
          children: <Widget>[
            CircleAvatar(
              radius: 24,
              backgroundColor: Color(0x242DD4BF),
              child: Icon(
                Icons.public_rounded,
                color: Color(0xFF2DD4BF),
                size: 27,
              ),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'ЧЕРЕЗ ИНТЕРНЕТ',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.1,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Создайте комнату или подключитесь по 6-значному коду',
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 12.8),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (mp.errorMessage != null) ...<Widget>[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x2EE53935),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.dangerLight),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppTheme.dangerLight,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    mp.errorMessage!,
                    style: const TextStyle(
                      color: Color(0xFFFECACA),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: mp.clearError,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        GlassPanel(
          highlighted: true,
          accentColor: AppTheme.gold,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Row(
                children: <Widget>[
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppTheme.goldLight,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Создать новую комнату',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Выберите игровое поле, число участников (2–6) и получите 6-значный код для друзей и ИИ-ботов.',
                style: TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 12.8,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              GameActionButton(
                label: 'Создать игру',
                icon: Icons.arrow_forward_rounded,
                variant: GameButtonVariant.primary,
                expand: true,
                onPressed: () => setState(
                  () => _flowScreen =
                      _MultiplayerFlowScreen.onlineSelectCategory,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassPanel(
          accentColor: const Color(0xFF2DD4BF),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Row(
                children: <Widget>[
                  Icon(Icons.login_rounded, color: Color(0xFF2DD4BF)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Войти по коду друга',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Введите 6 цифр кода комнаты, который сообщил ведущий:',
                style: TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 12.8,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                onSubmitted: (_) => _handleJoinRoom(),
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 8,
                  color: AppTheme.goldLight,
                ),
                decoration: InputDecoration(
                  hintText: '000000',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.2),
                    letterSpacing: 8,
                  ),
                  counterText: '',
                  suffixIcon: IconButton(
                    tooltip: 'Вставить код из буфера',
                    onPressed: _pasteRoomCodeFromClipboard,
                    icon: const Icon(
                      Icons.content_paste_rounded,
                      color: AppTheme.goldLight,
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GameActionButton(
                label: 'Присоединиться к комнате',
                icon: Icons.group_add_rounded,
                variant: GameButtonVariant.secondary,
                expand: true,
                onPressed: _handleJoinRoom,
              ),
              const SizedBox(height: 8),
              GameActionButton(
                label: 'Игровой стол / ТВ (режим зрителя)',
                icon: Icons.tv_rounded,
                variant: GameButtonVariant.amber,
                compact: true,
                expand: true,
                onPressed: _handleJoinAsSpectator,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildPublicRoomsDirectoryPanel(mp),
      ],
    );
  }

  Widget _buildPublicRoomsDirectoryPanel(MultiplayerService mp) {
    final openRooms = mp.publicRooms;
    return GlassPanel(
      accentColor: AppTheme.emeraldLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.travel_explore_rounded,
                color: AppTheme.emeraldLight,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Открытые комнаты (${openRooms.length})',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Обновить список комнат',
                onPressed: mp.refreshPublicRooms,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppTheme.goldLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Быстрый вход в публичные партии других игроков в один клик:',
            style: TextStyle(
              color: AppTheme.mutedText,
              fontSize: 12.4,
            ),
          ),
          const SizedBox(height: 10),
          if (openRooms.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: Colors.white10),
              ),
              child: const Text(
                'Сейчас нет открытых комнат в ожидании игроков. Включите галочку «Открытая комната» выше, чтобы пригласить всех желающих!',
                style: TextStyle(
                  fontSize: 12.2,
                  height: 1.35,
                  color: AppTheme.mutedText,
                ),
              ),
            )
          else ...<Widget>[
            GameActionButton(
              label: 'Быстрая игра онлайн',
              icon: Icons.bolt_rounded,
              variant: GameButtonVariant.emerald,
              expand: true,
              onPressed: () => _handleQuickJoinPublicRoom(),
            ),
            const SizedBox(height: 10),
            for (final room in openRooms)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.emeraldLight.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppTheme.emeraldLight.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.meeting_room_rounded,
                        color: AppTheme.emeraldLight,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Ведущий: ${room.hostName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            'Комната #${room.roomCode} • ${GameBoardPreset.byId(room.boardId).cityTitle} • Игроков: ${room.currentPlayers}/${room.maxPlayers}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GameActionButton(
                      label: 'Войти',
                      icon: Icons.login_rounded,
                      variant: GameButtonVariant.primary,
                      compact: true,
                      onPressed: () => _handleQuickJoinPublicRoom(room),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveRoomLobby(
    BuildContext context,
    MultiplayerService mp,
  ) {
    final code = mp.roomCode ?? '------';
    final emptySlotsCount = (mp.maxPlayers - mp.slots.length).clamp(0, 6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GlassPanel(
          highlighted: true,
          accentColor: AppTheme.gold,
          child: Column(
            children: <Widget>[
              if (mp.isSpectator) ...<Widget>[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.amberLight.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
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
                      SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'РЕЖИМ ИГРОВОГО СТОЛА (ТВ / ЗРИТЕЛЬ)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                            color: AppTheme.amberLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Text(
                'КОД КОМНАТЫ ДЛЯ ПОДКЛЮЧЕНИЯ',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                  color: AppTheme.goldLight,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: SelectableText(
                  _formatSixDigitCode(code),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4.5,
                    color: AppTheme.ivory,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GameActionButton(
                label: 'Поделиться ссылкой',
                icon: Icons.share_rounded,
                variant: GameButtonVariant.primary,
                expand: true,
                onPressed: () => _shareInviteLink(context, code),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: GameActionButton(
                      label: 'QR-код',
                      icon: Icons.qr_code_2_rounded,
                      variant: GameButtonVariant.amber,
                      compact: true,
                      onPressed: () => _showRoomQrDialog(context, code),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GameActionButton(
                      label: 'Копировать код',
                      icon: Icons.copy_rounded,
                      variant: GameButtonVariant.secondary,
                      compact: true,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: code));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Код комнаты $code скопирован'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildConnectionStatusBadge(mp),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.gold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      mp.boardPreset.icon,
                      size: 14,
                      color: AppTheme.goldLight,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Игровое поле: ${mp.activeBoardTitle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ivory,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (mp.spectatorCount > 0) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  '📺 Подключено экранов зрителей (ТВ): ${mp.spectatorCount}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.amberLight,
                  ),
                ),
              ],
              if (mp.isHost) ...<Widget>[
                const SizedBox(height: 8),
                const Text(
                  'Держите вкладку открытой, пока гости подключаются по коду',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.mutedText,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (mp.isHost) ...<Widget>[
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Управление комнатой (ведущий)',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    const Text(
                      'Мест за столом:',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(value: 2, label: Text('2')),
                          ButtonSegment<int>(value: 3, label: Text('3')),
                          ButtonSegment<int>(value: 4, label: Text('4')),
                          ButtonSegment<int>(value: 5, label: Text('5')),
                          ButtonSegment<int>(value: 6, label: Text('6')),
                        ],
                        selected: <int>{mp.maxPlayers},
                        onSelectionChanged: (sel) =>
                            mp.setMaxPlayers(sel.first),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeTrackColor: AppTheme.emeraldLight,
                  title: const Text(
                    'Открытая комната (видна всем онлайн)',
                    style: TextStyle(
                      fontSize: 13.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: const Text(
                    'Любой посетитель сайта сможет присоединиться в 1 клик',
                    style: TextStyle(
                      fontSize: 11.3,
                      color: AppTheme.mutedText,
                    ),
                  ),
                  value: mp.isPublicRoom,
                  onChanged: mp.setPublicRoom,
                ),
                const SizedBox(height: 8),
                GameActionButton(
                  label: mp.canAddBot
                      ? 'Добавить ИИ-бота в свободный слот'
                      : 'Все места заняты (${mp.slots.length}/${mp.maxPlayers})',
                  icon: Icons.smart_toy_outlined,
                  variant: GameButtonVariant.secondary,
                  expand: true,
                  onPressed: mp.canAddBot ? mp.addBot : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        GlassPanel(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Участники комнаты (${mp.slots.length}/${mp.maxPlayers})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                  if (!mp.isHost)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        mp.isSpectator ? '📺 ТВ / Зритель' : 'Гость',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              for (final slot in mp.slots) _buildSlotRow(mp, slot),
              for (var i = 0; i < emptySlotsCount; i++)
                _buildEmptyWaitingSlot(),
              const SizedBox(height: 14),
              if (mp.isHost) ...<Widget>[
                GameRulesCard(
                  rules: _rulesConfig,
                  onChanged: (next) => setState(() => _rulesConfig = next),
                ),
                const SizedBox(height: 12),
                GameActionButton(
                  label: mp.canStartMatch
                      ? 'Начать сетевую партию (${mp.slots.length} уч.)'
                      : 'Нужно минимум 2 участника',
                  icon: Icons.play_arrow_rounded,
                  variant: GameButtonVariant.emerald,
                  expand: true,
                  onPressed: mp.canStartMatch
                      ? () => mp.startMatch(rulesConfig: _rulesConfig)
                      : null,
                ),
              ] else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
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
                          mp.isSpectator
                              ? 'Экран игрового стола готов! Подключайтесь со смартфонов по коду или QR выше...'
                              : 'Ожидание старта игры создателем комнаты...',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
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

  Widget _buildSlotRow(MultiplayerService mp, LobbySlot slot) {
    final isMe = slot.peerId != null && slot.peerId == mp.peerId;
    final roleLabel = slot.isBot
        ? 'ИИ (${slot.difficulty.label})'
        : slot.isHost
            ? (isMe ? 'Ведущий (вы)' : 'Ведущий комнаты')
            : (isMe ? 'Вы (онлайн)' : 'Игрок онлайн');

    final avatar = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        CircleAvatar(
          radius: 19,
          backgroundColor: slot.color,
          child: Icon(slot.token.icon, color: Colors.white, size: 19),
        ),
        if (isMe)
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
              ),
              child: const Icon(
                Icons.expand_more_rounded,
                size: 12,
                color: AppTheme.goldLight,
              ),
            ),
          ),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isMe ? AppTheme.gold : slot.color.withValues(alpha: 0.55),
          width: isMe ? 1.8 : 1.2,
        ),
      ),
      child: Row(
        children: <Widget>[
          if (isMe)
            PopupMenuButton<TokenKind>(
              tooltip: 'Сменить свою фишку',
              onSelected: (tk) {
                mp.updateMyToken(tk);
                widget.settingsService.setPreferredToken(tk);
              },
              itemBuilder: (context) => TokenKind.values
                  .map(
                    (tk) => PopupMenuItem<TokenKind>(
                      value: tk,
                      child: Row(
                        children: <Widget>[
                          Icon(tk.icon, size: 19, color: AppTheme.goldLight),
                          const SizedBox(width: 8),
                          Text(
                            tk.label,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              child: avatar,
            )
          else
            avatar,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  slot.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  '$roleLabel • Фишка: ${slot.token.label}',
                  style: const TextStyle(
                    color: AppTheme.mutedText,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (mp.isHost && slot.isBot)
            PopupMenuButton<BotDifficulty>(
              tooltip: 'Сложность ИИ',
              onSelected: (d) => mp.updateBotDifficulty(slot.slotId, d),
              itemBuilder: (context) => BotDifficulty.values
                  .map(
                    (d) => PopupMenuItem<BotDifficulty>(
                      value: d,
                      child: Text(
                        d.label,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              child: Container(
                margin: const EdgeInsets.only(right: 4),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      slot.difficulty.label,
                      style: const TextStyle(
                        fontSize: 10.8,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.goldLight,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.expand_more_rounded,
                      size: 13,
                      color: AppTheme.goldLight,
                    ),
                  ],
                ),
              ),
            ),
          if (mp.isHost && !slot.isHost)
            IconButton(
              tooltip: slot.isBot ? 'Убрать бота' : 'Исключить игрока',
              visualDensity: VisualDensity.compact,
              onPressed: () => mp.removeSlot(slot.slotId),
              icon: const Icon(
                Icons.close_rounded,
                color: AppTheme.dangerLight,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildConnectionStatusBadge(MultiplayerService mp) {
    final online = mp.isTransportConnected;
    final relays = mp.connectedRelayCount;
    final color = online ? AppTheme.emeraldLight : AppTheme.amberLight;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: mp.resumeConnection,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              online
                  ? Icons.wifi_tethering_rounded
                  : Icons.sync_problem_rounded,
              size: 15,
              color: color,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                online
                    ? 'Сеть активна (каналов: $relays)'
                    : 'Переподключение... (нажмите, чтобы обновить)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyWaitingSlot() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.bgDark.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white12),
      ),
      child: const Row(
        children: <Widget>[
          CircleAvatar(
            radius: 17,
            backgroundColor: Colors.white10,
            child: Icon(
              Icons.hourglass_empty_rounded,
              size: 16,
              color: Colors.white38,
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Свободный слот — ожидание игрока по коду...',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 12.8,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
