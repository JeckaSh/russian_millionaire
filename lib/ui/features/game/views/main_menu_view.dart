import 'package:flutter/material.dart';

import '../../../../data/services/pwa_install_service.dart';
import '../../../../data/services/settings_service.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import 'pwa_install_sheet.dart';
import 'rules_guide_sheet.dart';

class MainMenuView extends StatelessWidget {
  const MainMenuView({
    super.key,
    required this.settingsService,
    required this.pwaService,
    required this.hasSavedSession,
    required this.onSinglePlayer,
    required this.onMultiplayer,
    required this.onOpenConstructor,
    required this.onOpenSettings,
    this.onResumeSession,
  });

  final SettingsService settingsService;
  final PwaInstallService pwaService;
  final bool hasSavedSession;
  final VoidCallback onSinglePlayer;
  final VoidCallback onMultiplayer;
  final VoidCallback onOpenConstructor;
  final VoidCallback onOpenSettings;
  final VoidCallback? onResumeSession;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppTheme.screenBackdropDecoration,
        child: Stack(
          children: <Widget>[
            // Ambient decorative glows
            Positioned(
              top: -90,
              left: -60,
              child: IgnorePointer(
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        AppTheme.gold.withValues(alpha: 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -110,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        AppTheme.emeraldLight.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 18,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 470),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _buildBrandCrest(),
                        const SizedBox(height: 14),
                        _buildProfilePill(),
                        const SizedBox(height: 20),
                        GlassPanel(
                          padding: const EdgeInsets.all(16),
                          borderRadius: 24,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (hasSavedSession &&
                                  onResumeSession != null) ...<Widget>[
                                MenuModeCardButton(
                                  title: 'Продолжить партию',
                                  subtitle:
                                      'Вернуться к сохранённой игре, вашим активам и сделкам',
                                  icon: Icons.play_circle_fill_rounded,
                                  accentColor: AppTheme.emeraldLight,
                                  badgeText: 'СОХРАНЕНО',
                                  isPrimaryHero: true,
                                  onPressed: onResumeSession,
                                ),
                                const SizedBox(height: 12),
                              ],
                              MenuModeCardButton(
                                title: 'Одиночная игра',
                                subtitle:
                                    'Вы против 1–5 ботов ИИ на выбранном городе',
                                icon: Icons.sports_esports_rounded,
                                accentColor: AppTheme.gold,
                                badgeText: hasSavedSession &&
                                        onResumeSession == null
                                    ? 'ПАРТИЯ'
                                    : 'ИИ',
                                isPrimaryHero: !(hasSavedSession &&
                                    onResumeSession != null),
                                onPressed: onSinglePlayer,
                              ),
                              const SizedBox(height: 12),
                              MenuModeCardButton(
                                title: 'Сетевая игра',
                                subtitle:
                                    'На одном устройстве или через Интернет по коду',
                                icon: Icons.public_rounded,
                                accentColor: const Color(0xFF2DD4BF),
                                badgeText: '2–6 ИГРОКОВ',
                                onPressed: onMultiplayer,
                              ),
                              const SizedBox(height: 12),
                              MenuModeCardButton(
                                title: 'Генератор полей',
                                subtitle:
                                    'Создавайте свои поля по ключевым словам и стилю',
                                icon: Icons.auto_awesome_rounded,
                                accentColor: AppTheme.amberLight,
                                badgeText: 'СВОЁ ПОЛЕ',
                                onPressed: onOpenConstructor,
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: GameActionButton(
                                      label: 'Настройки',
                                      icon: Icons.tune_rounded,
                                      variant: GameButtonVariant.secondary,
                                      onPressed: onOpenSettings,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: GameActionButton(
                                      label: 'Правила',
                                      icon: Icons.menu_book_rounded,
                                      variant: GameButtonVariant.secondary,
                                      onPressed: () =>
                                          showRulesGuideSheet(context),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildFeatureHighlightsStrip(),
                        ListenableBuilder(
                          listenable: pwaService,
                          builder: (context, _) {
                            if (!pwaService.shouldShowInstallPrompt) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: _buildCompactPwaCard(context),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandCrest() {
    return Column(
      children: <Widget>[
        Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: <Widget>[
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF1E3A5F), Color(0xFF0E1D33)],
                ),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppTheme.gold, width: 2.6),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: AppTheme.gold.withValues(alpha: 0.25),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                  const BoxShadow(
                    color: Colors.black54,
                    blurRadius: 18,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.location_city_rounded,
                size: 46,
                color: AppTheme.goldLight,
              ),
            ),
            Positioned(
              bottom: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B192C),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.gold, width: 1.4),
                ),
                child: const Text(
                  '★ МЛН',
                  style: TextStyle(
                    fontSize: 10.2,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                    color: AppTheme.goldLight,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const Text(
          'РУССКИЙ МИЛЛИОНЕР',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.8,
            color: AppTheme.ivory,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Настольная бизнес-стратегия • Города России',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppTheme.mutedText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildProfilePill() {
    return ListenableBuilder(
      listenable: settingsService,
      builder: (context, _) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onOpenSettings,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0x4D7DD3FC), width: 1.2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppTheme.gold.withValues(alpha: 0.22),
                    child: Icon(
                      settingsService.preferredToken.icon,
                      size: 16,
                      color: AppTheme.goldLight,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Игрок: ${settingsService.nickname}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppTheme.ivory,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (settingsService.matchesPlayed > 0) ...<Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.amberLight.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.amberLight.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        '🏆 ${settingsService.matchesWon}/${settingsService.matchesPlayed}',
                        style: const TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.amberLight,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.edit_rounded,
                          size: 12,
                          color: AppTheme.goldLight,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Профиль',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.goldLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFeatureHighlightsStrip() {
    const items = <(IconData, String)>[
      (Icons.map_rounded, '40 локаций'),
      (Icons.gavel_rounded, 'Аукционы'),
      (Icons.handshake_rounded, 'Сделки'),
      (Icons.devices_rounded, '2–6 игроков'),
    ];

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: <Widget>[
        for (final (icon, label) in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 13.5, color: AppTheme.goldLight),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCompactPwaCard(BuildContext context) {
    final direct = pwaService.canPromptInstall;
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 18,
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppTheme.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.install_mobile_rounded,
              color: AppTheme.goldLight,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Установить на телефон (PWA)',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                Text(
                  direct
                      ? 'Полноэкранный режим в одно нажатие'
                      : 'Быстрый запуск с главного экрана Android / iOS',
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
            label: direct ? 'Установить' : 'Как?',
            compact: true,
            variant: GameButtonVariant.secondary,
            onPressed: () => showPwaInstallGuideSheet(context, pwaService),
          ),
        ],
      ),
    );
  }
}
