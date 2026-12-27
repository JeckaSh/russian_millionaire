import 'package:flutter/material.dart';

import '../../../../domain/models/game_rules_config.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';

class GameRulesCard extends StatelessWidget {
  const GameRulesCard({
    super.key,
    required this.rules,
    required this.onChanged,
  });

  final GameRulesConfig rules;
  final ValueChanged<GameRulesConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.bolt_rounded, size: 17, color: AppTheme.amberLight),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Режим и правила партии',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final mode in QuickGameMode.values)
                ChoiceChip(
                  label: Text(
                    mode.title,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  selected: rules.quickMode == mode,
                  onSelected: (_) => onChanged(rules.copyWith(quickMode: mode)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            rules.quickMode.description,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.mutedText,
            ),
          ),
          if (rules.quickMode == QuickGameMode.roundLimit) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const Text(
                  'Кругов:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                for (final count in const <int>[10, 15, 20, 25])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('$count'),
                      selected: rules.roundLimit == count,
                      onSelected: (_) =>
                          onChanged(rules.copyWith(roundLimit: count)),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 4),
              dense: true,
              title: Text(
                'Домашние правила (${rules.startingCash} млн${rules.doubleStartLandingBonus ? ' • Старт ×2' : ''}${rules.noRentInJail ? ' • Без ренты в изоляции' : ''}${rules.freeParkingJackpot ? ' • Банк парковки' : ''})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.goldLight,
                ),
              ),
              children: <Widget>[
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    const Text(
                      'Старт капитал:',
                      style: TextStyle(fontSize: 12),
                    ),
                    for (final cash in const <int>[1000, 1500, 2000])
                      ChoiceChip(
                        label: Text('$cash'),
                        selected: rules.startingCash == cash,
                        onSelected: (_) =>
                            onChanged(rules.copyWith(startingCash: cash)),
                      ),
                  ],
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Старт ×2 (+400 млн за точную остановку)',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: rules.doubleStartLandingBonus,
                  onChanged: (v) =>
                      onChanged(rules.copyWith(doubleStartLandingBonus: v)),
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Без ренты в изоляции (полиции)',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: rules.noRentInJail,
                  onChanged: (v) => onChanged(rules.copyWith(noRentInJail: v)),
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Банк штрафов на Бесплатной парковке',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: rules.freeParkingJackpot,
                  onChanged: (v) =>
                      onChanged(rules.copyWith(freeParkingJackpot: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
