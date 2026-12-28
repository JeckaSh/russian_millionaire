import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/custom_board_service.dart';
import '../../../../data/services/local_auth_database.dart';
import '../../../../data/services/settings_service.dart';
import '../../../../domain/models/player.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import 'rules_guide_sheet.dart';

class SettingsView extends StatefulWidget {
  const SettingsView({
    super.key,
    required this.settingsService,
    this.authDatabase,
    this.customBoardService,
    required this.onBack,
  });

  final SettingsService settingsService;
  final LocalAuthDatabase? authDatabase;
  final CustomBoardService? customBoardService;
  final VoidCallback onBack;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final TextEditingController _nicknameController;
  bool _savedBannerVisible = false;

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController(
      text: widget.settingsService.nickname,
    );
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  void _handleBack() {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    widget.onBack();
  }

  Future<void> _saveNickname() async {
    await widget.settingsService.setNickname(_nicknameController.text);
    if (!mounted) return;
    _nicknameController.text = widget.settingsService.nickname;
    setState(() {
      _savedBannerVisible = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 64),
        content: Text(
          'Никнейм «${widget.settingsService.nickname}» сохранён',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _exportProfileJson() async {
    final payload = <String, dynamic>{
      'version': 1,
      'profile': widget.settingsService.exportProfilePayload(),
      if (widget.customBoardService != null)
        'customBoards': widget.customBoardService!.exportBoardsJson(),
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);
    await Clipboard.setData(ClipboardData(text: jsonStr));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16, 0, 16, 64),
        content: Text('Резервная копия профиля и полей скопирована в буфер (JSON)'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _showImportDialog() async {
    final ctrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceCard,
        title: const Text('Импорт профиля (JSON)'),
        content: TextField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Вставьте JSON, полученный при экспорте',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Импортировать'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (raw == null || raw.trim().isEmpty) return;

    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid root');
      }
      final profile = decoded['profile'];
      if (profile is Map<String, dynamic>) {
        await widget.settingsService.importProfilePayload(profile);
        _nicknameController.text = widget.settingsService.nickname;
      }
      var boardsCount = 0;
      final boards = decoded['customBoards'];
      if (boards is List && widget.customBoardService != null) {
        boardsCount = await widget.customBoardService!.importBoardsJson(boards);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 64),
          content: Text(
            'Профиль импортирован${boardsCount > 0 ? ' (полей: $boardsCount)' : ''}',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 64),
          content: Text('Не удалось прочитать JSON-файл профиля.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppTheme.screenBackdropDecoration,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListenableBuilder(
                listenable: widget.settingsService,
                builder: (context, _) {
                  final selectedToken = widget.settingsService.preferredToken;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            IconButton.filledTonal(
                              tooltip: 'Назад в главное меню',
                              onPressed: _handleBack,
                              style: IconButton.styleFrom(
                                backgroundColor: AppTheme.surfaceElevated,
                                foregroundColor: AppTheme.ivory,
                              ),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Настройки',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    'Профиль игрока, фишка и статистика',
                                    style: TextStyle(
                                      fontSize: 11.8,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => showRulesGuideSheet(context),
                              icon: const Icon(
                                Icons.menu_book_rounded,
                                size: 17,
                              ),
                              label: const Text('Правила'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GlassPanel(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color:
                                          AppTheme.gold.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: AppTheme.gold
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Icon(
                                      selectedToken.icon,
                                      color: AppTheme.goldLight,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        const Text(
                                          'Профиль игрока',
                                          style: TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          'Сейчас: ${widget.settingsService.nickname} • Фишка «${selectedToken.label}»',
                                          style: const TextStyle(
                                            color: AppTheme.goldLight,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _nicknameController,
                                maxLength: 22,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _saveNickname(),
                                onChanged: (_) {
                                  if (_savedBannerVisible) {
                                    setState(() => _savedBannerVisible = false);
                                  }
                                },
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                                decoration: InputDecoration(
                                  labelText: 'Ваш никнейм',
                                  hintText: 'Например, Инвестор Бельский',
                                  counterText: '',
                                  isDense: true,
                                  prefixIcon: const Icon(Icons.person_rounded),
                                  suffixIcon: IconButton(
                                    tooltip: 'Очистить',
                                    onPressed: () {
                                      _nicknameController.clear();
                                      setState(
                                        () => _savedBannerVisible = false,
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      size: 19,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              GameActionButton(
                                label: 'Сохранить никнейм',
                                icon: Icons.check_rounded,
                                variant: GameButtonVariant.primary,
                                compact: true,
                                expand: true,
                                onPressed: _saveNickname,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        GlassPanel(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.token_rounded,
                                    color: AppTheme.goldLight,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Фишка по умолчанию',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              GridView.count(
                                crossAxisCount: 3,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                                childAspectRatio: 2.75,
                                children: <Widget>[
                                  for (final tk in TokenKind.values)
                                    _TokenChoiceTile(
                                      token: tk,
                                      selected: tk == selectedToken,
                                      onTap: () => widget.settingsService
                                          .setPreferredToken(tk),
                                    ),
                                ],
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Divider(height: 1, color: Colors.white12),
                              ),
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.videocam_rounded,
                                    color: AppTheme.goldLight,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          'Кинематографичная камера',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          'Наезд на Бизнес-центры ★, ренту ≥ 300 млн и торги',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: widget.settingsService
                                        .cinematicCameraEnabled,
                                    activeThumbColor: AppTheme.goldLight,
                                    activeTrackColor:
                                        AppTheme.gold.withValues(alpha: 0.42),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged: widget.settingsService
                                        .setCinematicCameraEnabled,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.view_in_ar_rounded,
                                    color: AppTheme.goldLight,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          'Настольный 2.5D-ракурс (Switch)',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          'Объёмная перспектива поля на игровом столе',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: widget.settingsService
                                        .tabletop25DEnabled,
                                    activeThumbColor: AppTheme.goldLight,
                                    activeTrackColor:
                                        AppTheme.gold.withValues(alpha: 0.42),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged: widget.settingsService
                                        .setTabletop25DEnabled,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.volume_up_rounded,
                                    color: AppTheme.goldLight,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Звук и виброотклик',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: widget.settingsService.soundEnabled,
                                    activeThumbColor: AppTheme.goldLight,
                                    activeTrackColor:
                                        AppTheme.gold.withValues(alpha: 0.42),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged:
                                        widget.settingsService.setSoundEnabled,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.tips_and_updates_rounded,
                                    color: AppTheme.goldLight,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Подсказки для новичков',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: widget.settingsService.hintsEnabled,
                                    activeThumbColor: AppTheme.goldLight,
                                    activeTrackColor:
                                        AppTheme.gold.withValues(alpha: 0.42),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged:
                                        widget.settingsService.setHintsEnabled,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        GlassPanel(
                          padding: const EdgeInsets.all(12),
                          accentColor: AppTheme.amberLight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.insights_rounded,
                                    color: AppTheme.amberLight,
                                    size: 19,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Личная статистика профиля',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  if (widget.settingsService.matchesPlayed > 0)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: widget
                                          .settingsService.resetProfileStats,
                                      child: const Text(
                                        'Сбросить',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppTheme.mutedText,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: _ProfileStatTile(
                                      icon: Icons.sports_esports_rounded,
                                      accent: AppTheme.goldLight,
                                      value:
                                          '${widget.settingsService.matchesPlayed}',
                                      label: 'Сыграно матчей',
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: _ProfileStatTile(
                                      icon: Icons.emoji_events_rounded,
                                      accent: AppTheme.amberLight,
                                      value:
                                          '${widget.settingsService.matchesWon} (${widget.settingsService.winRatePercent}%)',
                                      label: 'Побед',
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: _ProfileStatTile(
                                      icon: Icons.trending_up_rounded,
                                      accent: AppTheme.emeraldLight,
                                      value:
                                          '${widget.settingsService.highestNetWorth} млн',
                                      label: 'Рекордный капитал',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (widget.authDatabase?.currentUser != null) ...<Widget>[
                          GlassPanel(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: <Widget>[
                                const Icon(
                                  Icons.verified_user_rounded,
                                  color: AppTheme.emerald,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const Text(
                                        'Аккаунт',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppTheme.mutedText,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        widget.authDatabase!.currentUser!.email,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      widget.authDatabase!.logout(),
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 17,
                                    color: AppTheme.dangerLight,
                                  ),
                                  label: const Text(
                                    'Выйти',
                                    style: TextStyle(
                                      color: AppTheme.dangerLight,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _exportProfileJson,
                                icon: const Icon(Icons.upload_rounded, size: 17),
                                label: const Text('Экспорт JSON'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _showImportDialog,
                                icon:
                                    const Icon(Icons.download_rounded, size: 17),
                                label: const Text('Импорт JSON'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GameActionButton(
                          label: 'Вернуться в главное меню',
                          icon: Icons.arrow_back_rounded,
                          variant: GameButtonVariant.secondary,
                          compact: true,
                          expand: true,
                          onPressed: _handleBack,
                        ),
                        const SizedBox(height: 10),
                        const Center(
                          child: Text(
                            'Русский Миллионер • Версия 0.0.17',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileStatTile extends StatelessWidget {
  const _ProfileStatTile({
    required this.icon,
    required this.accent,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color accent;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: 0.32)),
      ),
      child: Column(
        children: <Widget>[
          Icon(icon, color: accent, size: 18),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppTheme.mutedText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TokenChoiceTile extends StatelessWidget {
  const _TokenChoiceTile({
    required this.token,
    required this.selected,
    required this.onTap,
  });

  final TokenKind token;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.gold.withValues(alpha: 0.20)
                : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.gold : Colors.white12,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                token.icon,
                size: 18,
                color: selected ? AppTheme.goldLight : AppTheme.mutedText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  token.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: selected ? AppTheme.ivory : AppTheme.mutedText,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: AppTheme.goldLight,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
