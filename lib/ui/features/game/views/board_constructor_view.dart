import 'package:flutter/material.dart';

import '../../../../data/repositories/bely_board_repository.dart';
import '../../../../data/repositories/moscow_board_repository.dart';
import '../../../../data/services/custom_board_service.dart';
import '../../../../data/services/themed_board_generator.dart';
import '../../../../domain/models/board_tile.dart';
import '../../../../domain/models/custom_board_map.dart';
import '../../../../domain/models/event_card.dart';
import '../../../../domain/models/game_board_map.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';

class BoardConstructorView extends StatefulWidget {
  const BoardConstructorView({
    super.key,
    required this.customBoardService,
    required this.onBack,
    this.aiTextFetcher,
    this.aiAvailabilityFetcher,
  });

  final CustomBoardService customBoardService;
  final VoidCallback onBack;
  final AiTextFetcher? aiTextFetcher;
  final AiTextFetcher? aiAvailabilityFetcher;

  @override
  State<BoardConstructorView> createState() => _BoardConstructorViewState();
}

class _BoardConstructorViewState extends State<BoardConstructorView> {
  static const ThemedBoardGenerator _generator = ThemedBoardGenerator();

  String? _editingId;
  bool _hasGeneratedPreview = false;
  bool _isGenerating = false;
  bool _generatedByAi = false;
  String? _generationStatus;
  int _variantCounter = 0;

  AiProviderId _selectedProvider = AiProviderId.auto;
  final Map<AiProviderId, AiAvailabilityStatus> _providerStatuses =
      <AiProviderId, AiAvailabilityStatus>{
    AiProviderId.apisfreellm: AiAvailabilityStatus.checking,
    AiProviderId.pollinations: AiAvailabilityStatus.checking,
    AiProviderId.llm7: AiAvailabilityStatus.checking,
  };

  List<EventCard> _generatedChanceCards = const <EventCard>[];
  List<EventCard> _generatedChestCards = const <EventCard>[];
  String? _chanceDeckTitle;
  String? _chestDeckTitle;

  late final TextEditingController _keywordsController;
  late final TextEditingController _cityTitleController;
  late final TextEditingController _subtitleController;
  late final TextEditingController _chanceDeckController;
  late final TextEditingController _chestDeckController;
  GameBoardId _baseTemplateId = GameBoardId.bely;
  final Map<int, TextEditingController> _tileControllers =
      <int, TextEditingController>{};

  bool get _isEditing => _editingId != null;

  @override
  void initState() {
    super.initState();
    _keywordsController = TextEditingController();
    _cityTitleController = TextEditingController();
    _subtitleController = TextEditingController();
    _chanceDeckController = TextEditingController();
    _chestDeckController = TextEditingController();
  }

