import 'package:flutter/material.dart';

import '../../../../data/services/custom_board_service.dart';
import '../../../../data/services/settings_service.dart';
import '../../../../domain/constants/bot_names.dart';
import '../../../../domain/models/custom_board_map.dart';
import '../../../../domain/models/game_board_map.dart';
import '../../../../domain/models/game_rules_config.dart';
import '../../../../domain/models/player.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';
import 'board_map_selector.dart';
import 'game_rules_card.dart';
import 'rules_guide_sheet.dart';

enum LocalGameFormat {
  singlePlayer,
  sameDevice,
}

enum _SetupStep {
  selectCategory,
  selectBoard,
  configurePlayers,
}

class _EditableParticipantSlot {
  _EditableParticipantSlot({
    required String initialName,
    required this.isBot,
    required this.token,
  }) : controller = TextEditingController(text: initialName);

  final TextEditingController controller;
  bool isBot;
  TokenKind token;
  BotDifficulty difficulty = BotDifficulty.normal;

  void dispose() => controller.dispose();
}

class SetupLobbyView extends StatefulWidget {
  const SetupLobbyView({
    super.key,
    required this.viewModel,
    required this.settingsService,
    required this.customBoardService,
    required this.onBackToMainMenu,
    this.onOpenConstructor,
    this.mode = LocalGameFormat.singlePlayer,
    this.stepOneBackLabel = 'Главное меню',
  });

  final GameViewModel viewModel;
  final SettingsService settingsService;
  final CustomBoardService customBoardService;
  final VoidCallback onBackToMainMenu;
  final VoidCallback? onOpenConstructor;
  final LocalGameFormat mode;
  final String stepOneBackLabel;

  @override
  State<SetupLobbyView> createState() => _SetupLobbyViewState();
}

class _SetupLobbyViewState extends State<SetupLobbyView> {
  static const int maxPlayers = 6;
  GameRulesConfig _rulesConfig = const GameRulesConfig();

  static const List<int> _palette = <int>[
    0xFFE53935,
    0xFF1E88E5,
    0xFF43A047,
    0xFFFB8C00,
    0xFF8E24AA,
    0xFF00ACC1,
  ];

  _SetupStep _step = _SetupStep.selectCategory;
  BoardCategory _boardCategory = BoardCategory.classic;
  GameBoardId _selectedBoardId = GameBoardId.bely;
  String? _selectedCustomBoardId;

  // Single-player state: 1 human + 1..5 bots
  late final TextEditingController _heroNameController;
  late TokenKind _heroToken;
  int _singlePlayerBotCount = 3;
  late final List<TextEditingController> _singleBotControllers;
  late final List<TokenKind> _singleBotTokens;
  late final List<BotDifficulty> _singleBotDifficulties;

  // Pass-and-play ("На одном устройстве") state: 2..6 arbitrary human/bot slots
  final List<_EditableParticipantSlot> _deviceSlots =
      <_EditableParticipantSlot>[];
  bool _passDeviceHandoffEnabled = true;

  @override
  void initState() {
    super.initState();
    final preferred = widget.settingsService.preferredToken;
    _heroToken = preferred;
    _heroNameController = TextEditingController(
      text: widget.settingsService.nickname,
    );

    final otherTokens =
        TokenKind.values.where((t) => t != preferred).toList(growable: false);
    final pickedBotNames = <String>[];
    _singleBotControllers = List<TextEditingController>.generate(
      5,
      (i) {
        final name = pickRandomBotName(
          usedNames: pickedBotNames,
          fallback: 'ИИ-бот ${i + 1}',
        );
        pickedBotNames.add(name);
        return TextEditingController(text: name);
      },
    );
    _singleBotTokens = List<TokenKind>.generate(
      5,
      (i) => otherTokens[i % otherTokens.length],
    );
    _singleBotDifficulties = List<BotDifficulty>.filled(
      5,
      BotDifficulty.normal,
    );

    // Default 2 real players on one device
    _deviceSlots.addAll(<_EditableParticipantSlot>[
      _EditableParticipantSlot(
        initialName: widget.settingsService.nickname,
        isBot: false,
        token: preferred,
      ),
      _EditableParticipantSlot(
        initialName: 'Игрок 2',
        isBot: false,
        token: otherTokens.first,
      ),
    ]);

    widget.settingsService.addListener(_syncFirstPlayerProfile);
  }

