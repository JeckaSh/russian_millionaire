import 'package:flutter/material.dart';

import '../../../../domain/models/board_tile.dart';
import '../../../core/app_theme.dart';
import '../view_models/game_view_model.dart';

class AuctionOverlayCard extends StatelessWidget {
  const AuctionOverlayCard({
    super.key,
    required this.viewModel,
  });

  final GameViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final auction = viewModel.auctionState;
    if (auction == null) return const SizedBox.shrink();

    final tile = viewModel.tiles[auction.tileIndex];
    final leader = viewModel.playerById(auction.highestBidderId);
    final activeBidder = viewModel.activeAuctionBidder;
    final canBidNow = viewModel.canControlAuctionTurn;
    final headerColor = tile.group?.color ?? const Color(0xFF1E3A8A);
    final baseBid = auction.currentBid;

    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFF59E0B), width: 2.4),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Colors.black54,
                  blurRadius: 26,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x26F59E0B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.gavel_rounded,
                            size: 16,
                            color: Color(0xFFFBBF24),
                          ),
                          SizedBox(width: 6),
                          Text(
                            'ГОРОДСКОЙ АУКЦИОН',
                            style: TextStyle(
                              color: Color(0xFFFBBF24),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Deed header card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: headerColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (tile.group != null)
                        Text(
                          tile.group!.title.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      Text(
                        tile.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _deedSubtitle(tile),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Current bid scoreboard
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDark,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'ТЕКУЩАЯ СТАВКА',
                              style: TextStyle(
                                color: AppTheme.mutedText,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              baseBid > 0 ? '$baseBid млн' : 'От 10 млн',
                              style: const TextStyle(
                                color: Color(0xFFFBBF24),
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'Номинал: ${tile.price} млн • В торгах: ${auction.participantIds.length - auction.passedIds.length}',
                              style: const TextStyle(
                                color: AppTheme.mutedText,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (leader != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: leader.color.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: leader.color),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              CircleAvatar(
                                radius: 9,
                                backgroundColor: leader.color,
                                child: Icon(
                                  leader.token.icon,
                                  size: 11,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 115),
                                child: Text(
                                  leader.name,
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
                        )
                      else
                        const Text(
                          'Нет ставок',
                          style: TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Participants status chips
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final pid in auction.participantIds)
                      _buildBidderBadge(
                        pid: pid,
                        isPassed: auction.passedIds.contains(pid),
                        isCurrent: auction.currentBidderId == pid,
                        isLeader: auction.highestBidderId == pid,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (canBidNow && activeBidder != null) ...<Widget>[
                  Text(
                    'Ваш ход на торгах: ${activeBidder.name} (баланс: ${activeBidder.cash} млн)',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.goldLight,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      for (final step in const <int>[10, 50, 100]) ...<Widget>[
                        if (step != 10) const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: activeBidder.cash >=
                                    (baseBid <= 0 ? step : baseBid + step)
                                ? () =>
                                    viewModel.placeAuctionBid(increment: step)
                                : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFF59E0B),
                              foregroundColor: const Color(0xFF0F172A),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 11,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  '+$step млн',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '${baseBid <= 0 ? step : baseBid + step} млн',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: viewModel.passAuction,
                    icon: const Icon(Icons.pan_tool_outlined, size: 17),
                    label: const Text('Пас (выйти из торгов)'),
                  ),
                ] else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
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
                            'Решение принимает ${activeBidder?.name ?? "участник"}...',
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

  String _deedSubtitle(BoardTile tile) {
    if (tile.type == TileType.street && tile.rents.isNotEmpty) {
      return 'Госцена: ${tile.price} млн • Базовая аренда: ${tile.rents.first} млн (монополия ${tile.rents.first * 2} млн)';
    }
    return 'Госцена: ${tile.price} млн • Залог: ${tile.mortgageValue} млн';
  }

  Widget _buildBidderBadge({
    required String pid,
    required bool isPassed,
    required bool isCurrent,
    required bool isLeader,
  }) {
    final player = viewModel.playerById(pid);
    if (player == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isPassed
            ? Colors.white10
            : (isCurrent
                ? player.color.withValues(alpha: 0.28)
                : AppTheme.surfaceElevated),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isPassed
              ? Colors.white12
              : (isCurrent
                  ? const Color(0xFFFBBF24)
                  : (isLeader ? player.color : Colors.white24)),
          width: isCurrent ? 1.8 : 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CircleAvatar(
            radius: 6,
            backgroundColor: isPassed ? Colors.grey : player.color,
          ),
          const SizedBox(width: 5),
          Text(
            isPassed ? '${player.name} (пас)' : '${player.name} • ${player.cash} млн',
            style: TextStyle(
              fontSize: 11,
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
              color: isPassed ? Colors.white38 : AppTheme.ivory,
              decoration: isPassed ? TextDecoration.lineThrough : null,
            ),
          ),
        ],
      ),
    );
  }
}
