import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../domain/models/board_tile.dart';
import '../../../../domain/models/player.dart';
import '../../../../domain/models/trade_and_auction_models.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';

void showTradeBuilderSheet(
  BuildContext context, {
  required GameViewModel viewModel,
  String? initialPartnerId,
  TradeOffer? counterToOffer,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return _TradeBuilderSheetBody(
        viewModel: viewModel,
        initialPartnerId: initialPartnerId,
        counterToOffer: counterToOffer,
      );
    },
  );
}

class _TradeBuilderSheetBody extends StatefulWidget {
  const _TradeBuilderSheetBody({
    required this.viewModel,
    this.initialPartnerId,
    this.counterToOffer,
  });

  final GameViewModel viewModel;
  final String? initialPartnerId;
  final TradeOffer? counterToOffer;

  @override
  State<_TradeBuilderSheetBody> createState() => _TradeBuilderSheetBodyState();
}

class _TradeBuilderSheetBodyState extends State<_TradeBuilderSheetBody> {
  static const Color _giveAccent = Color(0xFFFB923C); // Warm orange (outgoing)
  static const Color _takeAccent = Color(0xFF34D399); // Emerald (incoming)

  String? _partnerId;
  int _activeSideTab = 0; // 0 = Вы отдаёте, 1 = Вы забираете
  final Set<int> _offeredTiles = <int>{};
  final Set<int> _requestedTiles = <int>{};
  int _offeredCash = 0;
  int _requestedCash = 0;
  int _offeredJailCards = 0;
  int _requestedJailCards = 0;

  bool get _isCounterMode => widget.counterToOffer != null;

  Player? get _actorPlayer => widget.counterToOffer != null
      ? widget.viewModel.playerById(widget.counterToOffer!.recipientId)
      : widget.viewModel.currentPlayer;

  List<Player> get _partners {
    final me = _actorPlayer;
    if (me == null) return const <Player>[];
    if (widget.counterToOffer != null) {
      final proposer =
          widget.viewModel.playerById(widget.counterToOffer!.proposerId);
      if (proposer == null || proposer.isBankrupt) return const <Player>[];
      return <Player>[proposer];
    }
    return widget.viewModel.players
        .where((p) => !p.isBankrupt && p.id != me.id)
        .toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    final counter = widget.counterToOffer;
    if (counter != null) {
      _partnerId = counter.proposerId;
      _offeredTiles.addAll(counter.requestedTileIndices);
      _requestedTiles.addAll(counter.offeredTileIndices);
      _offeredCash = counter.requestedCash;
      _requestedCash = counter.offeredCash;
      _offeredJailCards = counter.requestedJailCards;
      _requestedJailCards = counter.offeredJailCards;
      return;
    }

    final available = _partners;
    if (widget.initialPartnerId != null &&
        available.any((p) => p.id == widget.initialPartnerId)) {
      _partnerId = widget.initialPartnerId;
    } else if (available.isNotEmpty) {
      _partnerId = available.first.id;
    }
  }

  void _selectPartner(String id) {
    if (_isCounterMode || _partnerId == id) return;
    setState(() {
      _partnerId = id;
      _requestedTiles.clear();
      _requestedCash = 0;
      _requestedJailCards = 0;
    });
  }

  void _clearAllSelections() {
    setState(() {
      _offeredTiles.clear();
      _requestedTiles.clear();
      _offeredCash = 0;
      _requestedCash = 0;
      _offeredJailCards = 0;
      _requestedJailCards = 0;
    });
  }

  TradeOffer? _buildOffer() {
    final me = _actorPlayer;
    final partner = widget.viewModel.playerById(_partnerId);
    if (me == null || partner == null) return null;
    return TradeOffer(
      proposerId: me.id,
      recipientId: partner.id,
      offeredTileIndices: _offeredTiles.toList()..sort(),
      requestedTileIndices: _requestedTiles.toList()..sort(),
      offeredCash: _offeredCash.clamp(0, me.cash),
      requestedCash: _requestedCash.clamp(0, partner.cash),
      offeredJailCards: _offeredJailCards.clamp(0, me.jailFreeCards),
      requestedJailCards: _requestedJailCards.clamp(0, partner.jailFreeCards),
      counterRound: widget.counterToOffer != null
          ? widget.counterToOffer!.counterRound + 1
          : 0,
    );
  }

