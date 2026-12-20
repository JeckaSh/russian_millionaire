import 'package:flutter/material.dart';

import '../../../../domain/models/trade_and_auction_models.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';

/// Modal board overlay presented whenever a player receives a mortgaged
/// property via trade or debtor bankruptcy (classic Monopoly 10% rule).
class MortgageTransferOverlayCard extends StatelessWidget {
  const MortgageTransferOverlayCard({
    super.key,
    required this.viewModel,
  });

  final GameViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final transfer = viewModel.activeMortgageTransfer;
    final owner = viewModel.activeMortgageTransferPlayer;
    if (transfer == null || owner == null) return const SizedBox.shrink();

    final tile = viewModel.tiles[transfer.tileIndex];
    final groupColor = tile.group?.color ?? AppTheme.goldLight;
    final total = viewModel.mortgageTransferBatchTotal;
    final step = viewModel.currentMortgageTransferStep;
    final canControl = viewModel.canControlMortgageTransfer;
    final canAffordUnmortgage = owner.cash >= tile.unmortgageCost;

    final sourceCaption = transfer.source == MortgageTransferSource.trade
        ? 'Получено по сделке'
        : 'Перешло от обанкротившегося должника';

    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          child: GlassPanel(
            highlighted: true,
            accentColor: AppTheme.amberLight,
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    const Icon(
                      Icons.account_balance_rounded,
                      color: AppTheme.amberLight,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        total > 1
                            ? 'ПЕРЕДАЧА ЗАЛОГА ($step ИЗ $total)'
                            : 'ПЕРЕДАЧА ЗАЛОЖЕННОГО УЧАСТКА',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.amberLight,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Новый владелец: ${owner.name} • Баланс: ${owner.cash} млн',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ivory,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sourceCaption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.8,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 12),
                // Property summary card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDark,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: groupColor.withValues(alpha: 0.65),
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 11,
                        height: 44,
                        decoration: BoxDecoration(
                          color: groupColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              tile.name,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Госцена: ${tile.price} млн • Залог: ${tile.mortgageValue} млн • Комиссия 10%: ${tile.mortgageTransferFee} млн',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Text(
                    'По классическим правилам «Русского Миллионера» при получении заложенного участка выберите одно из двух:\n'
                    '• Выкупить сразу за ${tile.unmortgageCost} млн (${tile.mortgageValue} + 10%) — залог снимется и рента заработает сразу.\n'
                    '• Оставить в залоге, уплатив банку только 10% комиссии (${tile.mortgageTransferFee} млн) сейчас (позже выкуп снова составит ${tile.unmortgageCost} млн).',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppTheme.ivory,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (canControl) ...<Widget>[
                  GameActionButton(
                    label: canAffordUnmortgage
                        ? 'Выкупить сразу (-${tile.unmortgageCost} млн)'
                        : 'Не хватает на полный выкуп (${tile.unmortgageCost} млн)',
                    icon: Icons.lock_open_rounded,
                    variant: GameButtonVariant.emerald,
                    expand: true,
                    onPressed: canAffordUnmortgage
                        ? () => viewModel.resolvePendingMortgageTransfer(
                              unmortgageNow: true,
                            )
                        : null,
                  ),
                  const SizedBox(height: 8),
                  GameActionButton(
                    label:
                        'Оставить в залоге • комиссия 10% (-${tile.mortgageTransferFee} млн)',
                    icon: Icons.percent_rounded,
                    variant: GameButtonVariant.amber,
                    expand: true,
                    onPressed: () => viewModel.resolvePendingMortgageTransfer(
                      unmortgageNow: false,
                    ),
                  ),
                ] else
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
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            owner.isBot
                                ? '${owner.name} (ИИ) принимает решение по залогу...'
                                : 'Ожидание решения игрока ${owner.name}...',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
