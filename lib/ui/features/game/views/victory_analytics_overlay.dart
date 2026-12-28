import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../domain/models/match_analytics_models.dart';
import '../../../../domain/models/player.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';

class VictoryAnalyticsOverlay extends StatefulWidget {
  const VictoryAnalyticsOverlay({
    super.key,
    required this.viewModel,
    required this.onReturnToMainMenu,
    this.onSaveCustomBoard,
  });

  final GameViewModel viewModel;
  final VoidCallback onReturnToMainMenu;
  final Future<void> Function()? onSaveCustomBoard;

  @override
  State<VictoryAnalyticsOverlay> createState() =>
      _VictoryAnalyticsOverlayState();
}

class _VictoryAnalyticsOverlayState extends State<VictoryAnalyticsOverlay> {
  bool _savedBoard = false;

  GameViewModel get viewModel => widget.viewModel;
  VoidCallback get onReturnToMainMenu => widget.onReturnToMainMenu;

  String _describeBreakawayInsight(
    List<NetWorthRoundPoint> history,
    Player? winner,
  ) {
    if (winner == null || history.length < 2) {
      return 'Итоговый подсчёт капитала по окончании партии';
    }
    int? tookLeadRound;
    for (var i = 1; i < history.length; i++) {
      final point = history[i];
      final winnerVal = point.netWorthByPlayer[winner.id] ?? 0;
      final strictlyAhead = point.netWorthByPlayer.entries.every(
        (e) => e.key == winner.id || winnerVal > e.value,
      );
      if (strictlyAhead) {
        tookLeadRound ??= point.round;
      } else {
        tookLeadRound = null;
      }
    }
    if (tookLeadRound != null) {
      return '${winner.name} окончательно вырвался в лидеры с $tookLeadRound-го круга';
    }
    return 'Упорная борьба за лидерство до финального круга';
  }

