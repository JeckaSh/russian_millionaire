import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../../../domain/models/player.dart';
import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';

class PlayerTokenComponent extends PositionComponent {
  PlayerTokenComponent({
    required this.playerId,
    required this.viewModel,
  }) : super(
          size: Vector2.all(46),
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
  double _landingSquash = 0.0;
  double _auraTime = 0;

  int _coLocatedCount = 1;

  @override
  void update(double dt) {
    super.update(dt);
    _auraTime += dt;
    if (_landingSquash > 0) {
      _landingSquash = max(0.0, _landingSquash - dt * 4.5);
    }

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
      if (_hopProgress >= 1.0) {
        _landingSquash = 1.0;
      }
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
        _hopProgress < 1.0 ? 1.0 + 0.12 * sin(_hopProgress * pi) : 1.0;
    final squashX =
        _landingSquash > 0 ? 1.0 + 0.16 * sin(_landingSquash * pi) : 1.0;
    final squashY =
        _landingSquash > 0 ? 1.0 - 0.12 * sin(_landingSquash * pi) : 1.0;
    final tilt = _hopProgress < 1.0 ? sin(_hopProgress * pi * 2) * 0.10 : 0.0;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tilt);
    canvas.scale(hopScale * squashX, hopScale * squashY);
    canvas.translate(-center.dx, -center.dy);

    final isCrowded = _coLocatedCount >= 5;
    final discRadius = isCrowded ? 15.0 : 19.0;

    if (isActive) {
      final pulse = 0.5 + 0.5 * sin(_auraTime * 4.2);
      // Soft vertical Switch-style player spotlight cone
      final beamRect = Rect.fromLTWH(
        center.dx - discRadius * 1.15,
        center.dy - 44,
        discRadius * 2.3,
        44,
      );
      canvas.drawRect(
        beamRect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(center.dx, center.dy - 44),
            center,
            <Color>[
              player.color.withValues(alpha: 0.0),
              player.color.withValues(alpha: 0.22 + 0.12 * pulse),
            ],
          ),
      );
      canvas.drawCircle(
        center,
        discRadius + 4 + 4.5 * pulse,
        Paint()..color = player.color.withValues(alpha: 0.34),
      );
    }

