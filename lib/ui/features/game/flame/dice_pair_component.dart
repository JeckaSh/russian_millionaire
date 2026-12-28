import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../../../domain/models/game_rules_config.dart';
import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';

class DicePairComponent extends PositionComponent {
  DicePairComponent({required this.viewModel})
      : super(
          position: Vector2(
            BoardLayoutGeometry.boardSize / 2,
            BoardLayoutGeometry.boardSize / 2 + 125,
          ),
          size: Vector2(246, 120),
          anchor: Anchor.center,
        );

  final GameViewModel viewModel;
  double _animClock = 0;
  double _settleBounce = 0;
  bool _wasRolling = false;

  Rect get boardHitRect => Rect.fromCenter(
        center: Offset(position.x, position.y),
        width: size.x + 28,
        height: size.y + 28,
      );

  @override
  void update(double dt) {
    super.update(dt);
    _animClock += dt;
    final isRolling = viewModel.phase == TurnPhase.rolling ||
        (viewModel.phase == TurnPhase.determiningOrder &&
            (viewModel.rollOffState?.isRolling ?? false));
    if (_wasRolling && !isRolling) {
      _settleBounce = 1.0;
    }
    _wasRolling = isRolling;
    if (_settleBounce > 0) {
      _settleBounce = max(0.0, _settleBounce - dt * 3.4);
    }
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

    final showSpeedDie = viewModel.rulesConfig.speedDieEnabled &&
        (viewModel.speedDieFace != null ||
            viewModel.speedDieActiveForCurrentPlayer);

    final trayRect = Rect.fromLTWH(0, 0, size.x, size.y);
    final trayRRect =
        RRect.fromRectAndRadius(trayRect, const Radius.circular(24));

    if (canHumanTapRoll) {
      final glow = 0.5 + 0.5 * sin(_animClock * 4.2);
      canvas.drawRRect(
        trayRRect.inflate(4 + 3 * glow),
        Paint()
          ..color =
              const Color(0xFF38BDF8).withValues(alpha: 0.32 + 0.26 * glow),
      );
    }

    canvas.drawRRect(
      trayRRect,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawRRect(
      trayRRect,
      Paint()
        ..color = viewModel.isDoubles && !isRolling
            ? const Color(0xFFF59E0B)
            : const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final bounceLift =
        isRolling ? -sin(_animClock * 20).abs() * 7.0 : -sin(_settleBounce * pi) * 6.0;
    final wobble1 = isRolling ? sin(_animClock * 26) * 0.25 : -0.05;
    final wobble2 = isRolling ? cos(_animClock * 24) * 0.25 : 0.06;
    final wobble3 = isRolling ? sin(_animClock * 22 + 1.1) * 0.25 : 0.04;

    if (showSpeedDie) {
      _drawSingleDie(
        canvas,
        center: Offset(size.x / 2 - 66, 48 + bounceLift),
        value: viewModel.die1,
        angle: wobble1,
        dieSize: 54,
      );
      _drawSingleDie(
        canvas,
        center: Offset(size.x / 2 - 2, 48 + bounceLift * 0.8),
        value: viewModel.die2,
        angle: wobble2,
        dieSize: 54,
      );
      _drawSpeedDie(
        canvas,
        center: Offset(size.x / 2 + 64, 48 + bounceLift * 0.9),
        face: viewModel.speedDieFace,
        isRolling: isRolling,
        angle: wobble3,
      );
    } else {
      _drawSingleDie(
        canvas,
        center: Offset(size.x / 2 - 44, 48 + bounceLift),
        value: viewModel.die1,
        angle: wobble1,
      );
      _drawSingleDie(
        canvas,
        center: Offset(size.x / 2 + 44, 48 + bounceLift * 0.85),
        value: viewModel.die2,
        angle: wobble2,
      );
    }

    final speedSuffix = viewModel.speedDieFace != null
        ? ' • ${viewModel.speedDieFace!.label}'
        : '';
    final caption = canHumanTapRoll
        ? 'НАЖМИТЕ ДЛЯ БРОСКА'
        : (viewModel.isDoubles
            ? 'ДУБЛЬ: ${viewModel.diceTotal}$speedSuffix'
            : 'СУММА: ${viewModel.diceTotal}$speedSuffix');

    final tp = TextPainter(
      text: TextSpan(
        text: caption,
        style: TextStyle(
          color: canHumanTapRoll
              ? const Color(0xFF7DD3FC)
              : (viewModel.isDoubles
                  ? const Color(0xFFFCD34D)
                  : const Color(0xFFE2E8F0)),
          fontSize: 12.2,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.x - tp.width) / 2, size.y - 24));
  }

  void _drawSpeedDie(
    Canvas canvas, {
    required Offset center,
    required SpeedDieFace? face,
    required bool isRolling,
    required double angle,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    const dieSize = 54.0;
    const rect = Rect.fromLTWH(-dieSize / 2, -dieSize / 2, dieSize, dieSize);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(13));

    canvas.drawRRect(
      rrect.shift(const Offset(2, 4)),
      Paint()..color = const Color(0x45000000),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFFDC2626),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFFCA5A5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    final label = isRolling
        ? '?'
        : switch (face) {
            SpeedDieFace.one => '1',
            SpeedDieFace.three => '3',
            SpeedDieFace.bus => 'АВТ',
            SpeedDieFace.tycoon => 'МАГ',
            null => '⚡',
          };

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: Colors.white,
          fontSize: label.length > 1 ? 15 : 24,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));

    canvas.restore();
  }

  void _drawSingleDie(
    Canvas canvas, {
    required Offset center,
    required int value,
    required double angle,
    double dieSize = 62.0,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    final rect =
        Rect.fromLTWH(-dieSize / 2, -dieSize / 2, dieSize, dieSize);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));

    // Ground drop shadow
    canvas.drawRRect(
      rrect.shift(const Offset(2.5, 5.5)),
      Paint()..color = const Color(0x55000000),
    );
    // 2.5D extruded ivory die bottom lip
    canvas.drawRRect(
      rrect.shift(const Offset(0, 3.2)),
      Paint()..color = const Color(0xFF94A3B8),
    );
    // Beveled bright top face
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          const <Color>[Color(0xFFFFFFFF), Color(0xFFE2E8F0)],
        ),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    final pipColor = value == 1 || value == 4
        ? const Color(0xFFEF4444)
        : const Color(0xFF0F172A);
    final pipPaint = Paint()..color = pipColor;

    final o = dieSize * 0.25;
    final pips = switch (value) {
      1 => const <Offset>[Offset.zero],
      2 => <Offset>[Offset(-o, -o), Offset(o, o)],
      3 => <Offset>[Offset(-o, -o), Offset.zero, Offset(o, o)],
      4 => <Offset>[
          Offset(-o, -o),
          Offset(o, -o),
          Offset(-o, o),
          Offset(o, o),
        ],
      5 => <Offset>[
          Offset(-o, -o),
          Offset(o, -o),
          Offset.zero,
          Offset(-o, o),
          Offset(o, o),
        ],
      _ => <Offset>[
          Offset(-o, -o),
          Offset(o, -o),
          Offset(-o, 0),
          Offset(o, 0),
          Offset(-o, o),
          Offset(o, o),
        ],
    };

    for (final p in pips) {
      canvas.drawCircle(p, value == 1 ? dieSize * 0.11 : dieSize * 0.084, pipPaint);
    }

    canvas.restore();
  }
}