  void _syncFirstPlayerProfile() {
    if (!mounted) return;
    _heroNameController.text = widget.settingsService.nickname;
    setState(() {
      _heroToken = widget.settingsService.preferredToken;
      if (_deviceSlots.isNotEmpty && !_deviceSlots.first.isBot) {
        _deviceSlots.first.controller.text = widget.settingsService.nickname;
        _deviceSlots.first.token = widget.settingsService.preferredToken;
      }
    });
  }

  @override
  void dispose() {
    widget.settingsService.removeListener(_syncFirstPlayerProfile);
    _heroNameController.dispose();
    for (final c in _singleBotControllers) {
      c.dispose();
    }
    for (final slot in _deviceSlots) {
      slot.dispose();
    }
    super.dispose();
  }

  TokenKind _nextAvailableDeviceToken() {
    final used = _deviceSlots.map((s) => s.token).toSet();
    for (final tk in TokenKind.values) {
      if (!used.contains(tk)) return tk;
    }
    return TokenKind.values[_deviceSlots.length % TokenKind.values.length];
  }

  String _nextBotNameForDevice() {
    return pickRandomBotName(
      usedNames: _deviceSlots.map((s) => s.controller.text.trim()),
      fallback: 'ИИ-бот ${_deviceSlots.length + 1}',
    );
  }

  String _nextHumanNameForDevice() {
    final used = _deviceSlots.map((s) => s.controller.text.trim()).toSet();
    var num = _deviceSlots.where((s) => !s.isBot).length + 1;
    while (used.contains('Игрок $num')) {
      num++;
    }
    return 'Игрок $num';
  }

  void _addDeviceParticipant({required bool isBot}) {
    if (_deviceSlots.length >= maxPlayers) return;
    setState(() {
      _deviceSlots.add(
        _EditableParticipantSlot(
          initialName:
              isBot ? _nextBotNameForDevice() : _nextHumanNameForDevice(),
          isBot: isBot,
          token: _nextAvailableDeviceToken(),
        ),
      );
    });
  }

  void _removeDeviceParticipant(int index) {
    if (_deviceSlots.length <= 2) return;
    setState(() {
      final removed = _deviceSlots.removeAt(index);
      removed.dispose();
    });
  }

  void _toggleDeviceSlotRole(int index) {
    setState(() {
      final slot = _deviceSlots[index];
      final nextIsBot = !slot.isBot;
      slot.isBot = nextIsBot;
      final currentText = slot.controller.text.trim();
      if (nextIsBot &&
          (currentText.isEmpty || currentText.startsWith('Игрок'))) {
        slot.controller.text = _nextBotNameForDevice();
      } else if (!nextIsBot && kDefaultBotNames.contains(currentText)) {
        slot.controller.text =
            index == 0 ? widget.settingsService.nickname : 'Игрок ${index + 1}';
      }
    });
  }

