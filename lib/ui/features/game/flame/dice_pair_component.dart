import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';

class DicePairComponent extends PositionComponent {
  DicePairComponent({required this.viewModel})
      : super(
          position: Vector2(
            BoardLayoutGeometry.boardSize / 2,
            BoardLayoutGeometry.boardSize / 2 + 125,
          ),
          size: Vector2(210, 118),
          anchor: Anchor.center,
        );

  final GameViewModel viewModel;
  double _animClock = 0;

  Rect get boardHitRect => Rect.fromCenter(
        center: Offset(position.x, position.y),
        width: size.x + 28,
        height: size.y + 28,
      );

  @override
  void update(double dt) {
    super.update(dt);
    _animClock += dt;
  }

  @override
  void render(Canvas canvas) {
    final isRolling = viewModel.phase == TurnPhase.rolling ||
        (viewModel.phase == TurnPhase.determiningOrder &&
            (viewModel.rollOffState?.isRolling ?? false));
    final canHumanTapRoll = (viewModel.phase == TurnPhase.waitingForRoll &&
            viewModel.canControlCurrentTurn) ||
        (viewModel.phase == TurnPhase.determiningOrder &&
            viewModel.canControlRollOffTurn);

    final trayRect = Rect.fromLTWH(0, 0, size.x, size.y);
    final trayRRect =
        RRect.fromRectAndRadius(trayRect, const Radius.circular(24));

    if (canHumanTapRoll) {
      final glow = 0.5 + 0.5 * sin(_animClock * 4.2);
      canvas.drawRRect(
        trayRRect.inflate(4 + 3 * glow),
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.32 + 0.26 * glow),
      );
    }

    canvas.drawRRect(
      trayRRect,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawRRect(
      trayRRect,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final wobble1 = isRolling ? sin(_animClock * 26) * 0.22 : -0.05;
    final wobble2 = isRolling ? cos(_animClock * 24) * 0.22 : 0.06;

    _drawSingleDie(
      canvas,
      center: Offset(size.x / 2 - 44, 48),
      value: viewModel.die1,
      angle: wobble1,
    );
    _drawSingleDie(
      canvas,
      center: Offset(size.x / 2 + 44, 48),
      value: viewModel.die2,
      angle: wobble2,
    );

    final caption = canHumanTapRoll
        ? 'НАЖМИТЕ ДЛЯ БРОСКА'
        : (viewModel.isDoubles
            ? 'ДУБЛЬ: ${viewModel.diceTotal}'
            : 'СУММА: ${viewModel.diceTotal}');

    final tp = TextPainter(
      text: TextSpan(
        text: caption,
        style: TextStyle(
          color: canHumanTapRoll
              ? const Color(0xFF7DD3FC)
              : const Color(0xFFE2E8F0),
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.x - tp.width) / 2, size.y - 24));
  }

  void _drawSingleDie(
    Canvas canvas, {
    required Offset center,
    required int value,
    required double angle,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    const dieSize = 62.0;
    const rect = Rect.fromLTWH(-dieSize / 2, -dieSize / 2, dieSize, dieSize);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(13));

    canvas.drawRRect(
      rrect.shift(const Offset(2, 4)),
      Paint()..color = const Color(0x45000000),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final pipColor = value == 1 || value == 4
        ? const Color(0xFFEF4444)
        : const Color(0xFF0F172A);
    final pipPaint = Paint()..color = pipColor;

    const o = 15.5;
    final pips = switch (value) {
      1 => const <Offset>[Offset.zero],
      2 => const <Offset>[Offset(-o, -o), Offset(o, o)],
      3 => const <Offset>[Offset(-o, -o), Offset.zero, Offset(o, o)],
      4 => const <Offset>[
          Offset(-o, -o),
          Offset(o, -o),
          Offset(-o, o),
          Offset(o, o),
        ],
      5 => const <Offset>[
          Offset(-o, -o),
          Offset(o, -o),
          Offset.zero,
          Offset(-o, o),
          Offset(o, o),
        ],
      _ => const <Offset>[
          Offset(-o, -o),
          Offset(o, -o),
          Offset(-o, 0),
          Offset(o, 0),
          Offset(-o, o),
          Offset(o, o),
        ],
    };

    for (final p in pips) {
      canvas.drawCircle(p, value == 1 ? 6.8 : 5.2, pipPaint);
    }

    canvas.restore();
  }
}