  int _calculateBundleNominalValue({
    required Iterable<int> tileIndices,
    required int cash,
    required int jailCards,
  }) {
    var sum = cash + jailCards * 50;
    for (final idx in tileIndices) {
      final tile = widget.viewModel.tiles[idx];
      final st = widget.viewModel.propertyStateOf(idx);
      sum += st.isMortgaged ? tile.mortgageValue : tile.price;
    }
    return sum;
  }

  bool _completesMonopolyFor({
    required String receiverId,
    required BoardTile tile,
    required Set<int> incomingSelection,
  }) {
    final group = tile.group;
    if (group == null) return false;
    final groupTiles = widget.viewModel.tiles
        .where((t) => t.group == group)
        .toList(growable: false);
    return groupTiles.every(
      (t) =>
          t.index == tile.index ||
          incomingSelection.contains(t.index) ||
          widget.viewModel.propertyStateOf(t.index).ownerId == receiverId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final me = _actorPlayer;
    final partners = _partners;
    final partner = vm.playerById(_partnerId);

    if (me == null || partner == null || partners.isEmpty) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Нет доступных партнёров для обмена.'),
        ),
      );
    }

    final myTradable = vm.tradablePropertiesOf(me.id);
    final theirTradable = vm.tradablePropertiesOf(partner.id);
    final draftOffer = _buildOffer();
    final canSubmit = draftOffer != null && vm.isTradeOfferValid(draftOffer);
    final hasAnySelection = draftOffer != null && draftOffer.hasAnyAssetsOrCash;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.90,
      minChildSize: 0.60,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isTwoColumn = constraints.maxWidth >= 700;

              return Column(
                children: <Widget>[
                  const SizedBox(height: 8),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  _buildHeader(context, me: me, partner: partner),
                  _buildPartnerSelector(partners, partner),
                  const SizedBox(height: 8),
                  if (!isTwoColumn) ...<Widget>[
                    _buildMobileSideTabs(me: me, partner: partner),
                    const SizedBox(height: 8),
                  ],
                  Expanded(
                    child: isTwoColumn
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: ListView(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 4, 8, 14),
                                  children: <Widget>[
                                    _buildColumnBanner(
                                      icon: Icons.north_east_rounded,
                                      title: 'ВЫ ОТДАЁТЕ (${me.name})',
                                      accent: _giveAccent,
                                    ),
                                    const SizedBox(height: 8),
                                    _buildSideEditor(
                                      isGivingSide: true,
                                      owner: me,
                                      otherParty: partner,
                                      receiverId: partner.id,
                                      tradableTiles: myTradable,
                                      selectedTiles: _offeredTiles,
                                      cash: _offeredCash,
                                      onCashChanged: (v) =>
                                          setState(() => _offeredCash = v),
                                      jailCards: _offeredJailCards,
                                      onJailCardsChanged: (v) =>
                                          setState(() => _offeredJailCards = v),
                                      emptyHint:
                                          'У вас пока нет свободных от филиалов участков для обмена.',
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                color: Colors.white12,
                              ),
                              Expanded(
                                child: ListView(
                                  padding:
                                      const EdgeInsets.fromLTRB(8, 4, 16, 14),
                                  children: <Widget>[
                                    _buildColumnBanner(
                                      icon: Icons.south_west_rounded,
                                      title: 'ВЫ ЗАБИРАЕТЕ у ${partner.name}',
                                      accent: _takeAccent,
                                    ),
                                    const SizedBox(height: 8),
                                    _buildSideEditor(
                                      isGivingSide: false,
                                      owner: partner,
                                      otherParty: me,
                                      receiverId: me.id,
                                      tradableTiles: theirTradable,
                                      selectedTiles: _requestedTiles,
                                      cash: _requestedCash,
                                      onCashChanged: (v) =>
                                          setState(() => _requestedCash = v),
                                      jailCards: _requestedJailCards,
                                      onJailCardsChanged: (v) => setState(
                                        () => _requestedJailCards = v,
                                      ),
                                      emptyHint:
                                          'У игрока ${partner.name} пока нет свободных от филиалов участков.',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                            children: <Widget>[
                              if (_activeSideTab == 0)
                                _buildSideEditor(
                                  isGivingSide: true,
                                  owner: me,
                                  otherParty: partner,
                                  receiverId: partner.id,
                                  tradableTiles: myTradable,
                                  selectedTiles: _offeredTiles,
                                  cash: _offeredCash,
                                  onCashChanged: (v) =>
                                      setState(() => _offeredCash = v),
                                  jailCards: _offeredJailCards,
                                  onJailCardsChanged: (v) =>
                                      setState(() => _offeredJailCards = v),
                                  emptyHint:
                                      'У вас пока нет свободных от филиалов участков для обмена.',
                                )
                              else
                                _buildSideEditor(
                                  isGivingSide: false,
                                  owner: partner,
                                  otherParty: me,
                                  receiverId: me.id,
                                  tradableTiles: theirTradable,
                                  selectedTiles: _requestedTiles,
                                  cash: _requestedCash,
                                  onCashChanged: (v) =>
                                      setState(() => _requestedCash = v),
                                  jailCards: _requestedJailCards,
                                  onJailCardsChanged: (v) =>
                                      setState(() => _requestedJailCards = v),
                                  emptyHint:
                                      'У игрока ${partner.name} пока нет свободных от филиалов участков.',
                                ),
                            ],
                          ),
                  ),
                  _buildBottomDealSummaryDock(
                    context,
                    vm: vm,
                    me: me,
                    partner: partner,
                    draftOffer: draftOffer,
                    canSubmit: canSubmit,
                    hasAnySelection: hasAnySelection,
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required Player me,
    required Player partner,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 6),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (_isCounterMode ? AppTheme.amberLight : AppTheme.gold)
                  .withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.subtleBorder),
            ),
            child: Icon(
              _isCounterMode
                  ? Icons.swap_calls_rounded
                  : Icons.handshake_rounded,
              color: _isCounterMode ? AppTheme.amberLight : AppTheme.goldLight,
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _isCounterMode
                      ? 'Встречное предложение'
                      : 'Конструктор сделки',
                  style: const TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  _isCounterMode
                      ? 'Скорректируйте условия обмена с ${partner.name} и отправьте ответ'
                      : '${me.name} ⇄ ${partner.name} • участки без филиалов, деньги, юристы',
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
            tooltip: 'Закрыть',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildPartnerSelector(List<Player> partners, Player currentPartner) {
    if (_isCounterMode) {
      final nextRound = (widget.counterToOffer?.counterRound ?? 0) + 1;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.amberLight.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.amberLight.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                backgroundColor: currentPartner.color,
                radius: 10,
                child: Icon(
                  currentPartner.token.icon,
                  size: 12,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Контр-оффер игроку ${currentPartner.name} (${currentPartner.cash} млн) • Раунд #$nextRound',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.amberLight,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 42,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: partners.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final p = partners[index];
          final selected = p.id == currentPartner.id;
          return ChoiceChip(
            avatar: CircleAvatar(
              backgroundColor: p.color,
              radius: 9,
              child: Icon(
                p.token.icon,
                size: 11,
                color: Colors.white,
              ),
            ),
            label: Text(
              'С кем: ${p.name} (${p.cash} млн)',
              style: TextStyle(
                fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                fontSize: 12,
              ),
            ),
            selected: selected,
            onSelected: (_) => _selectPartner(p.id),
          );
        },
      ),
    );
  }

  Widget _buildMobileSideTabs({
    required Player me,
    required Player partner,
  }) {
    final giveCount =
        _offeredTiles.length + (_offeredCash > 0 ? 1 : 0) + (_offeredJailCards > 0 ? 1 : 0);
    final takeCount = _requestedTiles.length +
        (_requestedCash > 0 ? 1 : 0) +
        (_requestedJailCards > 0 ? 1 : 0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SideSwitchTabCard(
              title: '1. Вы отдаёте',
              subtitle: 'Ваши активы и доплата',
              countBadge: giveCount > 0 ? '$giveCount' : null,
              icon: Icons.north_east_rounded,
              accent: _giveAccent,
              selected: _activeSideTab == 0,
              onTap: () => setState(() => _activeSideTab = 0),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SideSwitchTabCard(
              title: '2. Вы забираете',
              subtitle: 'У игрока ${partner.name}',
              countBadge: takeCount > 0 ? '$takeCount' : null,
              icon: Icons.south_west_rounded,
              accent: _takeAccent,
              selected: _activeSideTab == 1,
              onTap: () => setState(() => _activeSideTab = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColumnBanner({
    required IconData icon,
    required String title,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: accent),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: accent,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSideEditor({
    required bool isGivingSide,
    required Player owner,
    required Player otherParty,
    required String receiverId,
    required List<BoardTile> tradableTiles,
    required Set<int> selectedTiles,
    required int cash,
    required ValueChanged<int> onCashChanged,
    required int jailCards,
    required ValueChanged<int> onJailCardsChanged,
    required String emptyHint,
  }) {
    final maxCash = max(0, owner.cash);
    final clampedCash = cash.clamp(0, maxCash);
    final accent = isGivingSide ? _giveAccent : _takeAccent;

    final cashHeader = isGivingSide
        ? 'Вы доплачиваете игроку ${otherParty.name}'
        : 'Запросить деньги у игрока ${owner.name}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Cash card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: clampedCash > 0
                  ? accent.withValues(alpha: 0.55)
                  : Colors.white10,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.payments_rounded, size: 17, color: accent),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          cashHeader,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ivory,
                          ),
                        ),
                        Text(
                          'Баланс ${isGivingSide ? "ваш" : owner.name}: ${owner.cash} млн',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: clampedCash > 0
                          ? accent.withValues(alpha: 0.18)
                          : Colors.black26,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '$clampedCash млн',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: clampedCash > 0 ? accent : AppTheme.mutedText,
                      ),
                    ),
                  ),
                ],
              ),
              if (maxCash >= 10) ...<Widget>[
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: accent,
                    thumbColor: accent,
                    overlayColor: accent.withValues(alpha: 0.15),
                  ),
                  child: Slider(
                    value: clampedCash.toDouble(),
                    min: 0,
                    max: maxCash.toDouble(),
                    divisions: max(1, maxCash ~/ 10),
                    onChanged: (v) => onCashChanged((v ~/ 10) * 10),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Сброс (0)'),
                      onPressed: () => onCashChanged(0),
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('-50 млн'),
                      onPressed: () =>
                          onCashChanged((clampedCash - 50).clamp(0, maxCash)),
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('+50 млн'),
                      onPressed: () =>
                          onCashChanged((clampedCash + 50).clamp(0, maxCash)),
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('+100 млн'),
                      onPressed: () =>
                          onCashChanged((clampedCash + 100).clamp(0, maxCash)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (owner.jailFreeCards > 0) ...<Widget>[
          const SizedBox(height: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: jailCards > 0
                    ? accent.withValues(alpha: 0.55)
                    : Colors.white10,
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.gavel_rounded, color: accent, size: 18),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Карты помощи юриста (доступно: ${owner.jailFreeCards})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: jailCards > 0
                      ? () => onJailCardsChanged(jailCards - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text(
                  '$jailCards',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: jailCards < owner.jailFreeCards
                      ? () => onJailCardsChanged(jailCards + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 11),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                isGivingSide
                    ? 'Ваши объекты для передачи (${selectedTiles.length} из ${tradableTiles.length})'
                    : 'Объекты игрока ${owner.name} (${selectedTiles.length} из ${tradableTiles.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        if (tradableTiles.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              emptyHint,
              style: const TextStyle(color: AppTheme.mutedText, fontSize: 12.5),
            ),
          )
        else
          for (final tile in tradableTiles)
            _buildTradableTileCard(
              tile: tile,
              accent: accent,
              isGivingSide: isGivingSide,
              isSelected: selectedTiles.contains(tile.index),
              completesMonopoly: _completesMonopolyFor(
                receiverId: receiverId,
                tile: tile,
                incomingSelection: selectedTiles,
              ),
              onToggle: () {
                setState(() {
                  if (selectedTiles.contains(tile.index)) {
                    selectedTiles.remove(tile.index);
                  } else {
                    selectedTiles.add(tile.index);
                  }
                });
              },
            ),
      ],
    );
  }

  Widget _buildTradableTileCard({
    required BoardTile tile,
    required Color accent,
    required bool isGivingSide,
    required bool isSelected,
    required bool completesMonopoly,
    required VoidCallback onToggle,
  }) {
    final state = widget.viewModel.propertyStateOf(tile.index);
    final groupColor = tile.group?.color ?? const Color(0xFF0D9488);

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onToggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? accent.withValues(alpha: 0.15)
                : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: isSelected ? accent : Colors.white12,
              width: isSelected ? 1.8 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 11,
                height: 34,
                decoration: BoxDecoration(
                  color: groupColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      tile.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.3,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          state.isMortgaged
                              ? 'Цена ${tile.price} млн • В залоге (комиссия 10%: ${tile.mortgageTransferFee} млн)'
                              : 'Цена ${tile.price} млн',
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 11.3,
                          ),
                        ),
                        if (completesMonopoly)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: isGivingSide
                                  ? const Color(0x2EEF4444)
                                  : const Color(0x33FBBF24),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isGivingSide
                                  ? '⚠ Даёт квартал сопернику'
                                  : '★ Соберёт ваш квартал!',
                              style: TextStyle(
                                color: isGivingSide
                                    ? AppTheme.dangerLight
                                    : AppTheme.amberLight,
                                fontSize: 10.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline_rounded,
                color: isSelected ? accent : Colors.white38,
                size: 21,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Clear, detailed visual summary at the bottom of the Trade Sheet showing
  /// the exact items you give vs receive, their total values, AI feedback, and quick removal (`×`).
  Widget _buildBottomDealSummaryDock(
    BuildContext context, {
    required GameViewModel vm,
    required Player me,
    required Player partner,
    required TradeOffer? draftOffer,
    required bool canSubmit,
    required bool hasAnySelection,
  }) {
    final giveVal = _calculateBundleNominalValue(
      tileIndices: _offeredTiles,
      cash: _offeredCash,
      jailCards: _offeredJailCards,
    );
    final takeVal = _calculateBundleNominalValue(
      tileIndices: _requestedTiles,
      cash: _requestedCash,
      jailCards: _requestedJailCards,
    );
    final diff = takeVal - giveVal;

    String statusHintText;
    Color statusHintColor = AppTheme.mutedText;
    if (!hasAnySelection) {
      statusHintText =
          'Отметьте участки, деньги или карты юриста сверху — они появятся в таблице обмена ниже.';
    } else if (draftOffer != null && draftOffer.isPureCashOnly) {
      statusHintText =
          'Нельзя менять только деньги на деньги — добавьте хотя бы один участок или карту юриста.';
      statusHintColor = AppTheme.amberLight;
    } else if (partner.isBot && draftOffer != null && canSubmit) {
      final botEval = vm.evaluateTradeForBot(partner.id, draftOffer);
      if (botEval.accepted) {
        statusHintText =
            'Прогноз ИИ: ${partner.name} считает сделку выгодной и готов её подписать!';
        statusHintColor = AppTheme.emeraldLight;
      } else {
        statusHintText = 'Прогноз ИИ: ${botEval.reason}';
        statusHintColor = AppTheme.amberLight;
      }
    } else {
      final diffLabel = diff == 0
          ? 'Равноценный обмен по номиналу'
          : (diff > 0
              ? 'Разница по номиналу: +$diff млн в вашу пользу'
              : 'Разница по номиналу: $diff млн (вы доплачиваете)');
      statusHintText = diffLabel;
      statusHintColor =
          diff >= 0 ? AppTheme.emeraldLight : AppTheme.goldLight;
    }

    final submitLabel = canSubmit
        ? (_isCounterMode
            ? 'Отправить встречное предложение (${partner.name})'
            : 'Предложить сделку игроку ${partner.name}')
        : (draftOffer != null && draftOffer.isPureCashOnly
            ? 'Добавьте участок или карту юриста'
            : 'Выберите активы для обмена');

    return Container(
      padding: EdgeInsets.fromLTRB(14, hasAnySelection ? 6 : 10, 14, 12),
      decoration: const BoxDecoration(
        color: Color(0xFF0A1424),
        border: Border(
          top: BorderSide(color: AppTheme.subtleBorder, width: 1.3),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black54,
            blurRadius: 18,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasAnySelection && (giveVal + takeVal) > 0) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 4,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: max(1, giveVal),
                      child: Container(color: _giveAccent),
                    ),
                    Expanded(
                      flex: max(1, takeVal),
                      child: Container(color: _takeAccent),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 3),
          ],
          // Header of summary table
          Row(
            children: <Widget>[
              const Icon(
                Icons.receipt_long_rounded,
                size: 15,
                color: AppTheme.goldLight,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'УСЛОВИЯ СДЕЛКИ (НАЖМИТЕ × ЧТОБЫ УБРАТЬ ПУНКТ)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: AppTheme.goldLight,
                  ),
                ),
              ),
              if (hasAnySelection)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _clearAllSelections,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      'Очистить всё',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.dangerLight,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: hasAnySelection ? 4 : 7),
          // Two explicit visual columns: YOU GIVE vs YOU RECEIVE
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _buildDetailedSummaryColumn(
                    directionIcon: Icons.north_east_rounded,
                    headerTitle: 'ВЫ ОТДАЁТЕ',
                    partySubtitle: 'игроку ${partner.name}',
                    accent: _giveAccent,
                    totalValue: giveVal,
                    tileIndices: _offeredTiles.toList()..sort(),
                    cash: _offeredCash,
                    jailCards: _offeredJailCards,
                    emptyText: 'Ничего не отдаёте\n(0 млн)',
                    onTapEmptyArea: () => setState(() => _activeSideTab = 0),
                    onRemoveTile: (idx) =>
                        setState(() => _offeredTiles.remove(idx)),
                    onClearCash: () => setState(() => _offeredCash = 0),
                    onClearJailCards: () =>
                        setState(() => _offeredJailCards = 0),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Center(
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceElevated,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Icon(
                        Icons.swap_horiz_rounded,
                        size: 16,
                        color: AppTheme.goldLight,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _buildDetailedSummaryColumn(
                    directionIcon: Icons.south_west_rounded,
                    headerTitle: 'ВЫ ЗАБИРАЕТЕ',
                    partySubtitle: 'у ${partner.name}',
                    accent: _takeAccent,
                    totalValue: takeVal,
                    tileIndices: _requestedTiles.toList()..sort(),
                    cash: _requestedCash,
                    jailCards: _requestedJailCards,
                    emptyText: 'Ничего не просите\n(0 млн)',
                    onTapEmptyArea: () => setState(() => _activeSideTab = 1),
                    onRemoveTile: (idx) =>
                        setState(() => _requestedTiles.remove(idx)),
                    onClearCash: () => setState(() => _requestedCash = 0),
                    onClearJailCards: () =>
                        setState(() => _requestedJailCards = 0),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: hasAnySelection ? 4 : 7),
          // Plain-language deal status / AI evaluation hint
          Text(
            statusHintText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.4,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: statusHintColor,
            ),
          ),
          const SizedBox(height: 8),
          GameActionButton(
            label: submitLabel,
            icon: _isCounterMode
                ? Icons.swap_calls_rounded
                : Icons.send_rounded,
            variant: _isCounterMode
                ? GameButtonVariant.amber
                : GameButtonVariant.emerald,
            expand: true,
            onPressed: canSubmit && draftOffer != null
                ? () {
                    Navigator.of(context).pop();
                    if (_isCounterMode) {
                      vm.counterActiveTrade(draftOffer);
                    } else {
                      vm.proposeTrade(draftOffer);
                    }
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedSummaryColumn({
    required IconData directionIcon,
    required String headerTitle,
    required String partySubtitle,
    required Color accent,
    required int totalValue,
    required List<int> tileIndices,
    required int cash,
    required int jailCards,
    required String emptyText,
    required VoidCallback onTapEmptyArea,
    required ValueChanged<int> onRemoveTile,
    required VoidCallback onClearCash,
    required VoidCallback onClearJailCards,
  }) {
    final isEmpty = tileIndices.isEmpty && cash <= 0 && jailCards <= 0;

    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTapEmptyArea,
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: isEmpty
                ? Colors.white12
                : accent.withValues(alpha: 0.55),
            width: isEmpty ? 1.0 : 1.4,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Top bar: Title + Total nominal sum
            Row(
              children: <Widget>[
                Icon(directionIcon, size: 13, color: accent),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    headerTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$totalValue млн',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              partySubtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppTheme.mutedText,
              ),
            ),
            const SizedBox(height: 6),
            if (isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  emptyText,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.25,
                    color: Colors.white38,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 88),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: <Widget>[
                      if (cash > 0)
                        _RemovableSummaryChip(
                          leadingColor: accent,
                          leadingIcon: Icons.payments_rounded,
                          label: '$cash млн',
                          onRemove: onClearCash,
                        ),
                      if (jailCards > 0)
                        _RemovableSummaryChip(
                          leadingColor: const Color(0xFFC084FC),
                          leadingIcon: Icons.gavel_rounded,
                          label: 'Юрист ×$jailCards',
                          onRemove: onClearJailCards,
                        ),
                      for (final idx in tileIndices)
                        _RemovableSummaryChip(
                          leadingColor:
                              widget.viewModel.tiles[idx].group?.color ??
                                  AppTheme.goldLight,
                          label: widget.viewModel.tiles[idx].shortName,
                          onRemove: () => onRemoveTile(idx),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SideSwitchTabCard extends StatelessWidget {
  const _SideSwitchTabCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.selected,
    required this.onTap,
    this.countBadge,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;
  final String? countBadge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.18)
                : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : Colors.white12,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                icon,
                size: 18,
                color: selected ? accent : AppTheme.mutedText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w900,
                        color: selected ? AppTheme.ivory : AppTheme.mutedText,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.6,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              if (countBadge != null) ...<Widget>[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    countBadge!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF041322),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RemovableSummaryChip extends StatelessWidget {
  const _RemovableSummaryChip({
    required this.leadingColor,
    required this.label,
    required this.onRemove,
    this.leadingIcon,
  });

  final Color leadingColor;
  final IconData? leadingIcon;
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onRemove,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: leadingColor.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (leadingIcon != null)
              Icon(leadingIcon, size: 11.5, color: leadingColor)
            else
              Container(
                width: 7,
                height: 11,
                decoration: BoxDecoration(
                  color: leadingColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            const SizedBox(width: 4.5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ivory,
                ),
              ),
            ),
            const SizedBox(width: 3),
            const Icon(
              Icons.close_rounded,
              size: 12,
              color: Colors.white54,
            ),
          ],
        ),
      ),
    );
  }
}

/// Live overlay shown on the board when a trade offer is awaiting response.
class IncomingTradeOverlayCard extends StatelessWidget {
  const IncomingTradeOverlayCard({
    super.key,
    required this.viewModel,
  });

  final GameViewModel viewModel;

  int _bundleValue(List<int> tileIndices, int cash, int jailCards) {
    var sum = cash + jailCards * 50;
    for (final idx in tileIndices) {
      final tile = viewModel.tiles[idx];
      final st = viewModel.propertyStateOf(idx);
      sum += st.isMortgaged ? tile.mortgageValue : tile.price;
    }
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    final offer = viewModel.activeTradeOffer;
    if (offer == null) return const SizedBox.shrink();

    final proposer = viewModel.playerById(offer.proposerId);
    final recipient = viewModel.playerById(offer.recipientId);
    if (proposer == null || recipient == null) return const SizedBox.shrink();

    final canRespond = viewModel.canRespondToActiveTrade;
    final canCancel = viewModel.canCancelActiveTrade;

    final offeredVal = _bundleValue(
      offer.offeredTileIndices,
      offer.offeredCash,
      offer.offeredJailCards,
    );
    final requestedVal = _bundleValue(
      offer.requestedTileIndices,
      offer.requestedCash,
      offer.requestedJailCards,
    );

    final isCounter = offer.counterRound > 0;
    final headerAccent =
        isCounter ? AppTheme.amberLight : AppTheme.emeraldLight;
    final hasAnyMortgagedTile = offer.offeredTileIndices
            .any((idx) => viewModel.propertyStateOf(idx).isMortgaged) ||
        offer.requestedTileIndices
            .any((idx) => viewModel.propertyStateOf(idx).isMortgaged);

    // Phrase clearly from the responding player's perspective when canRespond!
    final firstTitle = canRespond
        ? 'ВЫ ПОЛУЧИТЕ от ${proposer.name}:'
        : '${proposer.name} отдаёт:';
    final secondTitle = canRespond
        ? 'ВЫ ОТДАДИТЕ игроку ${proposer.name}:'
        : '${recipient.name} отдаёт взамен:';

    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          child: GlassPanel(
            highlighted: true,
            accentColor: headerAccent,
            padding: const EdgeInsets.all(14),
            borderRadius: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      isCounter
                          ? Icons.swap_calls_rounded
                          : Icons.handshake_rounded,
                      color: headerAccent,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isCounter
                            ? 'ВСТРЕЧНОЕ ПРЕДЛОЖЕНИЕ #${offer.counterRound}'
                            : 'ПРЕДЛОЖЕНИЕ СДЕЛКИ',
                        style: TextStyle(
                          color: headerAccent,
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${proposer.name} ⇄ ${recipient.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                _buildOfferBundleBox(
                  title: firstTitle,
                  directionIcon: Icons.south_west_rounded,
                  accent: AppTheme.emeraldLight,
                  totalValue: offeredVal,
                  tileIndices: offer.offeredTileIndices,
                  cash: offer.offeredCash,
                  jailCards: offer.offeredJailCards,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 3),
                  child: Icon(
                    Icons.swap_vert_rounded,
                    color: AppTheme.goldLight,
                    size: 20,
                  ),
                ),
                _buildOfferBundleBox(
                  title: secondTitle,
                  directionIcon: Icons.north_east_rounded,
                  accent: const Color(0xFFFB923C),
                  totalValue: requestedVal,
                  tileIndices: offer.requestedTileIndices,
                  cash: offer.requestedCash,
                  jailCards: offer.requestedJailCards,
                ),
                if (hasAnyMortgagedTile) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.amberLight.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.amberLight.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Text(
                      'Заложенный актив: получатель выберет выкуп (+10%) или комиссию 10%.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.amberLight,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (canRespond)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: GameActionButton(
                              label: 'Отклонить',
                              icon: Icons.close_rounded,
                              variant: GameButtonVariant.danger,
                              onPressed: viewModel.declineActiveTrade,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GameActionButton(
                              label: 'Подписать',
                              icon: Icons.check_rounded,
                              variant: GameButtonVariant.emerald,
                              onPressed: viewModel.acceptActiveTrade,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GameActionButton(
                        label: 'Встречное предложение',
                        icon: Icons.swap_calls_rounded,
                        variant: GameButtonVariant.amber,
                        expand: true,
                        onPressed: () => showTradeBuilderSheet(
                          context,
                          viewModel: viewModel,
                          counterToOffer: offer,
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.2),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                recipient.isBot
                                    ? '${recipient.name} (ИИ) оценивает выгоду сделки...'
                                    : 'Ожидание ответа игрока ${recipient.name}...',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canCancel && !recipient.isBot) ...<Widget>[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: viewModel.cancelActiveTrade,
                          child: const Text('Отозвать предложение'),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOfferBundleBox({
    required String title,
    required IconData directionIcon,
    required Color accent,
    required int totalValue,
    required List<int> tileIndices,
    required int cash,
    required int jailCards,
  }) {
    final isEmpty = tileIndices.isEmpty && cash <= 0 && jailCards <= 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.bgDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(directionIcon, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  'Сумма: $totalValue млн',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (isEmpty)
            const Text(
              'Ничего (0 млн)',
              style: TextStyle(fontSize: 12.5, color: Colors.white54),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                if (cash > 0)
                  _pill(
                    icon: Icons.payments_rounded,
                    label: '$cash млн',
                    color: accent,
                  ),
                if (jailCards > 0)
                  _pill(
                    icon: Icons.gavel_rounded,
                    label: 'Карта юриста ×$jailCards',
                    color: const Color(0xFFC084FC),
                  ),
                for (final idx in tileIndices)
                  _pill(
                    swatchColor:
                        viewModel.tiles[idx].group?.color ?? AppTheme.goldLight,
                    label: viewModel.propertyStateOf(idx).isMortgaged
                        ? '${viewModel.tiles[idx].name} (Залог • 10%: ${viewModel.tiles[idx].mortgageTransferFee} млн)'
                        : '${viewModel.tiles[idx].name} (${viewModel.tiles[idx].price} млн)',
                    color:
                        viewModel.tiles[idx].group?.color ?? AppTheme.goldLight,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _pill({
    IconData? icon,
    Color? swatchColor,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (swatchColor != null)
            Container(
              width: 8,
              height: 13,
              decoration: BoxDecoration(
                color: swatchColor,
                borderRadius: BorderRadius.circular(2),
              ),
            )
          else if (icon != null)
            Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