  @override
  void dispose() {
    _keywordsController.dispose();
    _cityTitleController.dispose();
    _subtitleController.dispose();
    _chanceDeckController.dispose();
    _chestDeckController.dispose();
    for (final c in _tileControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<BoardTile> get _templateTiles => _baseTemplateId == GameBoardId.moscow
      ? MoscowBoardRepository.tiles
      : BelyBoardRepository.tiles;

  void _openGenerator([CustomBoardMap? existing]) {
    for (final c in _tileControllers.values) {
      c.dispose();
    }
    _tileControllers.clear();

    if (existing != null) {
      _editingId = existing.id;
      _baseTemplateId = existing.baseTemplateId;
      _keywordsController.text = existing.styleKeywords;
      _cityTitleController.text = existing.cityTitle;
      _subtitleController.text = existing.regionSubtitle;
      _hasGeneratedPreview = true;
      _isGenerating = false;
      _generatedByAi = existing.generatedByAi;
      _generationStatus = null;
      _generatedChanceCards = existing.customChanceCards;
      _generatedChestCards = existing.customChestCards;
      _chanceDeckTitle = existing.chanceDeckTitle;
      _chestDeckTitle = existing.chestDeckTitle;
      _chanceDeckController.text = existing.chanceDeckTitle ?? '';
      _chestDeckController.text = existing.chestDeckTitle ?? '';
      _variantCounter = 0;
      for (final tile in _templateTiles) {
        if (!tile.isPurchasable) continue;
        _tileControllers[tile.index] = TextEditingController(
          text: existing.customTileNames[tile.index] ?? tile.name,
        );
      }
    } else {
      _editingId = 'gen_${DateTime.now().microsecondsSinceEpoch}';
      _baseTemplateId = GameBoardId.bely;
      _keywordsController.clear();
      _cityTitleController.clear();
      _subtitleController.clear();
      _hasGeneratedPreview = false;
      _isGenerating = false;
      _generatedByAi = false;
      _generationStatus = null;
      _generatedChanceCards = const <EventCard>[];
      _generatedChestCards = const <EventCard>[];
      _chanceDeckTitle = null;
      _chestDeckTitle = null;
      _chanceDeckController.clear();
      _chestDeckController.clear();
      _variantCounter = 0;
      for (final tile in _templateTiles) {
        if (!tile.isPurchasable) continue;
        _tileControllers[tile.index] = TextEditingController(text: tile.name);
      }
    }
    setState(() {});
    _refreshProviderAvailability();
  }

  Future<void> _refreshProviderAvailability() async {
    setState(() {
      for (final p in AiProviderId.concreteProviders) {
        _providerStatuses[p] = AiAvailabilityStatus.checking;
      }
    });

    final probeFetcher = widget.aiAvailabilityFetcher ?? widget.aiTextFetcher;
    await Future.wait(
      AiProviderId.concreteProviders.map((provider) async {
        final ok = await _generator.checkProviderAvailability(
          provider,
          fetcher: probeFetcher,
        );
        if (!mounted) return;
        setState(() {
          _providerStatuses[provider] = ok
              ? AiAvailabilityStatus.available
              : AiAvailabilityStatus.unavailable;
        });
      }),
    );
  }

  Future<void> _generateFromKeywords({bool nextVariant = false}) async {
    if (_isGenerating) return;
    final raw = _keywordsController.text.trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 20),
          duration: Duration(seconds: 2),
          content: Text(
            'Введите хотя бы одно ключевое слово для стиля (например, «Космос» или «Казань»).',
          ),
        ),
      );
      return;
    }

    if (nextVariant) {
      _variantCounter++;
    } else {
      _variantCounter = 0;
    }

    setState(() {
      _isGenerating = true;
      _generationStatus =
          'Нейросеть придумывает названия объектов и карточки событий…';
    });

    final result = await _generator.generateWithAi(
      keywords: raw,
      baseTemplateId: _baseTemplateId,
      variant: _variantCounter,
      existingId: _editingId,
      selectedProvider: _selectedProvider,
      fetcher: widget.aiTextFetcher,
    );
    if (!mounted) return;

    if (result.usedProvider != null) {
      _providerStatuses[result.usedProvider!] = AiAvailabilityStatus.available;
    } else if (!result.usedAi && _selectedProvider != AiProviderId.auto) {
      _providerStatuses[_selectedProvider] = AiAvailabilityStatus.unavailable;
    }

    final generated = result.board;
    _cityTitleController.text = generated.cityTitle;
    _subtitleController.text = generated.regionSubtitle;
    _chanceDeckController.text = generated.chanceDeckTitle ?? '';
    _chestDeckController.text = generated.chestDeckTitle ?? '';
    for (final tile in _templateTiles) {
      if (!tile.isPurchasable) continue;
      final name = generated.customTileNames[tile.index] ?? tile.name;
      final ctrl = _tileControllers[tile.index];
      if (ctrl != null) {
        ctrl.text = name;
      } else {
        _tileControllers[tile.index] = TextEditingController(text: name);
      }
    }

    setState(() {
      _isGenerating = false;
      _hasGeneratedPreview = true;
      _generatedByAi = result.usedAi;
      _generationStatus = result.statusMessage;
      _generatedChanceCards = generated.customChanceCards;
      _generatedChestCards = generated.customChestCards;
      _chanceDeckTitle = generated.chanceDeckTitle;
      _chestDeckTitle = generated.chestDeckTitle;
    });
  }

  void _applyQuickStyle(String styleKeyword) {
    if (_isGenerating) return;
    _keywordsController.text = styleKeyword;
    _generateFromKeywords();
  }

  void _closeEditor() {
    setState(() {
      _editingId = null;
      _isGenerating = false;
    });
  }

  Future<void> _saveCurrentBoard() async {
    if (_isGenerating) return;
    final id = _editingId;
    if (id == null) return;
    if (!_hasGeneratedPreview && _keywordsController.text.trim().isNotEmpty) {
      await _generateFromKeywords();
      if (!mounted) return;
    }

    final customNames = <int, String>{};
    for (final tile in _templateTiles) {
      if (!tile.isPurchasable) continue;
      final text = _tileControllers[tile.index]?.text.trim() ?? '';
      if (text.isNotEmpty && text != tile.name) {
        customNames[tile.index] = text;
      }
    }

    final board = CustomBoardMap(
      id: id,
      cityTitle: _cityTitleController.text.trim(),
      regionSubtitle: _subtitleController.text.trim(),
      styleKeywords: _keywordsController.text.trim(),
      baseTemplateId: _baseTemplateId,
      customTileNames: customNames,
      customChanceCards: _generatedChanceCards,
      customChestCards: _generatedChestCards,
      chanceDeckTitle: _chanceDeckController.text.trim().isNotEmpty
          ? _chanceDeckController.text.trim()
          : _chanceDeckTitle,
      chestDeckTitle: _chestDeckController.text.trim().isNotEmpty
          ? _chestDeckController.text.trim()
          : _chestDeckTitle,
      generatedByAi: _generatedByAi,
    );
    await widget.customBoardService.saveBoard(board);
    if (!mounted) return;
    setState(() {
      _editingId = null;
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        duration: const Duration(seconds: 2),
        content: Text('Поле «${board.cityTitle}» сохранено'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                        backLabel: _isEditing ? 'Мои поля' : 'Главное меню',
                        onBack: _isEditing ? _closeEditor : widget.onBack,
                        trailing: _isEditing && _hasGeneratedPreview && !_isGenerating
                            ? TextButton.icon(
                                onPressed: _saveCurrentBoard,
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('Сохранить'),
                              )
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildHeader(),
                      const SizedBox(height: 16),
                      if (_isEditing)
                        _buildGeneratorCard()
                      else
                        _buildBoardsListCard(),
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
    return Row(
      children: <Widget>[
        const CircleAvatar(
          radius: 24,
          backgroundColor: Color(0x2638BDF8),
          child: Icon(
            Icons.auto_awesome_rounded,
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
                _isEditing ? 'Настройка генерации' : 'Генератор полей',
                style: const TextStyle(
                  fontSize: 20.5,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ivory,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _isEditing
                    ? 'Введите ключевые слова стиля — улицы и объекты создадутся автоматически'
                    : 'Создавайте тематические поля по ключевым словам и стилю',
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

  Widget _buildBoardsListCard() {
    final boards = widget.customBoardService.boards;
    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GameActionButton(
            label: 'Сгенерировать новое поле',
            icon: Icons.auto_awesome_rounded,
            variant: GameButtonVariant.primary,
            expand: true,
            onPressed: () => _openGenerator(),
          ),
          const SizedBox(height: 14),
          if (boards.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: const Text(
                'У вас пока нет сгенерированных полей. Нажмите «Сгенерировать новое поле», введите ключевые слова (например: «Космос», «Киберпанк», «Пираты» или свой город) и получите готовое поле из 40 клеток.',
                style: TextStyle(
                  fontSize: 12.6,
                  height: 1.38,
                  color: AppTheme.mutedText,
                ),
              ),
            )
          else ...<Widget>[
            Text(
              'Сохранённые поля (${boards.length})',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppTheme.goldLight,
              ),
            ),
            const SizedBox(height: 10),
            for (final board in boards)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTheme.gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: AppTheme.goldLight,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            board.cityTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            board.styleKeywords.isNotEmpty
                                ? 'Стиль: ${board.styleKeywords} • ${board.regionSubtitle}'
                                : board.regionSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Редактировать',
                      onPressed: () => _openGenerator(board),
                      icon: const Icon(
                        Icons.edit_rounded,
                        color: AppTheme.goldLight,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Удалить',
                      onPressed: () =>
                          widget.customBoardService.deleteBoard(board.id),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppTheme.dangerLight,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildGeneratorCard() {
    final purchasable =
        _templateTiles.where((t) => t.isPurchasable).toList(growable: false);

    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _keywordsController,
            maxLength: 60,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _generateFromKeywords(),
            decoration: const InputDecoration(
              labelText: 'Ключевые слова для стиля поля',
              hintText: 'Например: космос, киберпанк, пираты, Казань, магия',
              counterText: '',
              prefixIcon: Icon(Icons.tag_rounded),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Быстрые стили:',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.mutedText,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: <Widget>[
              for (final style in ThemedBoardGenerator.quickStyleSuggestions)
                ActionChip(
                  label: Text(
                    style,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  backgroundColor: AppTheme.surfaceElevated,
                  side: const BorderSide(color: Colors.white12),
                  onPressed: () => _applyQuickStyle(style),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              const Text(
                'Экономика поля:',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SegmentedButton<GameBoardId>(
                  showSelectedIcon: false,
                  segments: const <ButtonSegment<GameBoardId>>[
                    ButtonSegment<GameBoardId>(
                      value: GameBoardId.bely,
                      label: Text('Белый'),
                    ),
                    ButtonSegment<GameBoardId>(
                      value: GameBoardId.moscow,
                      label: Text('Москва'),
                    ),
                  ],
                  selected: <GameBoardId>{_baseTemplateId},
                  onSelectionChanged: (sel) =>
                      setState(() => _baseTemplateId = sel.first),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildAiModelSelector(),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: GameActionButton(
                  label: _isGenerating
                      ? 'ИИ генерирует…'
                      : (_hasGeneratedPreview
                          ? 'Другой вариант (ИИ)'
                          : 'Сгенерировать через ИИ'),
                  icon: Icons.auto_awesome_rounded,
                  variant: _hasGeneratedPreview
                      ? GameButtonVariant.amber
                      : GameButtonVariant.primary,
                  expand: true,
                  onPressed: _isGenerating
                      ? null
                      : () => _generateFromKeywords(
                            nextVariant: _hasGeneratedPreview,
                          ),
                ),
              ),
            ],
          ),
          if (_isGenerating) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.amber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.amber.withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                children: <Widget>[
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppTheme.amber,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Ждём ответ от нейросети: подбираем названия объектов и карточки событий…',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_generationStatus != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: (_generatedByAi
                        ? AppTheme.emerald
                        : AppTheme.amber)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (_generatedByAi
                          ? AppTheme.emerald
                          : AppTheme.amber)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    _generatedByAi
                        ? Icons.auto_awesome_rounded
                        : Icons.bolt_rounded,
                    size: 16,
                    color: _generatedByAi
                        ? AppTheme.emerald
                        : AppTheme.amber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _generationStatus!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_hasGeneratedPreview) ...<Widget>[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1, color: Colors.white12),
            ),
            TextField(
              controller: _cityTitleController,
              maxLength: 28,
              decoration: const InputDecoration(
                labelText: 'Название города / поля',
                counterText: '',
                prefixIcon: Icon(Icons.location_city_rounded),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _subtitleController,
              maxLength: 42,
              decoration: const InputDecoration(
                labelText: 'Подзаголовок поля',
                counterText: '',
                prefixIcon: Icon(Icons.short_text_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _chanceDeckController,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Колода шанса (клетки событий)',
                      counterText: '',
                      prefixIcon: Icon(Icons.newspaper_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _chestDeckController,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Колода фонда (клетки казны)',
                      counterText: '',
                      prefixIcon: Icon(Icons.account_balance_rounded),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Сгенерированные объекты (можно подправить вручную)',
              style: TextStyle(
                fontSize: 13.8,
                fontWeight: FontWeight.w800,
                color: AppTheme.goldLight,
              ),
            ),
            const SizedBox(height: 8),
            for (final tile in purchasable)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: (tile.group?.color ?? AppTheme.gold)
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 12,
                      height: 34,
                      decoration: BoxDecoration(
                        color: tile.group?.color ??
                            (tile.type == TileType.transport
                                ? const Color(0xFF1E3A8A)
                                : const Color(0xFF0D9488)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _tileControllers[tile.index],
                        maxLength: 36,
                        style: const TextStyle(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          counterText: '',
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: tile.name,
                          labelText: 'Кл. #${tile.index} • ${tile.price} млн',
                          labelStyle: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_generatedChanceCards.isNotEmpty ||
                _generatedChestCards.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              _buildEventCardsPreview(),
            ],
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: GameActionButton(
                    label: 'Отмена',
                    icon: Icons.close_rounded,
                    variant: GameButtonVariant.secondary,
                    expand: true,
                    onPressed: _closeEditor,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: GameActionButton(
                    label: 'Сохранить поле',
                    icon: Icons.check_rounded,
                    variant: GameButtonVariant.primary,
                    expand: true,
                    onPressed: _isGenerating ? null : _saveCurrentBoard,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAiModelSelector() {
    final availableCount = AiProviderId.concreteProviders
        .where((p) => _providerStatuses[p] == AiAvailabilityStatus.available)
        .length;
    final checkingAny = AiProviderId.concreteProviders
        .any((p) => _providerStatuses[p] == AiAvailabilityStatus.checking);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.smart_toy_rounded,
                size: 16,
                color: AppTheme.gold,
              ),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'Модель ИИ для генерации:',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              IconButton(
                tooltip: 'Проверить доступность моделей',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                onPressed: _isGenerating ? null : _refreshProviderAvailability,
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final provider in AiProviderId.values) ...<Widget>[
            _buildProviderOptionTile(
              provider: provider,
              availableCount: availableCount,
              checkingAny: checkingAny,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProviderOptionTile({
    required AiProviderId provider,
    required int availableCount,
    required bool checkingAny,
  }) {
    final selected = _selectedProvider == provider;
    final String statusText;
    final Color statusColor;
    final bool isChecking;

    if (provider == AiProviderId.auto) {
      isChecking = checkingAny && availableCount == 0;
      if (isChecking) {
        statusText = 'Проверка…';
        statusColor = AppTheme.mutedText;
      } else if (availableCount > 0) {
        statusText = 'Доступно: $availableCount/3';
        statusColor = AppTheme.emerald;
      } else {
        statusText = 'Недоступны';
        statusColor = AppTheme.dangerLight;
      }
    } else {
      final status =
          _providerStatuses[provider] ?? AiAvailabilityStatus.checking;
      switch (status) {
        case AiAvailabilityStatus.checking:
          isChecking = true;
          statusText = 'Проверка…';
          statusColor = AppTheme.mutedText;
          break;
        case AiAvailabilityStatus.available:
          isChecking = false;
          statusText = 'Доступна';
          statusColor = AppTheme.emerald;
          break;
        case AiAvailabilityStatus.unavailable:
          isChecking = false;
          statusText = 'Недоступна';
          statusColor = AppTheme.dangerLight;
          break;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _isGenerating
          ? null
          : () => setState(() => _selectedProvider = provider),
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.gold.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? AppTheme.gold.withValues(alpha: 0.55)
                : Colors.white10,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: selected ? AppTheme.gold : AppTheme.mutedText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                provider.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: statusColor.withValues(alpha: 0.45)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (isChecking)
                    const SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    )
                  else
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: 5),
                  Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventCardsPreview() {
    final total = _generatedChanceCards.length + _generatedChestCards.length;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.style_rounded,
                size: 16,
                color: AppTheme.amber,
              ),
              const SizedBox(width: 7),
              Text(
                'Карточки событий ($total)',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_generatedChanceCards.isNotEmpty) ...<Widget>[
            Text(
              _chanceDeckTitle ?? 'Колода шанса',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.amber,
              ),
            ),
            const SizedBox(height: 4),
            for (final card in _generatedChanceCards)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• ${card.title}: ${card.description}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.mutedText,
                  ),
                ),
              ),
          ],
          if (_generatedChestCards.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              _chestDeckTitle ?? 'Колода фонда',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.emerald,
              ),
            ),
            const SizedBox(height: 4),
            for (final card in _generatedChestCards)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• ${card.title}: ${card.description}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.mutedText,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
