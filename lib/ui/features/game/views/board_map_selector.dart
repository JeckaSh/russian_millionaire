import 'package:flutter/material.dart';

import '../../../../domain/models/board_art_resolver.dart';
import '../../../../domain/models/custom_board_map.dart';
import '../../../../domain/models/game_board_map.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';

/// Category step shown before choosing a concrete board map in Single-Player
/// and Multiplayer setup ("Классические поля" vs "Пользовательские поля").
class BoardCategorySelector extends StatelessWidget {
  const BoardCategorySelector({
    super.key,
    required this.customBoardsCount,
    required this.onSelectClassic,
    required this.onSelectCustom,
  });

  final int customBoardsCount;
  final VoidCallback onSelectClassic;
  final VoidCallback onSelectCustom;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MenuModeCardButton(
          title: 'Классические поля',
          subtitle: 'Готовые города игры: Город Белый и Москва (40 клеток)',
          icon: Icons.location_city_rounded,
          accentColor: AppTheme.gold,
          badgeText: '2 ПОЛЯ',
          isPrimaryHero: true,
          onPressed: onSelectClassic,
        ),
        const SizedBox(height: 12),
        MenuModeCardButton(
          title: 'Пользовательские поля',
          subtitle: customBoardsCount > 0
              ? 'Сгенерированные вами поля ($customBoardsCount)'
              : 'Поля из Генератора полей (пока 0)',
          icon: Icons.auto_awesome_rounded,
          accentColor: AppTheme.amberLight,
          badgeText: customBoardsCount > 0 ? '$customBoardsCount ШТ.' : 'ПУСТО',
          onPressed: onSelectCustom,
        ),
      ],
    );
  }
}

/// List of user-created custom boards with selection and empty-state prompt.
class CustomBoardListSelector extends StatelessWidget {
  const CustomBoardListSelector({
    super.key,
    required this.boards,
    required this.selectedCustomBoardId,
    required this.onBoardSelected,
    this.onOpenConstructor,
  });

  final List<CustomBoardMap> boards;
  final String? selectedCustomBoardId;
  final ValueChanged<CustomBoardMap> onBoardSelected;
  final VoidCallback? onOpenConstructor;