    // Dynamic ground drop shadow
    final shadowDrop = _hopProgress < 1.0
        ? 4.5 + sin(_hopProgress * pi) * 7.0
        : 4.5;
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(0, shadowDrop + 3),
        width: discRadius * 2.0,
        height: discRadius * 1.45,
      ),
      Paint()..color = const Color(0x4D000000),
    );

    // 2.5D Pedestal thickness rim
    final darker = Color.lerp(player.color, Colors.black, 0.42)!;
    final lighter = Color.lerp(player.color, Colors.white, 0.32)!;
    canvas.drawCircle(
      center + const Offset(0, 3.2),
      discRadius,
      Paint()..color = darker,
    );

    // Glossy metallic token base
    canvas.drawCircle(
      center,
      discRadius,
      Paint()
        ..shader = ui.Gradient.radial(
          center - Offset(discRadius * 0.35, discRadius * 0.35),
          discRadius * 1.3,
          <Color>[lighter, player.color, darker],
          const <double>[0.0, 0.55, 1.0],
        ),
    );
    canvas.drawCircle(
      center,
      discRadius,
      Paint()
        ..color = isActive ? const Color(0xFFFFF8E1) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? 3.2 : 2.2,
    );

    // Specular rim arc
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: discRadius - 2.8),
      -pi * 0.85,
      pi * 0.55,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    _drawSculptedTokenEmblem(
      canvas,
      center: center,
      radius: discRadius * 0.62,
      token: player.token,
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

  void _drawSculptedTokenEmblem(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required TokenKind token,
  }) {
    final fill = Paint()..color = Colors.white;
    final accent = Paint()..color = const Color(0xFF0F172A);
    final shine = Paint()..color = const Color(0xFFBAE6FD);

    switch (token) {
      case TokenKind.car:
        final body = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center + const Offset(0, 2.2),
            width: radius * 1.9,
            height: radius * 0.78,
          ),
          const Radius.circular(3.5),
        );
        final cabin = Path()
          ..moveTo(center.dx - radius * 0.62, center.dy - 1)
          ..lineTo(center.dx - radius * 0.34, center.dy - radius * 0.62)
          ..lineTo(center.dx + radius * 0.38, center.dy - radius * 0.62)
          ..lineTo(center.dx + radius * 0.68, center.dy - 1)
          ..close();
        canvas.drawPath(cabin, fill);
        canvas.drawRRect(body, fill);
        canvas.drawCircle(
          center + Offset(-radius * 0.55, radius * 0.56),
          radius * 0.24,
          accent,
        );
        canvas.drawCircle(
          center + Offset(radius * 0.55, radius * 0.56),
          radius * 0.24,
          accent,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: center + Offset(0, -radius * 0.28),
            width: radius * 0.7,
            height: radius * 0.24,
          ),
          shine,
        );

      case TokenKind.business:
        // Executive briefcase with gold latch
        final caseRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center + const Offset(0, 1.8),
            width: radius * 1.65,
            height: radius * 1.15,
          ),
          const Radius.circular(3),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: center - Offset(0, radius * 0.55),
              width: radius * 0.75,
              height: radius * 0.42,
            ),
            const Radius.circular(2.5),
          ),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
        canvas.drawRRect(caseRect, fill);
        canvas.drawRect(
          Rect.fromCenter(
            center: center + const Offset(0, 1),
            width: radius * 1.65,
            height: 1.8,
          ),
          accent,
        );
        canvas.drawCircle(
          center + const Offset(0, 1),
          2.2,
          Paint()..color = const Color(0xFFF59E0B),
        );

      case TokenKind.boat:
        // Speed yacht hull + sail
        final sail = Path()
          ..moveTo(center.dx - 1, center.dy - radius * 0.88)
          ..lineTo(center.dx + radius * 0.68, center.dy + radius * 0.14)
          ..lineTo(center.dx - radius * 0.48, center.dy + radius * 0.14)
          ..close();
        final hull = Path()
          ..moveTo(center.dx - radius * 0.88, center.dy + radius * 0.24)
          ..lineTo(center.dx + radius * 0.92, center.dy + radius * 0.24)
          ..lineTo(center.dx + radius * 0.56, center.dy + radius * 0.72)
          ..lineTo(center.dx - radius * 0.66, center.dy + radius * 0.72)
          ..close();
        canvas.drawPath(sail, shine);
        canvas.drawPath(hull, fill);

      case TokenKind.gadget:
        final phone = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: radius * 1.05,
            height: radius * 1.72,
          ),
          const Radius.circular(3.5),
        );
        canvas.drawRRect(phone, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: center - const Offset(0, 0.8),
              width: radius * 0.82,
              height: radius * 1.25,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = const Color(0xFF0284C7),
        );

      case TokenKind.plane:
        final plane = Path()
          ..moveTo(center.dx, center.dy - radius * 0.92)
          ..lineTo(center.dx + radius * 0.22, center.dy - radius * 0.22)
          ..lineTo(center.dx + radius * 0.92, center.dy + radius * 0.22)
          ..lineTo(center.dx + radius * 0.20, center.dy + radius * 0.22)
          ..lineTo(center.dx + radius * 0.28, center.dy + radius * 0.76)
          ..lineTo(center.dx, center.dy + radius * 0.56)
          ..lineTo(center.dx - radius * 0.28, center.dy + radius * 0.76)
          ..lineTo(center.dx - radius * 0.20, center.dy + radius * 0.22)
          ..lineTo(center.dx - radius * 0.92, center.dy + radius * 0.22)
          ..lineTo(center.dx - radius * 0.22, center.dy - radius * 0.22)
          ..close();
        canvas.drawPath(plane, fill);

      case TokenKind.tycoon:
        // Faceted diamond gem
        final gem = Path()
          ..moveTo(center.dx - radius * 0.52, center.dy - radius * 0.56)
          ..lineTo(center.dx + radius * 0.52, center.dy - radius * 0.56)
          ..lineTo(center.dx + radius * 0.88, center.dy - radius * 0.08)
          ..lineTo(center.dx, center.dy + radius * 0.84)
          ..lineTo(center.dx - radius * 0.88, center.dy - radius * 0.08)
          ..close();
        canvas.drawPath(gem, fill);
        final facet = Path()
          ..moveTo(center.dx - radius * 0.42, center.dy - radius * 0.08)
          ..lineTo(center.dx + radius * 0.42, center.dy - radius * 0.08)
          ..lineTo(center.dx, center.dy + radius * 0.76)
          ..close();
        canvas.drawPath(facet, shine);
    }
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
