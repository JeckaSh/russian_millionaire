import 'package:flutter/material.dart';

import '../../../../domain/models/game_board_map.dart';
import '../../../core/app_theme.dart';

/// Board map picker shown when creating a single-player/local match or an
/// online multiplayer room. Currently `Город Белый` is playable and `Москва`
/// is displayed as an interactive "coming soon" stub.
class BoardMapSelector extends StatelessWidget {
  const BoardMapSelector({
    super.key,
    required this.selectedBoardId,
    required this.onBoardSelected,
  });

  final GameBoardId selectedBoardId;
  final ValueChanged<GameBoardId> onBoardSelected;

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
  });

  final GameBoardPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
