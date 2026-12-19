import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';
import '../view_models/game_view_model.dart';

/// Compact pass-and-play turn handoff banner (`2.7`) displayed between human
/// players in «На одном устройстве» mode so neighbors at the table do not
/// accidentally roll the dice for the next person.
class TurnHandoffOverlayCard extends StatelessWidget {
  const TurnHandoffOverlayCard({
    super.key,
    required this.viewModel,
  });

  final GameViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final actor = viewModel.currentPlayer;
    if (actor == null || !viewModel.awaitingTurnHandoff) {
      return const SizedBox.shrink();
    }

    return Material(
      color: Colors.black.withValues(alpha: 0.46),
      child: InkWell(
        onTap: viewModel.confirmTurnHandoff,
        splashColor: actor.color.withValues(alpha: 0.14),
        highlightColor: Colors.transparent,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 410),
              child: GlassPanel(
                highlighted: true,
                accentColor: actor.color,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                borderRadius: 22,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: actor.color.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: actor.color.withValues(alpha: 0.55),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.devices_rounded,
                            size: 14,
                            color: AppTheme.goldLight,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'ПЕРЕДАЧА УСТРОЙСТВА',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: AppTheme.goldLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: actor.color,
                          child: Icon(
                            actor.token.icon,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Ход переходит к игроку ${actor.name}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  height: 1.2,
                                  color: AppTheme.ivory,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Нажмите, когда готовы • Баланс: ${actor.cash} млн',
                                style: const TextStyle(
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GameActionButton(
                      label: 'Готов — начать ход (${actor.name})',
                      icon: Icons.touch_app_rounded,
                      variant: GameButtonVariant.primary,
                      compact: true,
                      expand: true,
                      onPressed: viewModel.confirmTurnHandoff,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