  void _startMatch() {
    final List<PlayerConfig> configs;

    if (widget.mode == LocalGameFormat.singlePlayer) {
      final heroName = _heroNameController.text.trim().isEmpty
          ? widget.settingsService.nickname
          : _heroNameController.text.trim();
      widget.settingsService.setNickname(heroName);
      widget.settingsService.setPreferredToken(_heroToken);

      configs = <PlayerConfig>[
        PlayerConfig(
          name: heroName,
          isBot: false,
          colorValue: _palette[0],
          token: _heroToken,
        ),
        for (var i = 0; i < _singlePlayerBotCount; i++)
          PlayerConfig(
            name: _singleBotControllers[i].text.trim().isEmpty
                ? pickRandomBotName(fallback: 'ИИ-бот ${i + 1}')
                : _singleBotControllers[i].text.trim(),
            isBot: true,
            colorValue: _palette[(i + 1) % _palette.length],
            token: _singleBotTokens[i],
            difficulty: _singleBotDifficulties[i],
          ),
      ];
    } else {
      if (_deviceSlots.isNotEmpty &&
          !_deviceSlots.first.isBot &&
          _deviceSlots.first.controller.text.trim().isNotEmpty) {
        widget.settingsService
            .setNickname(_deviceSlots.first.controller.text.trim());
        widget.settingsService.setPreferredToken(_deviceSlots.first.token);
      }

      configs = List<PlayerConfig>.generate(
        _deviceSlots.length,
        (i) {
          final slot = _deviceSlots[i];
          final raw = slot.controller.text.trim();
          return PlayerConfig(
            name: raw.isEmpty
                ? (slot.isBot
                    ? pickRandomBotName(fallback: 'ИИ-бот ${i + 1}')
                    : 'Игрок ${i + 1}')
                : raw,
            isBot: slot.isBot,
            colorValue: _palette[i % _palette.length],
            token: slot.token,
            difficulty: slot.difficulty,
          );
        },
      );
    }

    final CustomBoardMap? selectedCustom = _boardCategory == BoardCategory.custom
        ? widget.customBoardService.boardById(_selectedCustomBoardId)
        : null;

    widget.viewModel.startNewGame(
      configs,
      passDeviceHandoff: widget.mode == LocalGameFormat.sameDevice &&
          _passDeviceHandoffEnabled,
      boardId: _selectedBoardId,
      customBoard: selectedCustom,
      rulesConfig: _rulesConfig,
    );
  }

  String get _activeBoardTitle {
    if (_boardCategory == BoardCategory.custom) {
      final custom =
          widget.customBoardService.boardById(_selectedCustomBoardId);
      if (custom != null) return custom.cityTitle;
    }
    return GameBoardPreset.byId(_selectedBoardId).cityTitle;
  }

