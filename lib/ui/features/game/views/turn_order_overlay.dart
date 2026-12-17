import 'package:flutter/material.dart';

import '../../../../domain/models/player.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';

class TurnOrderOverlayCard extends StatelessWidget {
  const TurnOrderOverlayCard({
    super.key,
    required this.viewModel,
  });

  final GameViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final st = viewModel.rollOffState;
    if (st == null) return const SizedBox.shrink();

    final isComplete = st.isComplete;
    final activeRoller = viewModel.activeRollOffPlayer;
    final canRollNow = viewModel.canControlRollOffTurn;
    final accent = isComplete
        ? AppTheme.amberLight
        : (st.round > 1 ? AppTheme.amberLight : AppTheme.gold);

    final orderedPlayers = isComplete
        ? <Player>[
            for (final id in st.finalOrderIds)
              if (viewModel.playerById(id) != null) viewModel.playerById(id)!,
          ]
        : viewModel.players;

    final badgeLabel = isComplete
        ? 'ОЧЕРЁДНОСТЬ ОПРЕДЕЛЕНА'
        : (st.round > 1
            ? 'ПЕРЕБРОС НИЧЬЕЙ • РАУНД ${st.round}'
            : 'ЖЕРЕБЬЁВКА ОЧЕРЁДНОСТИ ХОДОВ');

    final subtitleText = isComplete
        ? '1-м начинает ${orderedPlayers.isNotEmpty ? orderedPlayers.first.name : ""}'
        : (st.round > 1
            ? 'Дополнительный бросок между участниками с одинаковой суммой'
            : 'Каждый игрок бросает кубики — у кого сумма выше, тот ходит раньше');

    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: GlassPanel(
            highlighted: true,
            accentColor: accent,
            padding: const EdgeInsets.all(16),
            borderRadius: 22,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 4.5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: accent.withValues(alpha: 0.6)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          isComplete
                              ? Icons.emoji_events_rounded
                              : Icons.casino_rounded,
                          size: 15,
                          color: accent,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.9,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitleText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isComplete ? 15.5 : 12.6,
                    fontWeight: isComplete ? FontWeight.w900 : FontWeight.w700,
                    color: isComplete ? AppTheme.ivory : AppTheme.mutedText,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < orderedPlayers.length; i++)
                  _buildPlayerRollRow(
                    player: orderedPlayers[i],
                    rankNumber: isComplete ? i + 1 : null,
                    isActiveRoller:
                        !isComplete && orderedPlayers[i].id == st.activeRollerId,
                    isPendingInRound: !isComplete &&
                        st.pendingRollerIds.contains(orderedPlayers[i].id),
                    rolls: st.rollsByPlayer[orderedPlayers[i].id] ??
                        const <int>[],
                    lastDiceText: st.lastDiceTextByPlayer[orderedPlayers[i].id],
                  ),
                const SizedBox(height: 10),
                if (isComplete)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.emeraldLight.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.emeraldLight.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.play_circle_fill_rounded,
                          color: AppTheme.emeraldLight,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Переход к первому ходу партии...',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: AppTheme.ivory,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (canRollNow && activeRoller != null)
                  GameActionButton(
                    label: st.round > 1
                        ? 'Перебросить кубики (${activeRoller.name})'
                        : 'Бросить на очерёдность (${activeRoller.name})',
                    icon: Icons.casino_rounded,
                    variant: st.round > 1
                        ? GameButtonVariant.amber
                        : GameButtonVariant.primary,
                    expand: true,
                    onPressed: viewModel.rollForTurnOrder,
                  )
                else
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
                            st.isRolling
                                ? 'Бросаем кубики (${activeRoller?.name ?? ""})...'
                                : 'Очередь броска: ${activeRoller?.name ?? "участник"}'
                                    '${activeRoller?.isBot == true ? " (ИИ)" : ""}...',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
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

  Widget _buildPlayerRollRow({
    required Player player,
    required int? rankNumber,
    required bool isActiveRoller,
    required bool isPendingInRound,
    required List<int> rolls,
    required String? lastDiceText,
  }) {
    final Color rankColor = switch (rankNumber) {
      1 => AppTheme.amberLight,
      2 => const Color(0xFFCBD5E1),
      3 => const Color(0xFFFB923C),
      _ => AppTheme.goldLight,
    };

    String statusLabel;
    Color statusColor;
    if (isActiveRoller) {
      statusLabel = rolls.isNotEmpty
          ? '${rolls.join(" → ")} • бросает...'
          : 'Бросает сейчас';
      statusColor = AppTheme.goldLight;
    } else if (isPendingInRound) {
      statusLabel = rolls.isNotEmpty
          ? '${rolls.join(" → ")} • ждёт переброса'
          : 'Ожидает броска';
      statusColor = AppTheme.mutedText;
    } else if (rolls.length > 1) {
      statusLabel = 'Броски: ${rolls.join(" → ")}';
      statusColor = AppTheme.emeraldLight;
    } else if (lastDiceText != null) {
      statusLabel = '🎲 $lastDiceText';
      statusColor = AppTheme.goldLight;
    } else {
      statusLabel = '—';
      statusColor = AppTheme.mutedText;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isActiveRoller
            ? player.color.withValues(alpha: 0.22)
            : (rankNumber == 1
                ? AppTheme.amberLight.withValues(alpha: 0.14)
                : AppTheme.surfaceElevated),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isActiveRoller
              ? AppTheme.goldLight
              : (rankNumber == 1
                  ? AppTheme.amberLight.withValues(alpha: 0.6)
                  : Colors.white12),
          width: (isActiveRoller || rankNumber == 1) ? 1.7 : 1.0,
        ),
      ),
      child: Row(
        children: <Widget>[
          if (rankNumber != null) ...<Widget>[
            Container(
              width: 34,
              padding: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(
                color: rankColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: rankColor.withValues(alpha: 0.6)),
              ),
              alignment: Alignment.center,
              child: Text(
                '$rankNumber-й',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: rankColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          CircleAvatar(
            radius: 13.5,
            backgroundColor: player.color,
            child: Icon(player.token.icon, size: 15, color: Colors.white),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '${player.name}${player.isBot ? " (ИИ)" : ""}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13.2,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: statusColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
