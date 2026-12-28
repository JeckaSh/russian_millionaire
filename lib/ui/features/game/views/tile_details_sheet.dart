import 'package:flutter/material.dart';

import '../../../../domain/models/board_tile.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';

void showTileDetailsSheet(
  BuildContext context, {
  required GameViewModel viewModel,
  required int tileIndex,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          return TileDetailsContent(
            viewModel: viewModel,
            tileIndex: tileIndex,
            isBottomSheet: true,
          );
        },
      );
    },
  );
}

class TileDetailsContent extends StatelessWidget {
  const TileDetailsContent({
    super.key,
    required this.viewModel,
    required this.tileIndex,
    this.isBottomSheet = false,
  });

  final GameViewModel viewModel;
  final int tileIndex;
  final bool isBottomSheet;

  @override
  Widget build(BuildContext context) {
    final tile = viewModel.tiles[tileIndex];
    final state = viewModel.propertyStateOf(tileIndex);
    final owner = viewModel.playerById(state.ownerId);
    final isHumanTurn = viewModel.canControlCurrentTurn;

    final canBuild = isHumanTurn && viewModel.canBuildOn(tileIndex);
    final canSell = isHumanTurn && viewModel.canSellBuildingOn(tileIndex);
    final canMortgage = isHumanTurn && viewModel.canMortgage(tileIndex);
    final canUnmortgage = isHumanTurn && viewModel.canUnmortgage(tileIndex);

    final headerColor = tile.group?.color ?? const Color(0xFF1E3A5F);

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (isBottomSheet)
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                Color.lerp(headerColor, Colors.white, 0.12)!,
                headerColor,
                Color.lerp(headerColor, Colors.black, 0.22)!,
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1.5,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Colors.black38,
                blurRadius: 12,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (tile.group != null)
                    Expanded(
                      child: Text(
                        tile.group!.title.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                  if (state.level > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        state.level >= 5
                            ? '★ БИЗНЕС-ЦЕНТР'
                            : '🏠 ФИЛИАЛОВ: ${state.level}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                tile.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (tile.isPurchasable)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Стоимость: ${tile.price} млн • Залог: ${tile.mortgageValue} млн',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(Icons.location_on_rounded,
                  color: AppTheme.goldLight, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tile.historyNote,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 13,
                    height: 1.38,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (tile.isPurchasable) ...<Widget>[
          const SizedBox(height: 12),
          _buildOwnershipRow(owner?.name, owner?.color, state),
          const SizedBox(height: 10),
          _buildRentSchedule(tile, state),
          if (canBuild || canSell || canMortgage || canUnmortgage) ...<Widget>[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (canBuild)
                  GameActionButton(
                    label: state.level == 4
                        ? 'Бизнес-центр (-${tile.houseCost} млн)'
                        : 'Филиал (-${tile.houseCost} млн)',
                    icon: Icons.domain_add_rounded,
                    variant: GameButtonVariant.emerald,
                    compact: true,
                    onPressed: () => viewModel.buildStructure(tileIndex),
                  ),
                if (canSell)
                  GameActionButton(
                    label: 'Продать (+${tile.houseCost ~/ 2} млн)',
                    icon: Icons.sell_outlined,
                    variant: GameButtonVariant.secondary,
                    compact: true,
                    onPressed: () => viewModel.sellStructure(tileIndex),
                  ),
                if (canMortgage)
                  GameActionButton(
                    label: 'Заложить (+${tile.mortgageValue} млн)',
                    icon: Icons.lock_outline_rounded,
                    variant: GameButtonVariant.amber,
                    compact: true,
                    onPressed: () => viewModel.mortgageProperty(tileIndex),
                  ),
                if (canUnmortgage)
                  GameActionButton(
                    label: 'Выкупить (-${tile.unmortgageCost} млн)',
                    icon: Icons.lock_open_rounded,
                    variant: GameButtonVariant.primary,
                    compact: true,
                    onPressed: () => viewModel.unmortgageProperty(tileIndex),
                  ),
              ],
            ),
          ],
        ],
        if (isBottomSheet) ...<Widget>[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Закрыть'),
            ),
          ),
        ],
      ],
    );

    if (!isBottomSheet) {
      return body;
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        child: body,
      ),
    );
  }

  Widget _buildOwnershipRow(
    String? ownerName,
    Color? ownerColor,
    PropertyState state,
  ) {
    final statusText = ownerName == null
        ? 'Свободно (доступно к покупке)'
        : state.isMortgaged
            ? 'Владелец: $ownerName (В ЗАЛОГЕ)'
            : state.level == 5
                ? 'Владелец: $ownerName • Бизнес-центр'
                : state.level > 0
                    ? 'Владелец: $ownerName • Филиалов: ${state.level}'
                    : 'Владелец: $ownerName';

    return Row(
      children: <Widget>[
        CircleAvatar(
          radius: 7,
          backgroundColor: ownerColor ?? Colors.white30,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            statusText,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRentSchedule(BoardTile tile, PropertyState state) {
    if (tile.type == TileType.street) {
      final labels = <String>[
        'Базовая аренда (монополия ×2)',
        'С 1 филиалом',
        'С 2 филиалами',
        'С 3 филиалами',
        'С 4 филиалами',
        'Бизнес-центр ★',
      ];
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: <Widget>[
            for (var i = 0; i < tile.rents.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 12.5,
                        color: state.level == i
                            ? AppTheme.goldLight
                            : AppTheme.mutedText,
                        fontWeight: state.level == i
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                    Text(
                      i == 0
                          ? '${tile.rents[i]} / ${tile.rents[i] * 2} млн'
                          : '${tile.rents[i]} млн',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: state.level == i
                            ? AppTheme.goldLight
                            : AppTheme.ivory,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 12, color: Colors.white12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text(
                  'Открытие филиала',
                  style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText),
                ),
                Text(
                  '${tile.houseCost} млн',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text(
                  'Городской резерв застройки',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.mutedText),
                ),
                Text(
                  'Фил. ${viewModel.availableCityBranches}/${GameViewModel.maxCityBranches} • '
                  'БЦ ${viewModel.availableCityCenters}/${GameViewModel.maxCityCenters}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.goldLight,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (tile.type == TileType.transport) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Тариф за транспортные узлы Белого: 1 узел — 25 млн • 2 узла — 50 млн • 3 узла — 100 млн • все 4 узла — 200 млн.',
          style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'Тариф сервисной сети: 4× от суммы кубиков (если 1 сеть) или 10× от суммы кубиков (если обе сети у одного владельца).',
        style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText),
      ),
    );
  }
}
