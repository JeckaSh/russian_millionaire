import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';

class PlayerTokenComponent extends PositionComponent {
  PlayerTokenComponent({
    required this.playerId,
    required this.viewModel,
  }) : super(
          size: Vector2.all(42),
          anchor: Anchor.center,
        );

  final String playerId;
  final GameViewModel viewModel;

  Offset? _currentOffset;
  Offset? _startOffset;
  Offset? _targetOffset;
  double _hopProgress = 1.0;
  double _hopDuration = 0.36;
  double _hopArcHeight = 16.0;
  double _auraTime = 0;

  int _coLocatedCount = 1;

  @override
  void update(double dt) {
    super.update(dt);
    _auraTime += dt;

    final reaction = viewModel.activeReactionFor(playerId);
    priority = reaction != null ? 50 : 10;

    final player = viewModel.playerById(playerId);
    if (player == null || player.isBankrupt) return;

    final coLocated = viewModel.players
        .where(
          (p) =>
              !p.isBankrupt &&
              p.position == player.position &&
              (player.position != 10 || p.inJail == player.inJail),
        )
        .toList(growable: false);
    _coLocatedCount = coLocated.length;
    final slotIndex = max(0, coLocated.indexWhere((p) => p.id == playerId));
    final desired = BoardLayoutGeometry.tokenAnchor(
      tileIndex: player.position,
      inJail: player.inJail,
      slotIndex: slotIndex,
      slotCount: coLocated.length,
    );

    if (_currentOffset == null) {
      _currentOffset = desired;
      _targetOffset = desired;
      _startOffset = desired;
      position.setValues(desired.dx, desired.dy);
      return;
    }

    if (_targetOffset == null || (_targetOffset! - desired).distance > 1.0) {
      _startOffset = _currentOffset;
      _targetOffset = desired;
      final dist = (_targetOffset! - _startOffset!).distance;
      // Longer smooth flight for cross-board jumps (e.g. going to Guardhouse),
      // calm deliberate step for adjacent tiles.
      if (dist > 240) {
        _hopDuration = 0.72;
        _hopArcHeight = 28.0;
      } else {
        _hopDuration = 0.35;
        _hopArcHeight = 15.0;
      }
      _hopProgress = 0.0;
    }

    if (_hopProgress < 1.0) {
      _hopProgress = min(1.0, _hopProgress + dt / _hopDuration);
      final eased = Curves.easeInOutCubic.transform(_hopProgress);
      final lerped = Offset.lerp(_startOffset!, _targetOffset!, eased)!;
      final hopLift = sin(_hopProgress * pi) * _hopArcHeight;
      _currentOffset = lerped;
      position.setValues(lerped.dx, lerped.dy - hopLift);
    }
  }

  @override
  void render(Canvas canvas) {
    final reaction = viewModel.activeReactionFor(playerId);
    priority = reaction != null ? 50 : 10;

    final player = viewModel.playerById(playerId);
    if (player == null || player.isBankrupt) return;

    final isActive = viewModel.currentPlayer?.id == playerId;
    final center = Offset(size.x / 2, size.y / 2);
    final hopScale =
        _hopProgress < 1.0 ? 1.0 + 0.10 * sin(_hopProgress * pi) : 1.0;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(hopScale, hopScale);
    canvas.translate(-center.dx, -center.dy);

    final isCrowded = _coLocatedCount >= 5;
    final discRadius = isCrowded ? 14.5 : 18.0;
    final iconFontSize = isCrowded ? 16.0 : 20.0;

    if (isActive) {
      final pulse = 0.5 + 0.5 * sin(_auraTime * 4.2);
      canvas.drawCircle(
        center,
        discRadius + 4 + 4.5 * pulse,
        Paint()..color = player.color.withValues(alpha: 0.34),
      );
    }

    // Drop shadow
    final shadowDrop = _hopProgress < 1.0
        ? 4.0 + sin(_hopProgress * pi) * 6.0
        : 4.0;
    canvas.drawCircle(
      center + Offset(0, shadowDrop),
      discRadius,
      Paint()..color = const Color(0x40000000),
    );

    // Token disc
    canvas.drawCircle(
      center,
      discRadius,
      Paint()..color = player.color,
    );
    canvas.drawCircle(
      center,
      discRadius,
      Paint()
        ..color = isActive ? const Color(0xFFFFF8E1) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? 3.2 : 2.3,
    );

    final iconData = player.token.icon;
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(iconData.codePoint),
        style: TextStyle(
          color: Colors.white,
          fontSize: iconFontSize,
          fontFamily: iconData.fontFamily,
          package: iconData.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );

    if (reaction != null) {
      _drawReactionBubble(
        canvas,
        anchor: Offset(center.dx, center.dy - discRadius - 10),
        label: reaction.kind.bubbleLabel,
        accent: player.color,
      );
    }

    canvas.restore();
  }

  void _drawReactionBubble(
    Canvas canvas, {
    required Offset anchor,
    required String label,
    required Color accent,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 165);

    const padX = 10.0;
    const padY = 6.0;
    final bubbleW = tp.width + padX * 2;
    final bubbleH = tp.height + padY * 2;
    final bubbleRect = Rect.fromLTWH(
      anchor.dx - bubbleW / 2,
      anchor.dy - bubbleH - 6,
      bubbleW,
      bubbleH,
    );
    final rrect = RRect.fromRectAndRadius(bubbleRect, const Radius.circular(12));

    // Shadow
    canvas.drawRRect(
      rrect.shift(const Offset(0, 3)),
      Paint()..color = const Color(0x45000000),
    );
    // White bubble body
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFFF8FAFC),
    );
    // Colored border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    // Speech tail
    final tail = Path()
      ..moveTo(anchor.dx - 5, bubbleRect.bottom - 1)
      ..lineTo(anchor.dx + 5, bubbleRect.bottom - 1)
      ..lineTo(anchor.dx, anchor.dy)
      ..close();
    canvas.drawPath(tail, Paint()..color = const Color(0xFFF8FAFC));

    tp.paint(
      canvas,
      Offset(bubbleRect.left + padX, bubbleRect.top + padY),
    );
  }
}