  @override
  Widget build(BuildContext context) {
    final winner = viewModel.winner;
    final ranked = List<Player>.of(viewModel.players)
      ..sort(
        (a, b) => viewModel
            .calculateNetWorth(b.id)
            .compareTo(viewModel.calculateNetWorth(a.id)),
      );
    final history = viewModel.netWorthHistory;
    final topStreet = viewModel.mostProfitableStreet;

    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: GlassPanel(
            highlighted: true,
            accentColor: AppTheme.amberLight,
            padding: const EdgeInsets.all(18),
            borderRadius: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppTheme.amberLight.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.amberLight.withValues(alpha: 0.6),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.emoji_events_rounded,
                      color: AppTheme.amberLight,
                      size: 35,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'ПОБЕДИТЕЛЬ • ${viewModel.activeBoardTitle.toUpperCase()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                    color: AppTheme.amberLight,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  winner?.name ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ivory,
                  ),
                ),
                if (ranked.length >= 2) ...<Widget>[
                  const SizedBox(height: 12),
                  _SwitchWinnerPodium(
                    ranked: ranked,
                    netWorthOf: viewModel.calculateNetWorth,
                  ),
                ],
                const SizedBox(height: 12),
                // Net worth dynamics chart card
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDark.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.ssid_chart_rounded,
                            size: 17,
                            color: AppTheme.goldLight,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Динамика капитала по кругам',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.ivory,
                              ),
                            ),
                          ),
                          Text(
                            'Кругов: ${viewModel.turnNumber}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.goldLight,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _describeBreakawayInsight(history, winner),
                        style: const TextStyle(
                          fontSize: 11.2,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: <Widget>[
                          for (final p in ranked)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: p.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  p.name,
                                  style: const TextStyle(
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.ivory,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 128,
                        width: double.infinity,
                        child: NetWorthHistoryChart(
                          players: ranked,
                          points: history,
                          winnerId: winner?.id,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Most profitable street card
                _buildMostProfitableStreetCard(topStreet),
                const SizedBox(height: 10),
                // Final player standings
                for (var i = 0; i < ranked.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: i == 0
                          ? AppTheme.amberLight.withValues(alpha: 0.14)
                          : AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: i == 0
                            ? AppTheme.amberLight.withValues(alpha: 0.45)
                            : Colors.white10,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        Text(
                          '${i + 1}. ',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: ranked[i].color,
                          child: Icon(
                            ranked[i].token.icon,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ranked[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          '${viewModel.calculateNetWorth(ranked[i].id)} млн',
                          style: const TextStyle(
                            color: AppTheme.goldLight,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                if (widget.onSaveCustomBoard != null) ...<Widget>[
                  GameActionButton(
                    label: _savedBoard
                        ? 'Поле сохранено в «Мои поля»'
                        : 'Сохранить поле «${viewModel.customBoard!.cityTitle}» к себе',
                    icon: _savedBoard
                        ? Icons.bookmark_added_rounded
                        : Icons.bookmark_add_outlined,
                    variant: GameButtonVariant.secondary,
                    expand: true,
                    onPressed: _savedBoard
                        ? null
                        : () async {
                            await widget.onSaveCustomBoard!.call();
                            if (!mounted) return;
                            setState(() => _savedBoard = true);
                          },
                  ),
                  const SizedBox(height: 8),
                ],
                GameActionButton(
                  label: 'В главное меню',
                  icon: Icons.replay_rounded,
                  variant: GameButtonVariant.primary,
                  expand: true,
                  onPressed: onReturnToMainMenu,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMostProfitableStreetCard(MostProfitableStreetSummary? summary) {
    final accent = summary?.tile.group?.color ?? AppTheme.emeraldLight;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: summary != null
              ? accent.withValues(alpha: 0.55)
              : Colors.white12,
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.trending_up_rounded,
              color: accent,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'САМАЯ ПРИБЫЛЬНАЯ УЛИЦА ПАРТИИ',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summary != null
                      ? '${summary.tile.name}${summary.owner != null ? " • ${summary.owner!.name}" : ""}'
                      : 'Арендные платежи за партию не взимались',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ivory,
                  ),
                ),
              ],
            ),
          ),
          if (summary != null) ...<Widget>[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.emeraldLight.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '+${summary.totalRentCollected} млн',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.emeraldLight,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class NetWorthHistoryChart extends StatelessWidget {
  const NetWorthHistoryChart({
    super.key,
    required this.players,
    required this.points,
    this.winnerId,
  });

  final List<Player> players;
  final List<NetWorthRoundPoint> points;
  final String? winnerId;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _NetWorthChartPainter(
        players: players,
        points: points,
        winnerId: winnerId,
      ),
    );
  }
}

class _NetWorthChartPainter extends CustomPainter {
  const _NetWorthChartPainter({
    required this.players,
    required this.points,
    this.winnerId,
  });

  final List<Player> players;
  final List<NetWorthRoundPoint> points;
  final String? winnerId;

  @override
  void paint(Canvas canvas, Size size) {
    if (players.isEmpty || size.width <= 20 || size.height <= 20) return;

    final effectivePoints = points.isNotEmpty
        ? points
        : <NetWorthRoundPoint>[
            NetWorthRoundPoint(
              round: 1,
              netWorthByPlayer: <String, int>{
                for (final p in players) p.id: 1500,
              },
            ),
          ];

    var maxWorth = 1500;
    for (final pt in effectivePoints) {
      for (final val in pt.netWorthByPlayer.values) {
        if (val > maxWorth) maxWorth = val;
      }
    }
    // Round ceiling up to a clean 500 млн step
    final yMax = max(1500, ((maxWorth + 499) ~/ 500) * 500);

    const leftPad = 42.0;
    const rightPad = 8.0;
    const topPad = 8.0;
    const bottomPad = 18.0;
    final plotW = max(10.0, size.width - leftPad - rightPad);
    final plotH = max(10.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..strokeWidth = 1.0;

    // Draw 3 horizontal reference lines (0, mid, yMax)
    final yTicks = <int>[0, yMax ~/ 2, yMax];
    for (final tick in yTicks) {
      final frac = tick / yMax;
      final y = topPad + plotH * (1.0 - frac);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotW, y), gridPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: '$tick',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 5, y - tp.height / 2));
    }

    // X-axis labels (first & last round)
    final firstRound = effectivePoints.first.round;
    final lastRound = effectivePoints.last.round;
    void drawXLabel(String label, double x, Alignment align) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = align == Alignment.centerLeft
          ? x
          : (align == Alignment.centerRight ? x - tp.width : x - tp.width / 2);
      tp.paint(canvas, Offset(dx, topPad + plotH + 4));
    }

    drawXLabel('Кр. $firstRound', leftPad, Alignment.centerLeft);
    if (effectivePoints.length > 1) {
      drawXLabel('Кр. $lastRound', leftPad + plotW, Alignment.centerRight);
    }

    // Draw each player's trajectory (draw winner last so it sits on top)
    final drawOrder = List<Player>.of(players)
      ..sort((a, b) {
        if (a.id == winnerId) return 1;
        if (b.id == winnerId) return -1;
        return 0;
      });

    for (final player in drawOrder) {
      final isWinner = player.id == winnerId;
      final path = Path();
      final coords = <Offset>[];

      final count = effectivePoints.length;
      for (var i = 0; i < count; i++) {
        final x = count == 1
            ? leftPad + plotW / 2
            : leftPad + (plotW * i) / (count - 1);
        final val = (effectivePoints[i].netWorthByPlayer[player.id] ?? 0)
            .clamp(0, yMax);
        final y = topPad + plotH * (1.0 - (val / yMax));
        final pt = Offset(x, y);
        coords.add(pt);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }

      if (coords.length >= 2) {
        if (isWinner) {
          final glowPaint = Paint()
            ..color = player.color.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas.drawPath(path, glowPaint);
        }

        final linePaint = Paint()
          ..color = player.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = isWinner ? 2.6 : 1.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, linePaint);
      }

      final dotPaint = Paint()..color = player.color;
      final dotStep = coords.length <= 12 ? 1 : (coords.length ~/ 8);
      for (var i = 0; i < coords.length; i++) {
        if (i == 0 || i == coords.length - 1 || i % dotStep == 0) {
          canvas.drawCircle(coords[i], isWinner ? 3.2 : 2.3, dotPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NetWorthChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.players != players ||
        oldDelegate.winnerId != winnerId;
  }
}

class _SwitchWinnerPodium extends StatelessWidget {
  const _SwitchWinnerPodium({
    required this.ranked,
    required this.netWorthOf,
  });

  final List<Player> ranked;
  final int Function(String playerId) netWorthOf;

  @override
  Widget build(BuildContext context) {
    final p1 = ranked[0];
    final p2 = ranked[1];
    final p3 = ranked.length >= 3 ? ranked[2] : null;

    Widget buildSlot(Player p, int place, double barHeight, Color medal) {
      return Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircleAvatar(
              radius: place == 1 ? 18 : 15,
              backgroundColor: p.color,
              child: Icon(
                p.token.icon,
                color: Colors.white,
                size: place == 1 ? 19 : 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: place == 1 ? 12 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '${netWorthOf(p.id)} млн',
              style: const TextStyle(
                fontSize: 10,
                color: AppTheme.mutedText,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              height: barHeight,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    medal.withValues(alpha: 0.38),
                    medal.withValues(alpha: 0.14),
                  ],
                ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                ),
                border: Border.all(color: medal.withValues(alpha: 0.6)),
              ),
              child: Text(
                '#$place',
                style: TextStyle(
                  fontSize: place == 1 ? 15 : 13,
                  fontWeight: FontWeight.w900,
                  color: medal,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      decoration: BoxDecoration(
        color: AppTheme.bgDark.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          buildSlot(p2, 2, 34, const Color(0xFFCBD5E1)),
          const SizedBox(width: 8),
          buildSlot(p1, 1, 48, const Color(0xFFFBBF24)),
          if (p3 != null) ...<Widget>[
            const SizedBox(width: 8),
            buildSlot(p3, 3, 26, const Color(0xFFFB923C)),
          ],
        ],
      ),
    );
  }
}