  void _selectCategory(BoardCategory category) {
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
      _step = _SetupStep.selectBoard;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isCategoryStep = _step == _SetupStep.selectCategory;
    final isBoardStep = _step == _SetupStep.selectBoard;

    return Scaffold(
      body: Container(
        decoration: AppTheme.screenBackdropDecoration,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListenableBuilder(
                listenable: widget.customBoardService,
                builder: (context, _) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                    children: <Widget>[
                      SubScreenHeaderBar(
                        backLabel: isCategoryStep
                            ? widget.stepOneBackLabel
                            : (isBoardStep ? 'Категория полей' : 'Выбор поля'),
                        onBack: isCategoryStep
                            ? widget.onBackToMainMenu
                            : () => setState(() {
                                  _step = isBoardStep
                                      ? _SetupStep.selectCategory
                                      : _SetupStep.selectBoard;
                                }),
                        trailing: TextButton.icon(
                          onPressed: () => showRulesGuideSheet(context),
                          icon: const Icon(Icons.help_outline_rounded, size: 18),
                          label: const Text('Правила'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildHeader(),
                      const SizedBox(height: 16),
                      if (isCategoryStep &&
                          widget.viewModel.hasSavedSession) ...<Widget>[
                        _buildResumeCard(),
                        const SizedBox(height: 14),
                      ],
                      if (isCategoryStep)
                        _buildCategorySelectionCard()
                      else if (isBoardStep)
                        _buildBoardSelectionCard()
                      else
                        _buildPlayersSetupCard(),
                      const SizedBox(height: 14),
                      _buildCityHighlightsCard(),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final (IconData icon, String title, String subtitle) = switch (_step) {
      _SetupStep.selectCategory => (
          Icons.category_rounded,
          'Выбор типа поля',
          'Классические города или собственные поля из Конструктора',
        ),
      _SetupStep.selectBoard => (
          Icons.map_rounded,
          'Выбор игрового поля',
          _boardCategory == BoardCategory.custom
              ? 'Шаг 1 из 2 • Выберите пользовательское поле'
              : 'Шаг 1 из 2 • Выберите город для новой партии',
        ),
      _SetupStep.configurePlayers => (
          Icons.groups_rounded,
          'Настройка количества игроков',
          'Шаг 2 из 2 • Поле: $_activeBoardTitle (до $maxPlayers игроков)',
        ),
    };

    return Row(
      children: <Widget>[
        CircleAvatar(
          radius: 24,
          backgroundColor: const Color(0x2638BDF8),
          child: Icon(
            icon,
            size: 27,
            color: AppTheme.goldLight,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20.5,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ivory,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 12.8,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategorySelectionCard() {
    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          BoardCategorySelector(
            customBoardsCount: widget.customBoardService.boards.length,
            onSelectClassic: () => _selectCategory(BoardCategory.classic),
            onSelectCustom: () => _selectCategory(BoardCategory.custom),
          ),
          const SizedBox(height: 16),
          GameActionButton(
            label: 'Назад',
            icon: Icons.arrow_back_rounded,
            variant: GameButtonVariant.secondary,
            expand: true,
            onPressed: widget.onBackToMainMenu,
          ),
        ],
      ),
    );
  }

  Widget _buildResumeCard() {
    return GlassPanel(
      highlighted: true,
      accentColor: AppTheme.emeraldLight,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppTheme.emeraldLight.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.restore_rounded,
              color: AppTheme.emeraldLight,
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Найдена незавершённая партия',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                ),
                SizedBox(height: 2),
                Text(
                  'Вернитесь к своим активам, филиалам и сделкам',
                  style: TextStyle(color: AppTheme.mutedText, fontSize: 12.2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GameActionButton(
            label: 'Продолжить',
            icon: Icons.play_arrow_rounded,
            variant: GameButtonVariant.emerald,
            compact: true,
            onPressed: () => widget.viewModel.resumeSavedGame(),
          ),
        ],
      ),
    );
  }

  Widget _buildBoardSelectionCard() {
    final isCustom = _boardCategory == BoardCategory.custom;
    final customBoards = widget.customBoardService.boards;
    final canProceed = !isCustom ||
        widget.customBoardService.boardById(_selectedCustomBoardId) != null;

    return GlassPanel(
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
              onBoardSelected: (id) => setState(() => _selectedBoardId = id),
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
                  onPressed: () =>
                      setState(() => _step = _SetupStep.selectCategory),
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
                      ? () =>
                          setState(() => _step = _SetupStep.configurePlayers)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlayersSetupCard() {
    final selectedBoard = GameBoardPreset.byId(_selectedBoardId);
    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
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
                    'Игровое поле: $_activeBoardTitle',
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
                  onPressed: () =>
                      setState(() => _step = _SetupStep.selectBoard),
                  child: const Text(
                    'Сменить',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (widget.mode == LocalGameFormat.singlePlayer)
            _buildSinglePlayerSection()
          else
            _buildSameDeviceSection(),
          const SizedBox(height: 12),
          GameRulesCard(
            rules: _rulesConfig,
            onChanged: (next) => setState(() => _rulesConfig = next),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: GameActionButton(
                  label: 'Назад',
                  icon: Icons.arrow_back_rounded,
                  variant: GameButtonVariant.secondary,
                  expand: true,
                  onPressed: () =>
                      setState(() => _step = _SetupStep.selectBoard),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GameActionButton(
                  label: 'Начать игру',
                  icon: Icons.casino_rounded,
                  variant: GameButtonVariant.primary,
                  expand: true,
                  onPressed: _startMatch,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSinglePlayerSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'Ваш профиль',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        _buildParticipantTile(
          color: Color(_palette[0]),
          controller: _heroNameController,
          token: _heroToken,
          onTokenSelected: (tk) => setState(() => _heroToken = tk),
          hintText: 'Ваш никнейм',
          roleBadge: const _RoleBadge(
            isBot: false,
            lockedLabel: 'Вы',
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            const Text(
              'Количество ботов:',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.8),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 1, label: Text('1')),
                  ButtonSegment<int>(value: 2, label: Text('2')),
                  ButtonSegment<int>(value: 3, label: Text('3')),
                  ButtonSegment<int>(value: 4, label: Text('4')),
                  ButtonSegment<int>(value: 5, label: Text('5')),
                ],
                selected: <int>{_singlePlayerBotCount},
                onSelectionChanged: (selection) {
                  setState(() {
                    _singlePlayerBotCount = selection.first;
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Соперники ИИ ($_singlePlayerBotCount • всего в партии ${_singlePlayerBotCount + 1} уч.)',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.mutedText,
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < _singlePlayerBotCount; i++)
          _buildParticipantTile(
            color: Color(_palette[(i + 1) % _palette.length]),
            controller: _singleBotControllers[i],
            token: _singleBotTokens[i],
            onTokenSelected: (tk) => setState(() => _singleBotTokens[i] = tk),
            hintText: 'Имя бота',
            difficulty: _singleBotDifficulties[i],
            onDifficultyChanged: (diff) =>
                setState(() => _singleBotDifficulties[i] = diff),
            roleBadge: const _RoleBadge(
              isBot: true,
              lockedLabel: 'ИИ-бот',
            ),
          ),
      ],
    );
  }

  Widget _buildSameDeviceSection() {
    final humansCount = _deviceSlots.where((s) => !s.isBot).length;
    final botsCount = _deviceSlots.length - humansCount;
    final canAddMore = _deviceSlots.length < maxPlayers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppTheme.gold.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.subtleBorder),
          ),
          child: Row(
            children: <Widget>[
              const Icon(
                Icons.touch_app_rounded,
                size: 18,
                color: AppTheme.goldLight,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Реальные игроки ходят по очереди с одного устройства. '
                  'Сейчас участников: ${_deviceSlots.length}/$maxPlayers '
                  '(игроков: $humansCount, ботов: $botsCount).',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.32,
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < _deviceSlots.length; i++)
          _buildParticipantTile(
            color: Color(_palette[i % _palette.length]),
            controller: _deviceSlots[i].controller,
            token: _deviceSlots[i].token,
            onTokenSelected: (tk) =>
                setState(() => _deviceSlots[i].token = tk),
            hintText: _deviceSlots[i].isBot ? 'Имя бота' : 'Игрок ${i + 1}',
            difficulty:
                _deviceSlots[i].isBot ? _deviceSlots[i].difficulty : null,
            onDifficultyChanged: _deviceSlots[i].isBot
                ? (diff) => setState(() => _deviceSlots[i].difficulty = diff)
                : null,
            roleBadge: _RoleBadge(
              isBot: _deviceSlots[i].isBot,
              onToggle: () => _toggleDeviceSlotRole(i),
            ),
            onRemove: _deviceSlots.length > 2
                ? () => _removeDeviceParticipant(i)
                : null,
          ),
        const SizedBox(height: 4),
        Row(
          children: <Widget>[
            Expanded(
              child: GameActionButton(
                label: '+ Игрок',
                icon: Icons.person_add_alt_1_rounded,
                variant: GameButtonVariant.secondary,
                compact: true,
                onPressed: canAddMore
                    ? () => _addDeviceParticipant(isBot: false)
                    : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GameActionButton(
                label: '+ ИИ-бот',
                icon: Icons.smart_toy_outlined,
                variant: GameButtonVariant.secondary,
                compact: true,
                onPressed: canAddMore
                    ? () => _addDeviceParticipant(isBot: true)
                    : null,
              ),
            ),
          ],
        ),
        if (humansCount >= 2) ...<Widget>[
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(
                () => _passDeviceHandoffEnabled = !_passDeviceHandoffEnabled,
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: _passDeviceHandoffEnabled
                      ? AppTheme.emerald.withValues(alpha: 0.14)
                      : AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _passDeviceHandoffEnabled
                        ? AppTheme.emeraldLight.withValues(alpha: 0.6)
                        : Colors.white12,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.swap_horiz_rounded,
                      size: 20,
                      color: _passDeviceHandoffEnabled
                          ? AppTheme.emeraldLight
                          : AppTheme.mutedText,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Экран передачи хода между игроками',
                            style: TextStyle(
                              fontSize: 12.8,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                            ),
                          ),
                          SizedBox(height: 1),
                          Text(
                            'Защита от случайного броска кубиков за соседа по столу',
                            style: TextStyle(
                              fontSize: 11.2,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: _passDeviceHandoffEnabled,
                      activeThumbColor: AppTheme.emeraldLight,
                      activeTrackColor:
                          AppTheme.emerald.withValues(alpha: 0.45),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (val) =>
                          setState(() => _passDeviceHandoffEnabled = val),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildParticipantTile({
    required Color color,
    required TextEditingController controller,
    required TokenKind token,
    required ValueChanged<TokenKind> onTokenSelected,
    required String hintText,
    required Widget roleBadge,
    BotDifficulty? difficulty,
    ValueChanged<BotDifficulty>? onDifficultyChanged,
    VoidCallback? onRemove,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.65), width: 1.4),
      ),
      child: Row(
        children: <Widget>[
          PopupMenuButton<TokenKind>(
            tooltip: 'Сменить фишку участника',
            onSelected: onTokenSelected,
            itemBuilder: (context) => TokenKind.values
                .map(
                  (tk) => PopupMenuItem<TokenKind>(
                    value: tk,
                    child: Row(
                      children: <Widget>[
                        Icon(tk.icon, size: 20, color: AppTheme.goldLight),
                        const SizedBox(width: 10),
                        Text(
                          tk.label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                CircleAvatar(
                  radius: 19,
                  backgroundColor: color,
                  child: Icon(
                    token.icon,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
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
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: controller,
                  style: const TextStyle(
                    fontSize: 14.2,
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: hintText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Фишка: ${token.label}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.mutedText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (difficulty != null && onDifficultyChanged != null) ...<Widget>[
            const SizedBox(width: 6),
            PopupMenuButton<BotDifficulty>(
              tooltip: 'Сложность ИИ',
              onSelected: onDifficultyChanged,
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
                      difficulty.label,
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
          ],
          const SizedBox(width: 6),
          roleBadge,
          if (onRemove != null) ...<Widget>[
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Удалить участника',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: AppTheme.dangerLight,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCityHighlightsCard() {
    return GlassPanel(
      padding: const EdgeInsets.all(15),
      borderRadius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.tips_and_updates_rounded,
            color: AppTheme.goldLight,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Совет: стартовый капитал каждого участника — 1500 млн, бонус за круг — +200 млн. Нажимайте на любую клетку на карте Белого для управления филиалами или на соперника — для предложения сделки.',
              style: TextStyle(
                color: AppTheme.mutedText.withValues(alpha: 0.96),
                fontSize: 12.3,
                height: 1.38,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({
    required this.isBot,
    this.onToggle,
    this.lockedLabel,
  });

  final bool isBot;
  final VoidCallback? onToggle;
  final String? lockedLabel;

  @override
  Widget build(BuildContext context) {
    final label = lockedLabel ?? (isBot ? 'ИИ' : 'Игрок');
    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: isBot
            ? Colors.white.withValues(alpha: 0.06)
            : AppTheme.gold.withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isBot ? Colors.white24 : AppTheme.gold.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            isBot ? Icons.smart_toy_rounded : Icons.person_rounded,
            size: 14.5,
            color: isBot ? AppTheme.mutedText : AppTheme.goldLight,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: isBot ? AppTheme.mutedText : AppTheme.ivory,
            ),
          ),
        ],
      ),
    );

    if (onToggle == null) return pill;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onToggle,
      child: pill,
    );
  }
}
