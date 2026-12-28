import 'package:flutter/material.dart';

/// Tactical single-use Action Cards inspired by Monopoly for Nintendo Switch.
/// Each participant starts with 3 cards when [GameRulesConfig.actionCardsEnabled]
/// is active and may play one during their turn.
enum ActionCardKind {
  dashBoost(
    title: 'Рывок +3',
    description: 'Продвигает вашу фишку на 3 клетки вперёд с розыгрышем клетки.',
    icon: Icons.fast_forward_rounded,
    accentColorValue: 0xFF38BDF8,
  ),
  teleportFree(
    title: 'Экспресс-лот',
    description: 'Перемещает фишку на ближайший свободный участок на поле.',
    icon: Icons.flight_takeoff_rounded,
    accentColorValue: 0xFF34D399,
  ),
  auditLeader(
    title: 'Аудит лидера',
    description: 'Самый богатый соперник выплачивает вам 100 млн.',
    icon: Icons.gavel_rounded,
    accentColorValue: 0xFFF59E0B,
  ),
  rentShield(
    title: 'Юридический щит',
    description: 'Освобождает вас от следующей оплаты ренты сопернику.',
    icon: Icons.shield_rounded,
    accentColorValue: 0xFF818CF8,
  ),
  buildDiscount(
    title: 'Субсидия 50%',
    description: 'Снижает стоимость следующей постройки филиала или БЦ вдвое.',
    icon: Icons.apartment_rounded,
    accentColorValue: 0xFF2DD4BF,
  ),
  sabotageVisit(
    title: 'Перехват маршрута',
    description: 'Отправляет лидирующего соперника на клетку Полиции (просто визит).',
    icon: Icons.swap_calls_rounded,
    accentColorValue: 0xFFF472B6,
  );

  const ActionCardKind({
    required this.title,
    required this.description,
    required this.icon,
    required this.accentColorValue,
  });

  final String title;
  final String description;
  final IconData icon;
  final int accentColorValue;

  Color get accentColor => Color(accentColorValue);
}
