import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';

void showRulesGuideSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.82,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (context, scrollController) {
          return SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
                  child: Column(
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          const CircleAvatar(
                            radius: 20,
                            backgroundColor: Color(0x2638BDF8),
                            child: Icon(
                              Icons.menu_book_rounded,
                              color: AppTheme.goldLight,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Правила и механики игры',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  'Краткий справочник «Белый: Монополия»',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Закрыть',
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Colors.white12),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    children: const <Widget>[
                      _RuleSectionCard(
                        icon: Icons.emoji_events_rounded,
                        accent: AppTheme.gold,
                        title: 'Жеребьёвка ходов и цель партии',
                        description:
                            'В начале каждой партии все участники бросают кубики, чтобы определить очерёдность ходов (1-й, 2-й и т.д.; при ничьей проводится переброс). Каждый начинает с 1500 млн и получает +200 млн за круг через «Въезд в Белый».',
                      ),
                      SizedBox(height: 10),
                      _RuleSectionCard(
                        icon: Icons.apartment_rounded,
                        accent: AppTheme.emeraldLight,
                        title: 'Кварталы, филиалы и пул города (32 / 12)',
                        description:
                            'Собрав все улицы одного цвета, вы удваиваете базовую аренду (×2) и открываете равномерное строительство: до 4 филиалов и Бизнес-центра ★ на 5-м уровне. В городе действует классический резерв: 32 филиала и 12 бизнес-центров.',
                      ),
                      SizedBox(height: 10),
                      _RuleSectionCard(
                        icon: Icons.gavel_rounded,
                        accent: AppTheme.amberLight,
                        title: 'Живые аукционы',
                        description:
                            'Если игрок отказывается покупать свободную локацию по госцене (или не хватает наличных), она сразу выставляется на открытый аукцион от 10 млн. Любой участник может перебить ставку (+10 млн, +50 млн, +100 млн) и выгодно забрать объект!',
                      ),
                      SizedBox(height: 10),
                      _RuleSectionCard(
                        icon: Icons.handshake_rounded,
                        accent: Color(0xFFA78BFA),
                        title: 'Сделки и обмен активами',
                        description:
                            'В свой ход нажмите «Сделка / Обмен» (или откройте карточку соперника), чтобы обменяться незастроенными участками, наличными и картами помощи юриста. Умный ИИ оценивает стратегическую выгоду и сам предлагает сделки.',
                      ),
                      SizedBox(height: 10),
                      _RuleSectionCard(
                        icon: Icons.local_police_rounded,
                        accent: AppTheme.dangerLight,
                        title: 'Отдел полиции, залоги и долги',
                        description:
                            'Выйти из Отдела полиции можно по дублю, штрафу 50 млн или карте юриста. Любой незастроенный актив можно заложить за 50% цены (выкуп +10%). При нехватке денег используйте «Авто-погашение» или продайте филиалы.',
                      ),
                      SizedBox(height: 10),
                      _RuleSectionCard(
                        icon: Icons.public_rounded,
                        accent: Color(0xFF2DD4BF),
                        title: 'Сетевая игра до 6 человек и тайм-аут 60 сек',
                        description:
                            'Создайте комнату в разделе «Сетевая игра» (от 2 до 6 мест) и передайте друзьям 6-значный код. Если в свой ход игрок не проявляет активности в течение 60 секунд, он автоматически исключается из комнаты, а управление его активами переходит ИИ.',
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                  decoration: const BoxDecoration(
                    color: AppTheme.surfaceCard,
                    border: Border(top: BorderSide(color: Colors.white12)),
                  ),
                  child: GameActionButton(
                    label: 'Понятно, к игре',
                    icon: Icons.check_rounded,
                    variant: GameButtonVariant.primary,
                    expand: true,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _RuleSectionCard extends StatelessWidget {
  const _RuleSectionCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(14),
      borderRadius: 16,
      accentColor: accent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: accent.withValues(alpha: 0.45)),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: AppTheme.ivory,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12.6,
                    height: 1.38,
                    color: AppTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