  @override
  Widget build(BuildContext context) {
    if (boards.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'Пользовательские поля ещё не созданы. Откройте «Генератор полей» в главном меню, введите ключевые слова и создайте свой город.',
              style: TextStyle(
                fontSize: 12.6,
                height: 1.38,
                color: AppTheme.mutedText,
              ),
            ),
            if (onOpenConstructor != null) ...<Widget>[
              const SizedBox(height: 12),
              GameActionButton(
                label: 'Открыть Генератор полей',
                icon: Icons.auto_awesome_rounded,
                variant: GameButtonVariant.amber,
                compact: true,
                expand: true,
                onPressed: onOpenConstructor,
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final board in boards) ...<Widget>[
          _CustomBoardTile(
            board: board,
            selected: board.id == selectedCustomBoardId,
            onTap: () => onBoardSelected(board),
          ),
          if (board != boards.last) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _CustomBoardTile extends StatelessWidget {
  const _CustomBoardTile({
    required this.board,
    required this.selected,
    required this.onTap,
  });

  final CustomBoardMap board;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.gold.withValues(alpha: 0.18)
                : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppTheme.gold : Colors.white24,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.amberLight.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  resolveBoardCenterArtAssetPath(
                    boardId: board.baseTemplateId,
                    customBoard: board,
                  ),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.design_services_rounded,
                    color: AppTheme.amberLight,
                    size: 26,
                  ),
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
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.ivory,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      board.regionSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.8,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_off_rounded,
                size: 24,
                color: selected ? AppTheme.goldLight : Colors.white24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Board map picker shown when creating a single-player/local match or an
/// online multiplayer room. Currently `Город Белый` is playable and `Москва`
/// is displayed as an interactive "coming soon" stub.
class BoardMapSelector extends StatelessWidget {
  const BoardMapSelector({
    super.key,
    required this.selectedBoardId,
    required this.onBoardSelected,
    this.expanded = false,
  });

  final GameBoardId selectedBoardId;
  final ValueChanged<GameBoardId> onBoardSelected;

  /// Large vertical cards with descriptions (dedicated board-selection step).
  final bool expanded;

  void _handlePresetTap(BuildContext context, GameBoardPreset preset) {
    if (!preset.isAvailable) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          duration: const Duration(seconds: 2),
          content: Text(
            'Игровое поле «${preset.cityTitle}» находится в разработке — пока доступен «Город Белый».',
          ),
        ),
      );
      return;
    }
    onBoardSelected(preset.id);
  }

  @override
  Widget build(BuildContext context) {
    if (expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final preset in GameBoardPreset.all) ...<Widget>[
            _BoardPresetTile(
              preset: preset,
              selected: selectedBoardId == preset.id,
              expanded: true,
              onTap: () => _handlePresetTap(context, preset),
            ),
            if (preset != GameBoardPreset.all.last) const SizedBox(height: 10),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text(
          'Игровое поле',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppTheme.goldLight,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _BoardPresetTile(
                preset: GameBoardPreset.bely,
                selected: selectedBoardId == GameBoardId.bely,
                onTap: () => _handlePresetTap(context, GameBoardPreset.bely),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _BoardPresetTile(
                preset: GameBoardPreset.moscow,
                selected: selectedBoardId == GameBoardId.moscow,
                onTap: () => _handlePresetTap(context, GameBoardPreset.moscow),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BoardPresetTile extends StatelessWidget {
  const _BoardPresetTile({
    required this.preset,
    required this.selected,
    required this.onTap,
    this.expanded = false,
  });

  final GameBoardPreset preset;
  final bool selected;
  final VoidCallback onTap;
  final bool expanded;

  Widget _buildExpanded() {
    final available = preset.isAvailable;
    final accent = available ? AppTheme.goldLight : AppTheme.mutedText;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.gold.withValues(alpha: 0.18)
                : AppTheme.surfaceElevated
                    .withValues(alpha: available ? 1.0 : 0.6),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? AppTheme.gold
                  : (available ? Colors.white24 : Colors.white12),
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: (available ? AppTheme.gold : Colors.white)
                      .withValues(alpha: available ? 0.18 : 0.06),
                  borderRadius: BorderRadius.circular(15),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  resolveBoardCenterArtAssetPath(boardId: preset.id),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      Icon(preset.icon, size: 30, color: accent),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            preset.cityTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: available
                                  ? AppTheme.ivory
                                  : AppTheme.mutedText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: available
                                ? AppTheme.emeraldLight.withValues(alpha: 0.18)
                                : AppTheme.amberLight.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            preset.badgeLabel,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              color: available
                                  ? AppTheme.emeraldLight
                                  : AppTheme.amberLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      preset.regionSubtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.goldLight,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      preset.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.8,
                        height: 1.3,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                available
                    ? (selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_off_rounded)
                    : Icons.lock_outline_rounded,
                size: 24,
                color: available
                    ? (selected ? AppTheme.goldLight : Colors.white24)
                    : AppTheme.amberLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (expanded) return _buildExpanded();
    final available = preset.isAvailable;
    final borderColor = selected
        ? AppTheme.gold
        : (available ? Colors.white24 : Colors.white12);
    final bgColor = selected
        ? AppTheme.gold.withValues(alpha: 0.18)
        : AppTheme.surfaceElevated.withValues(alpha: available ? 1.0 : 0.65);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: borderColor,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    preset.icon,
                    size: 17,
                    color: selected
                        ? AppTheme.goldLight
                        : (available ? AppTheme.ivory : AppTheme.mutedText),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: available
                            ? AppTheme.emeraldLight.withValues(alpha: 0.18)
                            : AppTheme.amberLight.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        preset.badgeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 9.2,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                          color: available
                              ? AppTheme.emeraldLight
                              : AppTheme.amberLight,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    available
                        ? (selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_off_rounded)
                        : Icons.lock_outline_rounded,
                    size: 15.5,
                    color: available
                        ? (selected ? AppTheme.goldLight : Colors.white24)
                        : AppTheme.amberLight,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                preset.cityTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.2,
                  fontWeight: FontWeight.w900,
                  color: available ? AppTheme.ivory : AppTheme.mutedText,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                preset.regionSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.8,
                  color: AppTheme.mutedText.withValues(
                    alpha: available ? 0.95 : 0.72,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
