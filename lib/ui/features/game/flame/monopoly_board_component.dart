import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../../../domain/models/board_tile.dart';
import '../../../../domain/models/game_board_map.dart';
import '../../../../domain/models/trade_and_auction_models.dart';
import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';

class MonopolyBoardComponent extends PositionComponent {
  MonopolyBoardComponent({required this.viewModel})
      : super(
          position: Vector2.zero(),
          size: Vector2.all(BoardLayoutGeometry.boardSize),
        );

  final GameViewModel viewModel;
  double _pulseTime = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _pulseTime += dt;
  }

  @override
  void render(Canvas canvas) {
    _drawBoardBackground(canvas);
    _drawCenterCourtyard(canvas);

    final tiles = viewModel.tiles;
    for (var i = 0; i < tiles.length; i++) {
      _drawTile(canvas, tiles[i], BoardLayoutGeometry.tiles[i]);
    }

    if (viewModel.investorHeatmapActive) {
      _drawInvestorHeatmapLayer(canvas, tiles);
    }

    _drawHighlights(canvas);
  }

  void _drawBoardBackground(Canvas canvas) {
    const size = BoardLayoutGeometry.boardSize;
    const outerRect = Rect.fromLTWH(0, 0, size, size);
    final frameRRect =
        RRect.fromRectAndRadius(outerRect, const Radius.circular(24));

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(size, size),
        const <Color>[Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
      );
    canvas.drawRRect(frameRRect, bgPaint);

    final borderPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    canvas.drawRRect(frameRRect.deflate(4), borderPaint);
  }

  void _drawCenterCourtyard(Canvas canvas) {
    const c = BoardLayoutGeometry.cornerSize;
    const span = BoardLayoutGeometry.boardSize - c * 2;
    const innerRect = Rect.fromLTWH(c, c, span, span);
    final isMoscow = viewModel.selectedBoardId == GameBoardId.moscow;

    if (isMoscow) {
      _drawMoscowSchematicCityMap(canvas, innerRect);
    } else {
      _drawSchematicCityMap(canvas, innerRect);
    }

    // Inner cartographic frame
    canvas.drawRect(
      innerRect.deflate(12),
      Paint()
        ..color = isMoscow ? const Color(0x44DC2626) : const Color(0x440284C7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Card decks: newspaper (top-left) & city administration (bottom-right)
    _drawDeckSlot(
      canvas,
      center: const Offset(c + 205, c + 195),
      angle: -0.35,
      cardWidth: 236,
      title: isMoscow ? 'ВЕЧЕРНЯЯ\nМОСКВА' : 'БЕЛЬСКАЯ\nПРАВДА',
      titleFontSize: 20,
      subtitle: isMoscow ? 'Городская газета' : 'Районная газета',
      accent: const Color(0xFF0284C7),
    );
    _drawDeckSlot(
      canvas,
      center: const Offset(c + span - 210, c + span - 195),
      angle: -0.35,
      cardWidth: 252,
      title: isMoscow ? 'МЭРИЯ\nМОСКВЫ' : 'АДМИНИСТРАЦИЯ\nГОРОДА',
      titleFontSize: 18,
      subtitle: isMoscow ? 'Столица России' : 'Муниципальный округ',
      accent: const Color(0xFF0D9488),
    );

    // Soft translucent halo behind central monument icon & city title
    final center = innerRect.center - const Offset(0, 62);
    final haloCenter = center - const Offset(0, 22);
    canvas.drawCircle(
      haloCenter,
      205,
      Paint()
        ..shader = ui.Gradient.radial(
          haloCenter,
          205,
          const <Color>[
            Color(0xDCF8FAFC),
            Color(0xB8F8FAFC),
            Color(0x00F8FAFC),
          ],
          const <double>[0.0, 0.62, 1.0],
        ),
    );

    if (isMoscow) {
      _drawMoscowKremlinEmblem(canvas, center - const Offset(0, 88));
    } else {
      _drawFoundingStoneEmblem(canvas, center - const Offset(0, 88));
    }

    _paintText(
      canvas,
      text: isMoscow ? 'МОСКВА' : 'БЕЛЫЙ',
      center: center + const Offset(0, 8),
      maxWidth: 520,
      style: const TextStyle(
        color: Color(0xFF0F172A),
        fontSize: 58,
        fontWeight: FontWeight.w900,
        letterSpacing: 8,
      ),
    );
    _paintText(
      canvas,
      text: isMoscow
          ? 'РУССКИЙ МИЛЛИОНЕР • СТОЛИЦА'
          : 'РУССКИЙ МИЛЛИОНЕР • ТВЕРСКАЯ ОБЛ.',
      center: center + const Offset(0, 56),
      maxWidth: 640,
      style: const TextStyle(
        color: Color(0xFF334155),
        fontSize: 16.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 2.0,
      ),
    );

    canvas.drawRect(
      innerRect,
      Paint()
        ..color = const Color(0xFF1E293B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
  }

  /// Renders a stylized vector city map of Moscow (concentric rings, radial
  /// avenues, Moscow River bend, Zaryadye & Gorky parks, and Moscow-City).
  void _drawMoscowSchematicCityMap(Canvas canvas, Rect innerRect) {
    final landPaint = Paint()
      ..shader = ui.Gradient.radial(
        innerRect.center,
        innerRect.width * 0.72,
        const <Color>[Color(0xFFF6F8FC), Color(0xFFE5ECF6)],
      );
    canvas.drawRect(innerRect, landPaint);

    canvas.save();
    canvas.clipRect(innerRect);

    final mapCenter = innerRect.center - const Offset(0, 18);

    // Concentric Moscow rings (Boulevard Ring, Garden Ring, TTK)
    final ringPaint = Paint()
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(mapCenter, 130, ringPaint);
    canvas.drawCircle(
      mapCenter,
      235,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9.0,
    );
    canvas.drawCircle(
      mapCenter,
      365,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0,
    );

    // Radial avenues
    final avenuePaint = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.85)
      ..strokeWidth = 7.5;
    for (var i = 0; i < 8; i++) {
      final angle = i * pi / 4;
      canvas.drawLine(
        mapCenter,
        mapCenter + Offset(cos(angle) * 560, sin(angle) * 560),
        avenuePaint,
      );
    }

    // Green parks: Zaryadye, Gorky Park, Sokolniki, Vorobyovy Gory
    final parkPaint = Paint()..color = const Color(0xFFD1FAE5);
    canvas.drawOval(
      Rect.fromCenter(center: mapCenter + const Offset(62, 55), width: 120, height: 68),
      parkPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(315, 795), width: 165, height: 95),
      parkPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(920, 310), width: 190, height: 115),
      parkPaint,
    );

    // Moscow River S-curve
    final riverPath = Path()
      ..moveTo(innerRect.left - 10, 415)
      ..cubicTo(340, 455, 360, 740, 560, 680)
      ..cubicTo(740, 625, 810, 780, innerRect.right + 10, 720);
    canvas.drawPath(
      riverPath,
      Paint()
        ..color = const Color(0xFF7DD3FC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 34
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      riverPath,
      Paint()
        ..color = const Color(0xFF93C5FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round,
    );

    // Moscow-City skyscraper cluster accent (west river bend)
    const cityBlocks = <Rect>[
      Rect.fromLTWH(290, 490, 22, 44),
      Rect.fromLTWH(318, 474, 24, 60),
      Rect.fromLTWH(348, 496, 20, 38),
    ];
    for (final b in cityBlocks) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(b, const Radius.circular(4)),
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.45),
      );
    }

    canvas.restore();
  }

  /// Central emblem depicting Moscow Spasskaya Tower with ruby star and "1147".
  void _drawMoscowKremlinEmblem(Canvas canvas, Offset center) {
    final badgeRect = Rect.fromCenter(center: center, width: 118, height: 118);
    final rrect =
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(28));
    canvas.drawRRect(
      rrect.shift(const Offset(0, 5)),
      Paint()..color = const Color(0x280F172A),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          badgeRect.topLeft,
          badgeRect.bottomRight,
          const <Color>[Color(0xFF1E1B4B), Color(0xFF7F1D1D)],
        ),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFFBBF24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    // Tower base + spire
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center + const Offset(0, 14), width: 38, height: 42),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFE2E8F0),
    );
    // Clock dial
    canvas.drawCircle(
      center + const Offset(0, 4),
      7.5,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawCircle(
      center + const Offset(0, 4),
      5.5,
      Paint()..color = const Color(0xFFFBBF24),
    );
    // Tent roof spire
    final spire = Path()
      ..moveTo(center.dx - 17, center.dy - 7)
      ..lineTo(center.dx, center.dy - 36)
      ..lineTo(center.dx + 17, center.dy - 7)
      ..close();
    canvas.drawPath(spire, Paint()..color = const Color(0xFF10B981));
    // Ruby star on top
    canvas.drawCircle(
      center + const Offset(0, -39),
      5.5,
      Paint()..color = const Color(0xFFEF4444),
    );

    // Founding year plaque 1147
    final plaque = Rect.fromCenter(
      center: center + const Offset(0, 40),
      width: 64,
      height: 18,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(plaque, const Radius.circular(6)),
      Paint()..color = const Color(0xFF0F172A),
    );
    _paintText(
      canvas,
      text: '1147',
      center: plaque.center,
      maxWidth: 60,
      style: const TextStyle(
        color: Color(0xFFFBBF24),
        fontSize: 12,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.5,
      ),
    );
  }

  /// Renders a stylized vector city map of Bely (Obsha river bend, Nacha
  /// tributary, green parks/Sobornaya Gora, urban blocks, Paton bridge, and
  /// key streets).
  void _drawSchematicCityMap(Canvas canvas, Rect innerRect) {
    final landPaint = Paint()
      ..shader = ui.Gradient.radial(
        innerRect.center,
        innerRect.width * 0.72,
        const <Color>[Color(0xFFF3F7FB), Color(0xFFE5EDF5)],
      );
    canvas.drawRect(innerRect, landPaint);

    canvas.save();
    canvas.clipRect(innerRect);

    // Subtle cartographic coordinate grid
    final gridPaint = Paint()
      ..color = const Color(0x12334155)
      ..strokeWidth = 1.0;
    const gridStep = 90.0;
    for (var x = innerRect.left + gridStep; x < innerRect.right; x += gridStep) {
      canvas.drawLine(
        Offset(x, innerRect.top),
        Offset(x, innerRect.bottom),
        gridPaint,
      );
    }
    for (var y = innerRect.top + gridStep; y < innerRect.bottom; y += gridStep) {
      canvas.drawLine(
        Offset(innerRect.left, y),
        Offset(innerRect.right, y),
        gridPaint,
      );
    }

    // 1. Green park & forest zones
    final parkFill = Paint()..color = const Color(0xFFD5EEDB);
    final parkBorder = Paint()
      ..color = const Color(0xFFA7D7B4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    // Northern woodland along the Nacha river
    final northForest = Path()
      ..moveTo(675, 194)
      ..lineTo(1064, 194)
      ..lineTo(1064, 336)
      ..quadraticBezierTo(915, 355, 810, 326)
      ..quadraticBezierTo(700, 295, 675, 194)
      ..close();
    canvas.drawPath(northForest, parkFill);
    canvas.drawPath(northForest, parkBorder);

    // Sobornaya Gora & City Park on the Obsha river bend
    final valParkRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(446, 386, 132, 76),
      const Radius.circular(32),
    );
    canvas.drawRRect(valParkRRect, parkFill);
    canvas.drawRRect(valParkRRect, parkBorder);

    // Riverside park east of central bridge
    final eastParkRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(628, 398, 128, 62),
      const Radius.circular(24),
    );
    canvas.drawRRect(eastParkRRect, parkFill);
    canvas.drawRRect(eastParkRRect, parkBorder);

    // Southwestern green zone near Smolensk highway exit
    final swGrove = Path()
      ..moveTo(194, 770)
      ..quadraticBezierTo(318, 775, 324, 885)
      ..lineTo(310, 1064)
      ..lineTo(194, 1064)
      ..close();
    canvas.drawPath(swGrove, parkFill);
    canvas.drawPath(swGrove, parkBorder);

    // 2. Schematic city blocks (quarters)
    final blockFill = Paint()..color = const Color(0xFFDCE5F0);
    final blockStroke = Paint()
      ..color = const Color(0xFFC2CFE0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    const cityBlocks = <Rect>[
      // Right bank (north of Obsha, Toropetskaya direction)
      Rect.fromLTWH(498, 206, 78, 56),
      Rect.fromLTWH(614, 212, 52, 54),
      Rect.fromLTWH(492, 276, 84, 48),
      Rect.fromLTWH(614, 280, 74, 48),
      // Left bank — West & Central blocks
      Rect.fromLTWH(218, 566, 108, 58),
      Rect.fromLTWH(358, 566, 98, 58),
      Rect.fromLTWH(218, 654, 108, 68),
      Rect.fromLTWH(358, 654, 112, 68),
      Rect.fromLTWH(358, 750, 104, 68),
      // Left bank — East blocks
      Rect.fromLTWH(782, 482, 108, 62),
      Rect.fromLTWH(916, 482, 124, 62),
      Rect.fromLTWH(782, 572, 108, 68),
      Rect.fromLTWH(916, 572, 124, 68),
      Rect.fromLTWH(782, 672, 108, 56),
      Rect.fromLTWH(916, 672, 118, 56),
      // Southern blocks
      Rect.fromLTWH(364, 850, 104, 72),
      Rect.fromLTWH(518, 850, 112, 72),
      Rect.fromLTWH(392, 948, 96, 86),
      Rect.fromLTWH(518, 948, 112, 86),
    ];

    for (final rect in cityBlocks) {
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(7));
      canvas.drawRRect(rr, blockFill);
      canvas.drawRRect(rr, blockStroke);
    }

    // 3. Rivers: Obsha S-bend & Nacha tributary
    final obshaPath = Path()
      ..moveTo(innerRect.left - 10, 535)
      ..cubicTo(
        330,
        518,
        405,
        345,
        588,
        362,
      )
      ..cubicTo(
        755,
        378,
        890,
        438,
        innerRect.right + 10,
        396,
      );

    final nachaPath = Path()
      ..moveTo(885, innerRect.top - 10)
      ..quadraticBezierTo(848, 292, 822, 398);

    // Riverbank stroke
    canvas.drawPath(
      nachaPath,
      Paint()
        ..color = const Color(0xFF7DD3FC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      obshaPath,
      Paint()
        ..color = const Color(0xFF7DD3FC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 46
        ..strokeCap = StrokeCap.round,
    );
    // Main water channel
    canvas.drawPath(
      nachaPath,
      Paint()
        ..color = const Color(0xFF93C5FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      obshaPath,
      Paint()
        ..color = const Color(0xFF93C5FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 38
        ..strokeCap = StrokeCap.round,
    );
    // Water highlight current
    canvas.drawPath(
      obshaPath,
      Paint()
        ..color = const Color(0x88E0F2FE)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round,
    );

    // 4. Street grid & regional transit highways
    final localStreetPaths = <Path>[
      // Kirova Street (west-east)
      Path()
        ..moveTo(196, 554)
        ..lineTo(1060, 558),
      // Sovetskaya Street (west-east)
      Path()
        ..moveTo(196, 736)
        ..lineTo(1045, 740),
      // Oktyabrskaya Street (south cross-road)
      Path()
        ..moveTo(342, 936)
        ..lineTo(660, 936),
      // Smirnova Street (west vertical)
      Path()
        ..moveTo(342, 502)
        ..lineTo(342, 980),
      // Berezina Street (east vertical)
      Path()
        ..moveTo(903, 422)
        ..lineTo(903, 768),
      // Northern right-bank cross street
      Path()
        ..moveTo(472, 268)
        ..lineTo(712, 272),
    ];

    // Main north-south highway: Toropetskaya -> Paton Bridge -> Center -> R-136 Smolensk
    final mainNorthSouthHighway = Path()
      ..moveTo(596, innerRect.top - 6)
      ..lineTo(594, 362)
      ..quadraticBezierTo(590, 510, 576, 640)
      ..quadraticBezierTo(540, 815, 492, 875)
      ..lineTo(352, innerRect.bottom + 6);

    // Main west-east avenue: Lenina Street
    final leninaAvenue = Path()
      ..moveTo(innerRect.left - 6, 638)
      ..quadraticBezierTo(580, 640, innerRect.right + 6, 658);

    final minorCasing = Paint()
      ..color = const Color(0xFFB4C2D4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    final minorFill = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    for (final p in localStreetPaths) {
      canvas.drawPath(p, minorCasing);
    }
    for (final p in localStreetPaths) {
      canvas.drawPath(p, minorFill);
    }

    final majorCasing = Paint()
      ..color = const Color(0xFF94A3B8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round;
    final majorFill = Paint()
      ..color = const Color(0xFFFEF08A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(mainNorthSouthHighway, majorCasing);
    canvas.drawPath(leninaAvenue, majorCasing);
    canvas.drawPath(mainNorthSouthHighway, majorFill);
    canvas.drawPath(leninaAvenue, majorFill);

    // 5. Paton Bridge parapets over the Obsha river at (594, 362)
    final bridgeParapetPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      const Offset(584, 336),
      const Offset(584, 388),
      bridgeParapetPaint,
    );
    canvas.drawLine(
      const Offset(604, 336),
      const Offset(604, 388),
      bridgeParapetPaint,
    );

    // Central Karl Marx Square node & Sobornaya Gora landmark marker
    final plazaCenter = const Offset(576, 640);
    canvas.drawCircle(plazaCenter, 13, Paint()..color = const Color(0xFF94A3B8));
    canvas.drawCircle(plazaCenter, 9, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(plazaCenter, 4.5, Paint()..color = const Color(0xFF0284C7));

    // Monument pin on Sobornaya Gora
    const valPin = Offset(512, 412);
    canvas.drawCircle(valPin, 6.5, Paint()..color = const Color(0xFF059669));
    canvas.drawCircle(valPin, 3, Paint()..color = const Color(0xFFFFFFFF));

    // 6. Cartographic labels on open map corridors
    const riverLabelStyle = TextStyle(
      color: Color(0xFF0369A1),
      fontSize: 13,
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      letterSpacing: 0.8,
    );
    const streetLabelStyle = TextStyle(
      color: Color(0xFF475569),
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.4,
    );
    const parkLabelStyle = TextStyle(
      color: Color(0xFF065F46),
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
    );

    _paintText(
      canvas,
      text: 'р. Обша',
      center: const Offset(270, 524),
      maxWidth: 120,
      style: riverLabelStyle,
    );
    _paintText(
      canvas,
      text: 'р. Обша',
      center: const Offset(955, 412),
      maxWidth: 120,
      style: riverLabelStyle,
    );
    _paintText(
      canvas,
      text: 'р. Нача',
      center: const Offset(898, 266),
      maxWidth: 110,
      style: riverLabelStyle,
    );
    _paintText(
      canvas,
      text: 'Мост Патона',
      center: const Offset(662, 344),
      maxWidth: 130,
      style: streetLabelStyle,
    );
    _paintText(
      canvas,
      text: 'ул. Торопецкая ↑',
      center: const Offset(676, 202),
      maxWidth: 150,
      style: streetLabelStyle,
    );
    _paintText(
      canvas,
      text: 'Соборная гора',
      center: const Offset(512, 436),
      maxWidth: 130,
      style: parkLabelStyle,
    );
    _paintText(
      canvas,
      text: 'ул. Ленина',
      center: const Offset(272, 624),
      maxWidth: 130,
      style: streetLabelStyle,
    );
    _paintText(
      canvas,
      text: 'ул. Ленина →',
      center: const Offset(978, 646),
      maxWidth: 130,
      style: streetLabelStyle,
    );
    _paintText(
      canvas,
      text: 'ул. Кирова',
      center: const Offset(838, 542),
      maxWidth: 130,
      style: streetLabelStyle,
    );
    _paintText(
      canvas,
      text: 'ул. Советская',
      center: const Offset(272, 722),
      maxWidth: 130,
      style: streetLabelStyle,
    );
    _paintText(
      canvas,
      text: '↙ Р-136 Смоленск',
      center: const Offset(282, 1046),
      maxWidth: 165,
      style: streetLabelStyle,
    );

    // Minimalist North compass indicator in top-right corner
    const compassCenter = Offset(1034, 232);
    canvas.drawCircle(
      compassCenter,
      22,
      Paint()..color = const Color(0xCCF8FAFC),
    );
    canvas.drawCircle(
      compassCenter,
      22,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    _paintText(
      canvas,
      text: 'С ↑',
      center: compassCenter,
      maxWidth: 40,
      style: const TextStyle(
        color: Color(0xFF0F172A),
        fontSize: 12,
        fontWeight: FontWeight.w900,
      ),
    );

    canvas.restore();
  }

  /// Central emblem depicting the memorial founding stone monument with "1359".
  void _drawFoundingStoneEmblem(Canvas canvas, Offset center) {
    final badgeRect = Rect.fromCenter(center: center, width: 118, height: 118);
    final rrect =
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(28));
    canvas.drawRRect(
      rrect.shift(const Offset(0, 5)),
      Paint()..color = const Color(0x280F172A),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          badgeRect.topLeft,
          badgeRect.bottomRight,
          const <Color>[Color(0xFF0F172A), Color(0xFF1E3A5F)],
        ),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    canvas.save();
    canvas.clipRRect(rrect.deflate(2));

    // Green grassy hill of Sobornaya Gora beneath the pedestal
    final hillRect = Rect.fromCenter(
      center: center + const Offset(0, 52),
      width: 118,
      height: 44,
    );
    canvas.drawOval(hillRect, Paint()..color = const Color(0xFF10B981));

    // Stepped granite monument pedestal
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center + const Offset(0, 34),
          width: 84,
          height: 8,
        ),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFF94A3B8),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center + const Offset(0, 27),
          width: 70,
          height: 7,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFCBD5E1),
    );

    // Sculpted natural memorial boulder silhouette
    final stonePath = Path()
      ..moveTo(center.dx - 29, center.dy + 24)
      ..lineTo(center.dx - 32, center.dy - 2)
      ..quadraticBezierTo(
        center.dx - 27,
        center.dy - 28,
        center.dx - 6,
        center.dy - 36,
      )
      ..quadraticBezierTo(
        center.dx + 15,
        center.dy - 38,
        center.dx + 27,
        center.dy - 17,
      )
      ..lineTo(center.dx + 31, center.dy + 9)
      ..lineTo(center.dx + 27, center.dy + 24)
      ..close();

    canvas.drawPath(
      stonePath,
      Paint()
        ..shader = ui.Gradient.linear(
          center - const Offset(28, 36),
          center + const Offset(28, 24),
          const <Color>[
            Color(0xFFF8FAFC),
            Color(0xFFCBD5E1),
            Color(0xFF94A3B8),
          ],
          const <double>[0.0, 0.58, 1.0],
        ),
    );

    // Natural chiseled facet highlight on left & shadow facet on right
    final leftFacet = Path()
      ..moveTo(center.dx - 29, center.dy + 24)
      ..lineTo(center.dx - 32, center.dy - 2)
      ..quadraticBezierTo(
        center.dx - 27,
        center.dy - 28,
        center.dx - 6,
        center.dy - 36,
      )
      ..lineTo(center.dx - 10, center.dy - 8)
      ..lineTo(center.dx - 16, center.dy + 24)
      ..close();
    canvas.drawPath(leftFacet, Paint()..color = const Color(0x55FFFFFF));

    final rightFacet = Path()
      ..moveTo(center.dx + 14, center.dy - 32)
      ..lineTo(center.dx + 27, center.dy - 17)
      ..lineTo(center.dx + 31, center.dy + 9)
      ..lineTo(center.dx + 27, center.dy + 24)
      ..lineTo(center.dx + 15, center.dy + 24)
      ..lineTo(center.dx + 18, center.dy - 6)
      ..close();
    canvas.drawPath(rightFacet, Paint()..color = const Color(0x44475569));

    canvas.drawPath(
      stonePath,
      Paint()
        ..color = const Color(0xFF475569)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Mounted commemorative plaque with founding year "1359"
    final plaqueRect = Rect.fromCenter(
      center: center + const Offset(0, -1),
      width: 48,
      height: 24,
    );
    final plaqueRRect =
        RRect.fromRectAndRadius(plaqueRect, const Radius.circular(4.5));
    canvas.drawRRect(
      plaqueRRect.shift(const Offset(0, 1.5)),
      Paint()..color = const Color(0x44000000),
    );
    canvas.drawRRect(
      plaqueRRect,
      Paint()..color = const Color(0xFF1E293B),
    );
    canvas.drawRRect(
      plaqueRRect,
      Paint()
        ..color = const Color(0xFFF59E0B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    _paintText(
      canvas,
      text: '1359',
      center: plaqueRect.center,
      maxWidth: 44,
      maxLines: 1,
      style: const TextStyle(
        color: Color(0xFFFBBF24),
        fontSize: 13.5,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.0,
        height: 1.0,
      ),
    );

    canvas.restore();
  }

  void _drawDeckSlot(
    Canvas canvas, {
    required Offset center,
    required double angle,
    required double cardWidth,
    required String title,
    required double titleFontSize,
    required String subtitle,
    required Color accent,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    final cardRect = Rect.fromLTWH(-cardWidth / 2, -68, cardWidth, 136);
    final rrect = RRect.fromRectAndRadius(cardRect, const Radius.circular(18));
    canvas.drawRRect(
      rrect.shift(const Offset(4, 6)),
      Paint()..color = const Color(0x1E0F172A),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawRRect(
      rrect.deflate(6),
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    _paintText(
      canvas,
      text: title,
      center: const Offset(0, -10),
      maxWidth: cardWidth - 24,
      style: TextStyle(
        color: accent,
        fontSize: titleFontSize,
        fontWeight: FontWeight.w900,
        height: 1.15,
        letterSpacing: 1.0,
      ),
    );
    _paintText(
      canvas,
      text: subtitle,
      center: const Offset(0, 38),
      maxWidth: cardWidth - 24,
      style: const TextStyle(
        color: Color(0xFF475569),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );

    canvas.restore();
  }

  void _drawTile(Canvas canvas, BoardTile tile, TileGeometry geom) {
    final r = geom.rect;
    final prop = viewModel.propertyStateOf(tile.index);
    final owner = viewModel.playerById(prop.ownerId);

    final baseColor = geom.side == TileSide.corner
        ? const Color(0xFFEFF4F9)
        : const Color(0xFFFFFFFF);
    canvas.drawRect(r, Paint()..color = baseColor);

    if (owner != null) {
      canvas.drawRect(
        r,
        Paint()..color = owner.color.withValues(alpha: 0.11),
      );
      final ownerRibbon = _outerRibbonRect(r, geom.side);
      canvas.drawRect(ownerRibbon, Paint()..color = owner.color);
    }

    if (geom.side == TileSide.corner) {
      _drawCornerContent(canvas, tile, r);
    } else {
      _drawEdgeTileContent(canvas, tile, geom, prop);
    }

    if (prop.isMortgaged) {
      _drawMortgagedBadge(canvas, r);
    }

    canvas.drawRect(
      r,
      Paint()
        ..color = const Color(0xFF334155)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  Rect _outerRibbonRect(Rect r, TileSide side) {
    const t = 8.0;
    switch (side) {
      case TileSide.bottom:
        return Rect.fromLTWH(r.left, r.bottom - t, r.width, t);
      case TileSide.top:
        return Rect.fromLTWH(r.left, r.top, r.width, t);
      case TileSide.left:
        return Rect.fromLTWH(r.left, r.top, t, r.height);
      case TileSide.right:
        return Rect.fromLTWH(r.right - t, r.top, t, r.height);
      case TileSide.corner:
        return Rect.zero;
    }
  }

  void _drawCornerContent(Canvas canvas, BoardTile tile, Rect r) {
    final isMoscow = viewModel.selectedBoardId == GameBoardId.moscow;
    switch (tile.type) {
      case TileType.start:
        canvas.drawCircle(
          r.center - const Offset(0, 18),
          40,
          Paint()..color = const Color(0x220EA5E9),
        );
        _paintText(
          canvas,
          text: 'СТАРТ',
          center: r.center - const Offset(0, 26),
          maxWidth: r.width - 20,
          style: const TextStyle(
            color: Color(0xFF0284C7),
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        );
        _paintText(
          canvas,
          text: isMoscow
              ? 'Въезд в Москву\n+200 млн'
              : 'Въезд в Белый\n+200 млн',
          center: r.center + const Offset(0, 26),
          maxWidth: r.width - 18,
          style: const TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 16,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        );

      case TileType.jail:
        final cellRect = Rect.fromLTWH(r.right - 122, r.top + 4, 118, 118);
        canvas.drawRRect(
          RRect.fromRectAndRadius(cellRect, const Radius.circular(10)),
          Paint()..color = const Color(0xFFDBEAFE),
        );
        final barPaint = Paint()
          ..color = const Color(0xFF1E3A8A)
          ..strokeWidth = 2.8;
        for (var i = 1; i <= 4; i++) {
          final x = cellRect.left + i * (cellRect.width / 5);
          canvas.drawLine(
            Offset(x, cellRect.top + 10),
            Offset(x, cellRect.bottom - 30),
            barPaint,
          );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(cellRect, const Radius.circular(10)),
          Paint()
            ..color = const Color(0xFF1E3A8A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
        _paintText(
          canvas,
          text: 'ПОЛИЦИЯ',
          center: Offset(cellRect.center.dx, cellRect.bottom - 15),
          maxWidth: 112,
          style: const TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        );
        _paintText(
          canvas,
          text: 'Просто\nвизит',
          center: Offset(r.left + 64, r.bottom - 28),
          maxWidth: 120,
          style: const TextStyle(
            color: Color(0xFF334155),
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        );

      case TileType.freeParking:
        canvas.drawCircle(
          r.center - const Offset(0, 18),
          38,
          Paint()..color = const Color(0x2210B981),
        );
        _paintText(
          canvas,
          text: isMoscow ? 'ПАРК\nЗАРЯДЬЕ' : 'ПАРК\nОТДЫХА',
          center: r.center - const Offset(0, 14),
          maxWidth: r.width - 20,
          style: const TextStyle(
            color: Color(0xFF059669),
            fontSize: 21,
            fontWeight: FontWeight.w900,
            height: 1.1,
          ),
        );
        _paintText(
          canvas,
          text: isMoscow ? 'У стен Кремля' : 'Набережная Обши',
          center: r.center + const Offset(0, 44),
          maxWidth: r.width - 16,
          style: const TextStyle(
            color: Color(0xFF475569),
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        );

      case TileType.goToJail:
        canvas.drawCircle(
          r.center - const Offset(0, 18),
          38,
          Paint()..color = const Color(0x22EF4444),
        );
        _paintText(
          canvas,
          text: 'ПАТРУЛЬ!',
          center: r.center - const Offset(0, 22),
          maxWidth: r.width - 16,
          style: const TextStyle(
            color: Color(0xFFDC2626),
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        );
        _paintText(
          canvas,
          text: 'В отдел полиции',
          center: r.center + const Offset(0, 28),
          maxWidth: r.width - 14,
          style: const TextStyle(
            color: Color(0xFF1E293B),
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
          ),
        );

      default:
        break;
    }
  }

  void _drawEdgeTileContent(
    Canvas canvas,
    BoardTile tile,
    TileGeometry geom,
    PropertyState prop,
  ) {
    final r = geom.rect;
    const h = BoardLayoutGeometry.headerThickness;

    Rect? headerRect;
    Rect contentRect = r;

    if (tile.group != null) {
      switch (geom.side) {
        case TileSide.bottom:
          headerRect = Rect.fromLTWH(r.left, r.top, r.width, h);
          contentRect = Rect.fromLTWH(
            r.left + 4,
            r.top + h + 4,
            r.width - 8,
            r.height - h - 14,
          );
        case TileSide.top:
          headerRect = Rect.fromLTWH(r.left, r.bottom - h, r.width, h);
          contentRect = Rect.fromLTWH(
            r.left + 4,
            r.top + 10,
            r.width - 8,
            r.height - h - 14,
          );
        case TileSide.left:
          headerRect = Rect.fromLTWH(r.right - h, r.top, h, r.height);
          contentRect = Rect.fromLTWH(
            r.left + 10,
            r.top + 4,
            r.width - h - 14,
            r.height - 8,
          );
        case TileSide.right:
          headerRect = Rect.fromLTWH(r.left, r.top, h, r.height);
          contentRect = Rect.fromLTWH(
            r.left + h + 4,
            r.top + 4,
            r.width - h - 14,
            r.height - 8,
          );
        case TileSide.corner:
          break;
      }

      if (headerRect != null) {
        canvas.drawRect(headerRect, Paint()..color = tile.group!.color);
        canvas.drawRect(
          headerRect,
          Paint()
            ..color = const Color(0xFF334155)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        _drawBuildings(canvas, headerRect, geom.side, prop.level);
      }
    } else {
      contentRect = r.deflate(8);
    }

    String? badge;
    IconData? badgeIcon;
    Color badgeColor = const Color(0xFF0F172A);
    switch (tile.type) {
      case TileType.transport:
        badge = 'ТРАНСПОРТ';
        badgeColor = const Color(0xFF1E3A8A);
      case TileType.utility:
        badge = 'СЕРВИС';
        badgeColor = const Color(0xFF0D9488);
      case TileType.chance:
        badgeIcon = Icons.newspaper_rounded;
        badgeColor = const Color(0xFF0284C7);
      case TileType.chest:
        badgeIcon = Icons.account_balance_rounded;
        badgeColor = const Color(0xFF0D9488);
      case TileType.tax:
        badge = 'НАЛОГ';
        badgeColor = const Color(0xFFDC2626);
      default:
        break;
    }

    final isVerticalCard =
        geom.side == TileSide.bottom || geom.side == TileSide.top;

    if (badgeIcon != null) {
      final badgeY =
          isVerticalCard ? contentRect.top + 18 : contentRect.top + 16;
      _paintText(
        canvas,
        text: String.fromCharCode(badgeIcon.codePoint),
        center: Offset(contentRect.center.dx, badgeY),
        maxWidth: contentRect.width,
        maxLines: 1,
        style: TextStyle(
          color: badgeColor,
          fontSize: 22,
          fontFamily: badgeIcon.fontFamily,
          package: badgeIcon.fontPackage,
        ),
      );
    } else if (badge != null) {
      final badgeY =
          isVerticalCard ? contentRect.top + 18 : contentRect.top + 15;
      _paintText(
        canvas,
        text: badge,
        center: Offset(contentRect.center.dx, badgeY),
        maxWidth: contentRect.width,
        style: TextStyle(
          color: badgeColor,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      );
    }

    final titleCenterY = isVerticalCard
        ? contentRect.center.dy - (tile.price > 0 || tile.taxAmount > 0 ? 10 : 0)
        : contentRect.center.dy -
            (tile.price > 0 || tile.taxAmount > 0 ? 8 : -4);

    _paintText(
      canvas,
      text: tile.shortName,
      center: Offset(contentRect.center.dx, titleCenterY),
      maxWidth: contentRect.width - 2,
      maxLines: 3,
      style: const TextStyle(
        color: Color(0xFF0F172A),
        fontSize: 13.2,
        fontWeight: FontWeight.w800,
        height: 1.12,
      ),
    );

    final priceLabel = tile.isPurchasable
        ? '${tile.price} млн'
        : (tile.taxAmount > 0 ? '-${tile.taxAmount} млн' : null);

    if (priceLabel != null) {
      _paintText(
        canvas,
        text: priceLabel,
        center: Offset(contentRect.center.dx, contentRect.bottom - 12),
        maxWidth: contentRect.width,
        maxLines: 1,
        style: TextStyle(
          color: tile.taxAmount > 0
              ? const Color(0xFFDC2626)
              : const Color(0xFF334155),
          fontSize: 12.2,
          fontWeight: FontWeight.w900,
        ),
      );
    }
  }

  void _drawBuildings(
    Canvas canvas,
    Rect headerRect,
    TileSide side,
    int level,
  ) {
    if (level <= 0) return;
    final horizontal = side == TileSide.bottom || side == TileSide.top;

    if (level >= 5) {
      // Business Center (Бизнес-центр ★)
      final centerRect = Rect.fromCenter(
        center: headerRect.center,
        width: horizontal ? 34 : 20,
        height: horizontal ? 18 : 34,
      );
      final rrect =
          RRect.fromRectAndRadius(centerRect, const Radius.circular(5));
      canvas.drawRRect(rrect, Paint()..color = const Color(0xFF0F172A));
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _paintText(
        canvas,
        text: '★',
        center: headerRect.center,
        maxWidth: 24,
        style: const TextStyle(
          color: Color(0xFF38BDF8),
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
      );
      return;
    }

    // 1..4 branches (Филиалы)
    const boxSize = 14.0;
    const gap = 4.0;
    final totalSpan = level * boxSize + (level - 1) * gap;
    for (var i = 0; i < level; i++) {
      final offset = -totalSpan / 2 + boxSize / 2 + i * (boxSize + gap);
      final center = horizontal
          ? Offset(headerRect.center.dx + offset, headerRect.center.dy)
          : Offset(headerRect.center.dx, headerRect.center.dy + offset);
      final branchRect =
          Rect.fromCenter(center: center, width: boxSize, height: boxSize);
      final rrect =
          RRect.fromRectAndRadius(branchRect, const Radius.circular(3.5));
      canvas.drawRRect(rrect, Paint()..color = const Color(0xFFF8FAFC));
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = const Color(0xFF0F172A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  void _drawMortgagedBadge(Canvas canvas, Rect r) {
    canvas.drawRect(
      r,
      Paint()..color = const Color(0x55334155),
    );
    final pill = Rect.fromCenter(center: r.center, width: 76, height: 22);
    final rrect = RRect.fromRectAndRadius(pill, const Radius.circular(6));
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFDC2626));
    _paintText(
      canvas,
      text: 'ЗАЛОГ',
      center: r.center,
      maxWidth: 72,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w900,
        letterSpacing: 1,
      ),
    );
  }

  void _drawHighlights(Canvas canvas) {
    final pulse = 0.55 + 0.45 * sin(_pulseTime * 4.5);

    final activePos = viewModel.currentPlayer?.position;
    if (activePos != null) {
      final r = BoardLayoutGeometry.tiles[activePos].rect;
      canvas.drawRect(
        r.deflate(2),
        Paint()
          ..color = (viewModel.currentPlayer?.color ?? const Color(0xFF38BDF8))
              .withValues(alpha: 0.45 + 0.35 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      );
    }

    final selected = viewModel.selectedTileIndex;
    if (selected != null) {
      final r = BoardLayoutGeometry.tiles[selected].rect;
      canvas.drawRect(
        r.deflate(3),
        Paint()
          ..color = const Color(0xFF0284C7).withValues(alpha: 0.7 + 0.3 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5,
      );
    }
  }

  void _drawInvestorHeatmapLayer(Canvas canvas, List<BoardTile> tiles) {
    final pulse = 0.5 + 0.5 * sin(_pulseTime * 3.8);

    for (var i = 0; i < tiles.length; i++) {
      final tile = tiles[i];
      if (!tile.isPurchasable) continue;
      final heat = viewModel.classifyTileForInvestorHeatmap(i);
      if (heat == null) continue;

      final geom = BoardLayoutGeometry.tiles[i];
      final r = geom.rect;

      final (Color fillAccent, Color badgeFill, String label) = switch (heat) {
        InvestorTileHeat.highDangerEnemy => (
          const Color(0xFFEF4444),
          const Color(0xFFDC2626),
          'ОПАСНО',
        ),
        InvestorTileHeat.monopolyKey => (
          const Color(0xFFF59E0B),
          const Color(0xFFD97706),
          'КЛЮЧ ★',
        ),
        InvestorTileHeat.yourAsset => (
          const Color(0xFF10B981),
          const Color(0xFF059669),
          'ДОХОД',
        ),
      };

      canvas.drawRect(
        r.deflate(1.5),
        Paint()..color = fillAccent.withValues(alpha: 0.16 + 0.08 * pulse),
      );
      canvas.drawRect(
        r.deflate(2.5),
        Paint()
          ..color = fillAccent.withValues(alpha: 0.80 + 0.20 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.8,
      );

      const h = BoardLayoutGeometry.headerThickness;
      final hasDistrictBar = tile.group != null;
      final badgeCenter = switch (geom.side) {
        TileSide.bottom => Offset(
          r.center.dx,
          hasDistrictBar ? r.top + h + 13 : r.bottom - 34,
        ),
        TileSide.top => Offset(
          r.center.dx,
          hasDistrictBar ? r.top + 18 : r.bottom - 34,
        ),
        TileSide.left => Offset(
          r.left + 44,
          hasDistrictBar ? r.top + 15 : r.bottom - 26,
        ),
        TileSide.right => Offset(
          r.right - 44,
          hasDistrictBar ? r.top + 15 : r.bottom - 26,
        ),
        TileSide.corner => r.center,
      };

      final pillRect = Rect.fromCenter(
        center: badgeCenter,
        width: 72,
        height: 17,
      );
      final pillRRect =
          RRect.fromRectAndRadius(pillRect, const Radius.circular(5.5));
      canvas.drawRRect(pillRRect, Paint()..color = badgeFill);
      canvas.drawRRect(
        pillRRect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      _paintText(
        canvas,
        text: label,
        center: badgeCenter,
        maxWidth: 68,
        maxLines: 1,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      );
    }
  }

  void _paintText(
    Canvas canvas, {
    required String text,
    required Offset center,
    required double maxWidth,
    required TextStyle style,
    int maxLines = 2,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);

    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
  }
}
