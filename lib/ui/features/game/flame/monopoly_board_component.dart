import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/models/board_art_resolver.dart';
import '../../../../domain/models/board_tile.dart';
import '../../../../domain/models/custom_board_map.dart';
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
  final Map<int, int> _lastBuildingLevels = <int, int>{};
  final Map<int, double> _buildingPopAnim = <int, double>{};
  final Map<String, ui.Image> _centerArtCache = <String, ui.Image>{};
  final Set<String> _centerArtLoading = <String>{};

  void _ensureCenterArtLoaded(String assetPath) {
    if (_centerArtCache.containsKey(assetPath) ||
        _centerArtLoading.contains(assetPath)) {
      return;
    }
    _centerArtLoading.add(assetPath);
    () async {
      try {
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List();
        final completer = Completer<ui.Image>();
        ui.decodeImageFromList(bytes, completer.complete);
        final image = await completer.future;
        _centerArtCache[assetPath] = image;
      } catch (_) {
        // Fallback smoothly to procedural map if asset is unavailable.
      }
    }();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _pulseTime += dt;

    for (final entry in viewModel.properties.entries) {
      final prev = _lastBuildingLevels[entry.key] ?? 0;
      final curr = entry.value.level;
      if (curr > prev) {
        _buildingPopAnim[entry.key] = 1.0;
      }
      _lastBuildingLevels[entry.key] = curr;
    }

    if (_buildingPopAnim.isNotEmpty) {
      final done = <int>[];
      for (final key in _buildingPopAnim.keys) {
        final next = _buildingPopAnim[key]! - dt * 2.4;
        if (next <= 0) {
          done.add(key);
        } else {
          _buildingPopAnim[key] = next;
        }
      }
      for (final key in done) {
        _buildingPopAnim.remove(key);
      }
    }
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
        RRect.fromRectAndRadius(outerRect, const Radius.circular(26));

    // Tabletop 3D drop shadow & thick beveled Switch board base
    canvas.drawRRect(
      frameRRect.shift(const Offset(0, 16)),
      Paint()..color = const Color(0x88000000),
    );
    canvas.drawRRect(
      frameRRect.inflate(6),
      Paint()..color = const Color(0xFF0A1220),
    );

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(size, size),
        const <Color>[Color(0xFFFAF8F2), Color(0xFFE5E9F0)],
      );
    canvas.drawRRect(frameRRect, bgPaint);

    // Subtle cardboard grain lines for tactile feel
    final grainPaint = Paint()
      ..color = const Color(0x080F172A)
      ..strokeWidth = 1;
    for (var i = 36.0; i < size; i += 44.0) {
      canvas.drawLine(Offset(i, 12), Offset(i, size - 12), grainPaint);
    }

    // Outer lacquered bezel + top-left specular highlight
    canvas.drawRRect(
      frameRRect.deflate(4),
      Paint()
        ..color = const Color(0xFF0F172A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );
    canvas.drawRRect(
      frameRRect.deflate(1),
      Paint()
        ..color = const Color(0x55FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  void _drawCenterCourtyard(Canvas canvas) {
    const c = BoardLayoutGeometry.cornerSize;
    const span = BoardLayoutGeometry.boardSize - c * 2;
    const innerRect = Rect.fromLTWH(c, c, span, span);
    final isMoscow = viewModel.effectiveDeckBoardId == GameBoardId.moscow;
    final customBoard = viewModel.customBoard;
    final artPath = resolveBoardCenterArtAssetPath(
      boardId: viewModel.effectiveDeckBoardId,
      customBoard: customBoard,
    );
    _ensureCenterArtLoaded(artPath);
    final artImage = _centerArtCache[artPath];

    if (artImage != null) {
      canvas.save();
      canvas.clipRect(innerRect);
      canvas.drawImageRect(
        artImage,
        Rect.fromLTWH(
          0,
          0,
          artImage.width.toDouble(),
          artImage.height.toDouble(),
        ),
        innerRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
      _drawLivingCityOverlay(canvas, innerRect, hasRasterArt: true);
    } else {
      if (customBoard != null) {
        _drawCustomSchematicCityMap(canvas, innerRect, customBoard);
      } else if (isMoscow) {
        _drawMoscowSchematicCityMap(canvas, innerRect);
      } else {
        _drawSchematicCityMap(canvas, innerRect);
      }
      _drawLivingCityOverlay(canvas, innerRect, hasRasterArt: false);
    }

    // Inner cartographic frame
    canvas.drawRect(
      innerRect.deflate(12),
      Paint()
        ..color = customBoard != null
            ? const Color(0x440EA5E9)
            : (isMoscow ? const Color(0x44DC2626) : const Color(0x440284C7))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final customChanceTitle = customBoard != null
        ? _wrapDeckLabel(customBoard.effectiveChanceDeckTitle)
        : null;
    final customChestTitle = customBoard != null
        ? _wrapDeckLabel(customBoard.effectiveChestDeckTitle)
        : null;

    // Card decks: newspaper (top-left) & city administration (bottom-right)
    _drawDeckSlot(
      canvas,
      center: const Offset(c + 205, c + 195),
      angle: -0.35,
      cardWidth: 236,
      title: customChanceTitle ??
          (isMoscow ? 'ВЕЧЕРНЯЯ\nМОСКВА' : 'БЕЛЬСКАЯ\nПРАВДА'),
      titleFontSize: customChanceTitle != null
          ? (customChanceTitle.length > 18 ? 14.5 : 17)
          : 20,
      subtitle: customBoard != null
          ? customBoard.cityTitle
          : (isMoscow ? 'Городская газета' : 'Районная газета'),
      accent: const Color(0xFF0284C7),
    );
    _drawDeckSlot(
      canvas,
      center: const Offset(c + span - 210, c + span - 195),
      angle: -0.35,
      cardWidth: 252,
      title: customChestTitle ??
          (isMoscow ? 'МЭРИЯ\nМОСКВЫ' : 'АДМИНИСТРАЦИЯ\nГОРОДА'),
      titleFontSize: customChestTitle != null && customChestTitle.length > 18
          ? 14.5
          : 17,
      subtitle: customBoard != null
          ? 'События поля'
          : (isMoscow ? 'Столица России' : 'Муниципальный округ'),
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

    if (customBoard != null) {
      _drawCustomCityEmblem(canvas, center - const Offset(0, 88), customBoard);
    } else if (isMoscow) {
      _drawMoscowKremlinEmblem(canvas, center - const Offset(0, 88));
    } else {
      _drawFoundingStoneEmblem(canvas, center - const Offset(0, 88));
    }

    _paintText(
      canvas,
      text: customBoard != null
          ? customBoard.cityTitle.toUpperCase()
          : (isMoscow ? 'МОСКВА' : 'БЕЛЫЙ'),
      center: center + const Offset(0, 8),
      maxWidth: 520,
      style: TextStyle(
        color: const Color(0xFF0F172A),
        fontSize: customBoard != null && customBoard.cityTitle.length > 9
            ? 42
            : 58,
        fontWeight: FontWeight.w900,
        letterSpacing: customBoard != null ? 4 : 8,
      ),
    );
    _paintText(
      canvas,
      text: customBoard != null
          ? customBoard.regionSubtitle.toUpperCase()
          : (isMoscow
              ? 'РУССКИЙ МИЛЛИОНЕР • СТОЛИЦА'
              : 'РУССКИЙ МИЛЛИОНЕР • ТВЕРСКАЯ ОБЛ.'),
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

  void _drawLivingCityOverlay(
    Canvas canvas,
    Rect innerRect, {
    bool hasRasterArt = false,
  }) {
    canvas.save();
    canvas.clipRect(innerRect);

    // Gentle day/evening cycle tint over the central city map
    final cycle = 0.5 - 0.5 * cos(_pulseTime * 0.14);
    if (cycle > 0.15) {
      canvas.drawRect(
        innerRect,
        Paint()
          ..color =
              const Color(0xFF0F172A).withValues(alpha: cycle * 0.16),
      );
    }

    const carColors = <Color>[
      Color(0xFFEF4444),
      Color(0xFF38BDF8),
      Color(0xFFF59E0B),
      Color(0xFF10B981),
    ];

    if (!hasRasterArt) {
      // Animated tiny cars cruising along horizontal & vertical city avenues
      for (var i = 0; i < 4; i++) {
        final t = ((_pulseTime * (0.045 + i * 0.008)) + i * 0.27) % 1.0;
        if (i.isEven) {
          final y = innerRect.top + innerRect.height * (i == 0 ? 0.42 : 0.62);
          final x = i == 0
              ? ui.lerpDouble(innerRect.left - 24, innerRect.right + 24, t)!
              : ui.lerpDouble(innerRect.right + 24, innerRect.left - 24, t)!;
          _drawMiniVehicle(canvas, Offset(x, y), carColors[i],
              horizontal: true, twilight: cycle);
        } else {
          final x = innerRect.left + innerRect.width * (i == 1 ? 0.37 : 0.63);
          final y = i == 1
              ? ui.lerpDouble(innerRect.top - 24, innerRect.bottom + 24, t)!
              : ui.lerpDouble(innerRect.bottom + 24, innerRect.top - 24, t)!;
          _drawMiniVehicle(canvas, Offset(x, y), carColors[i],
              horizontal: false, twilight: cycle);
        }
      }

      // Soft drifting clouds & Ferris wheel landmark
      _drawFerrisWheel(
        canvas,
        center: Offset(innerRect.left + 115, innerRect.bottom - 125),
        radius: 44,
      );
      _drawDynamicCitySkyline(canvas, innerRect, cycle);
    }

    for (var i = 0; i < 3; i++) {
      final t = ((_pulseTime * 0.015) + i * 0.34) % 1.0;
      final cx = ui.lerpDouble(innerRect.left - 90, innerRect.right + 90, t)!;
      final cy = innerRect.top + 65 + i * 110;
      final cloudPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.24 - cycle * 0.08);
      canvas.drawCircle(Offset(cx, cy), 28, cloudPaint);
      canvas.drawCircle(Offset(cx + 22, cy + 5), 22, cloudPaint);
      canvas.drawCircle(Offset(cx - 20, cy + 6), 20, cloudPaint);
    }

    // Gentle evening rain/fireflies when twilight hits
    if (cycle > 0.45) {
      for (var i = 0; i < 14; i++) {
        final fx = innerRect.left +
            ((i * 73 + sin(_pulseTime * 0.8 + i) * 35) % innerRect.width);
        final fy = innerRect.top +
            ((i * 97 + cos(_pulseTime * 0.6 + i) * 30) % innerRect.height);
        final glowAlpha = (0.35 + 0.45 * sin(_pulseTime * 3.1 + i)) * cycle;
        canvas.drawCircle(
          Offset(fx, fy),
          2.6,
          Paint()..color = const Color(0xFFFDE047).withValues(alpha: glowAlpha),
        );
      }
    }

    // Victory celebration sparkles when a player wins
    if (viewModel.phase == TurnPhase.gameOver) {
      for (var i = 0; i < 18; i++) {
        final seed = i * 1.37;
        final x = innerRect.left +
            innerRect.width * ((0.1 + (sin(seed + _pulseTime * 0.7) * 0.5 + 0.5) * 0.8));
        final y = innerRect.top +
            ((_pulseTime * (75 + (i % 4) * 20) + i * 95) % innerRect.height);
        final color = carColors[i % carColors.length];
        canvas.drawCircle(
          Offset(x, y),
          4.5,
          Paint()..color = color.withValues(alpha: 0.75),
        );
      }
    }

    canvas.restore();
  }

  void _drawFerrisWheel(
    Canvas canvas, {
    required Offset center,
    required double radius,
  }) {
    final spokePaint = Paint()
      ..color = const Color(0x660F172A)
      ..strokeWidth = 1.8;
    // Support A-frame legs
    canvas.drawLine(
      center,
      center + Offset(-radius * 0.55, radius * 1.05),
      spokePaint..strokeWidth = 3,
    );
    canvas.drawLine(
      center,
      center + Offset(radius * 0.55, radius * 1.05),
      spokePaint,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0x8838BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    const cabinColors = <Color>[
      Color(0xFFEF4444),
      Color(0xFFF59E0B),
      Color(0xFF10B981),
      Color(0xFF6366F1),
    ];
    for (var i = 0; i < 8; i++) {
      final angle = _pulseTime * 0.28 + i * (pi / 4);
      final pt = center + Offset(cos(angle) * radius, sin(angle) * radius);
      canvas.drawLine(
        center,
        pt,
        Paint()
          ..color = const Color(0x44334155)
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(pt, 4.2, Paint()..color = cabinColors[i % 4]);
    }
    canvas.drawCircle(center, 5, Paint()..color = const Color(0xFF0F172A));
  }

  void _drawDynamicCitySkyline(Canvas canvas, Rect innerRect, double cycle) {
    final totalBuildings = viewModel.properties.values
        .fold<int>(0, (sum, p) => sum + p.level);
    final towerCount = (3 + totalBuildings ~/ 2).clamp(3, 10);
    final baseLineY = innerRect.bottom - 38;
    final startX = innerRect.right - 260;

    for (var i = 0; i < towerCount; i++) {
      final w = 16.0 + (i % 3) * 4;
      final h = 22.0 + ((i * 17) % 34);
      final x = startX + i * 22.0;
      final rect = Rect.fromLTWH(x, baseLineY - h, w, h);
      canvas.drawRect(
        rect,
        Paint()
          ..color = (i.isEven
                  ? const Color(0xFF1E293B)
                  : const Color(0xFF334155))
              .withValues(alpha: 0.42),
      );
      if (cycle > 0.25) {
        final winPaint = Paint()
          ..color = const Color(0xFFFDE047).withValues(alpha: 0.55 * cycle);
        for (var wy = rect.top + 5; wy < rect.bottom - 5; wy += 7) {
          canvas.drawRect(Rect.fromLTWH(x + 4, wy, 3, 3), winPaint);
          if (w >= 18) {
            canvas.drawRect(Rect.fromLTWH(x + 10, wy, 3, 3), winPaint);
          }
        }
      }
    }
  }

  void _drawMiniVehicle(
    Canvas canvas,
    Offset center,
    Color bodyColor, {
    required bool horizontal,
    required double twilight,
  }) {
    final w = horizontal ? 16.0 : 9.0;
    final h = horizontal ? 9.0 : 16.0;
    final rect = Rect.fromCenter(center: center, width: w, height: h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.shift(const Offset(1, 2)), const Radius.circular(3)),
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      Paint()..color = bodyColor,
    );
    if (twilight > 0.25) {
      canvas.drawCircle(
        center + (horizontal ? const Offset(8, 0) : const Offset(0, 8)),
        4.5,
        Paint()..color = const Color(0xFFFDE047).withValues(alpha: twilight * 0.45),
      );
    }
  }

  String _wrapDeckLabel(String text) {
    final upper = text.toUpperCase();
    final words = upper.split(RegExp(r'\s+'));
    if (words.length >= 2 && upper.length > 12) {
      final mid = (words.length / 2).ceil();
      return '${words.take(mid).join(' ')}\n${words.skip(mid).join(' ')}';
    }
    return upper;
  }

  /// Procedurally generates a themed schematic city map & skyline for custom
  /// boards based on [customBoard.styleKeywords] and [customBoard.cityTitle].
  void _drawCustomSchematicCityMap(
    Canvas canvas,
    Rect innerRect,
    CustomBoardMap customBoard,
  ) {
    final lower =
        '${customBoard.styleKeywords} ${customBoard.cityTitle}'.toLowerCase();
    final seed =
        customBoard.cityTitle.hashCode ^ customBoard.styleKeywords.hashCode;
    final rng = Random(seed);

    final isSpace = lower.contains('космос') ||
        lower.contains('марс') ||
        lower.contains('галакт') ||
        lower.contains('орбит') ||
        lower.contains('space');
    final isCyber = lower.contains('кибер') ||
        lower.contains('неон') ||
        lower.contains('хакер') ||
        lower.contains('cyber');
    final isSea = lower.contains('пират') ||
        lower.contains('море') ||
        lower.contains('океан') ||
        lower.contains('курорт') ||
        lower.contains('пляж');

    final Color bgTop;
    final Color bgBottom;
    final Color accentPrimary;
    final Color accentSecondary;
    final Color roadColor;

    if (isSpace) {
      bgTop = const Color(0xFFE0EAFF);
      bgBottom = const Color(0xFFC7D7F5);
      accentPrimary = const Color(0xFF4F46E5);
      accentSecondary = const Color(0xFF0EA5E9);
      roadColor = const Color(0xFF93C5FD);
    } else if (isCyber) {
      bgTop = const Color(0xFFE7E5FB);
      bgBottom = const Color(0xFFD5EBF8);
      accentPrimary = const Color(0xFF9333EA);
      accentSecondary = const Color(0xFF06B6D4);
      roadColor = const Color(0xFFC084FC);
    } else if (isSea) {
      bgTop = const Color(0xFFE0F7FA);
      bgBottom = const Color(0xFFCCFBF1);
      accentPrimary = const Color(0xFF0284C7);
      accentSecondary = const Color(0xFF0D9488);
      roadColor = const Color(0xFF7DD3FC);
    } else {
      bgTop = const Color(0xFFEFF5FB);
      bgBottom = const Color(0xFFDDE8F4);
      accentPrimary = const Color(0xFF2563EB);
      accentSecondary = const Color(0xFF10B981);
      roadColor = const Color(0xFF94A3B8);
    }

    canvas.save();
    canvas.clipRect(innerRect);

    // Base gradient
    canvas.drawRect(
      innerRect,
      Paint()
        ..shader = ui.Gradient.linear(
          innerRect.topLeft,
          innerRect.bottomRight,
          <Color>[bgTop, bgBottom],
        ),
    );

    final c = innerRect.center;
    final w = innerRect.width;
    final h = innerRect.height;

    if (isSpace) {
      // Orbital rings & crater zones
      for (var i = 1; i <= 4; i++) {
        canvas.drawCircle(
          c,
          w * (0.14 * i),
          Paint()
            ..color = accentPrimary.withValues(alpha: 0.16)
            ..style = PaintingStyle.stroke
            ..strokeWidth = i.isEven ? 2.5 : 1.5,
        );
      }
      for (var i = 0; i < 10; i++) {
        final px = innerRect.left + rng.nextDouble() * w;
        final py = innerRect.top + rng.nextDouble() * h;
        final r = 14 + rng.nextDouble() * 34;
        canvas.drawCircle(
          Offset(px, py),
          r,
          Paint()..color = accentSecondary.withValues(alpha: 0.11),
        );
      }
    } else {
      // Procedural districts / parks / islands
      for (var i = 0; i < 9; i++) {
        final bw = 70 + rng.nextDouble() * 120;
        final bh = 55 + rng.nextDouble() * 100;
        final bx = innerRect.left + 40 + rng.nextDouble() * (w - bw - 80);
        final by = innerRect.top + 40 + rng.nextDouble() * (h - bh - 80);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, by, bw, bh),
            Radius.circular(isSea ? 28 : 14),
          ),
          Paint()
            ..color = (i.isEven ? accentSecondary : accentPrimary)
                .withValues(alpha: 0.10),
        );
      }

      // Winding river / cyber highway / sea channel
      final river = Path()
        ..moveTo(innerRect.left - 20, innerRect.top + h * (0.25 + rng.nextDouble() * 0.25))
        ..cubicTo(
          innerRect.left + w * 0.35,
          innerRect.top + h * (0.15 + rng.nextDouble() * 0.3),
          innerRect.left + w * 0.65,
          innerRect.top + h * (0.55 + rng.nextDouble() * 0.3),
          innerRect.right + 20,
          innerRect.top + h * (0.45 + rng.nextDouble() * 0.3),
        );
      canvas.drawPath(
        river,
        Paint()
          ..color = accentSecondary.withValues(alpha: 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSea ? 64 : 36
          ..strokeCap = StrokeCap.round,
      );
    }

    // Procedural street / route network
    final roadPaint = Paint()
      ..color = roadColor.withValues(alpha: 0.42)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      final offset = (i + 1) / 7;
      canvas.drawLine(
        Offset(innerRect.left, innerRect.top + h * offset),
        Offset(innerRect.right, innerRect.top + h * offset),
        roadPaint,
      );
      canvas.drawLine(
        Offset(innerRect.left + w * offset, innerRect.top),
        Offset(innerRect.left + w * offset, innerRect.bottom),
        roadPaint,
      );
    }
    // Two diagonal avenues through city center
    canvas.drawLine(
      innerRect.topLeft + const Offset(40, 40),
      innerRect.bottomRight - const Offset(40, 40),
      roadPaint..strokeWidth = 4.5,
    );
    canvas.drawLine(
      innerRect.topRight + const Offset(-40, 40),
      innerRect.bottomLeft + const Offset(40, -40),
      roadPaint,
    );

    canvas.restore();
  }

  /// Procedural themed emblem & city skyline silhouette for custom boards.
  void _drawCustomCityEmblem(
    Canvas canvas,
    Offset center,
    CustomBoardMap customBoard,
  ) {
    final lower =
        '${customBoard.styleKeywords} ${customBoard.cityTitle}'.toLowerCase();
    final seed =
        customBoard.cityTitle.hashCode ^ customBoard.styleKeywords.hashCode;
    final rng = Random(seed);

    final isSpace = lower.contains('космос') ||
        lower.contains('марс') ||
        lower.contains('галакт');
    final isCyber = lower.contains('кибер') || lower.contains('неон');
    final primary = isSpace
        ? const Color(0xFF4F46E5)
        : (isCyber ? const Color(0xFF9333EA) : const Color(0xFF0284C7));
    final secondary = isSpace
        ? const Color(0xFF38BDF8)
        : (isCyber ? const Color(0xFF06B6D4) : const Color(0xFF10B981));

    // Outer circular medallion
    canvas.drawCircle(
      center,
      46,
      Paint()
        ..shader = ui.Gradient.linear(
          center - const Offset(0, 46),
          center + const Offset(0, 46),
          <Color>[primary, secondary],
        ),
    );
    canvas.drawCircle(
      center,
      42,
      Paint()
        ..color = const Color(0xFFF8FAFC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Procedural 5-building skyline silhouette inside the medallion
    const widths = <double>[10, 12, 14, 11, 9];
    var x = center.dx - 28;
    final baseY = center.dy + 18;
    for (var i = 0; i < widths.length; i++) {
      final bh = 18.0 + rng.nextInt(26);
      final rect = Rect.fromLTWH(x, baseY - bh, widths[i], bh);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()..color = const Color(0xFFF8FAFC),
      );
      x += widths[i] + 1.5;
    }

    if (isSpace) {
      // Orbital arc over the skyline
      canvas.drawArc(
        Rect.fromCenter(center: center, width: 76, height: 28),
        -0.3,
        3.7,
        false,
        Paint()
          ..color = const Color(0xFFFDE047)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    // Small banner with city initials at the bottom of the medallion
    final initial = customBoard.cityTitle.trim().isNotEmpty
        ? customBoard.cityTitle.trim()[0].toUpperCase()
        : '★';
    _paintText(
      canvas,
      text: initial,
      center: center + const Offset(0, 29),
      maxWidth: 40,
      style: const TextStyle(
        color: Color(0xFFF8FAFC),
        fontSize: 13,
        fontWeight: FontWeight.w900,
      ),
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
    final isMoscow = viewModel.effectiveDeckBoardId == GameBoardId.moscow;
    final customTitle = viewModel.customBoard?.cityTitle;
    switch (tile.type) {
      case TileType.start:
        // Switch-style corner gold glow + bold red GO arrow
        canvas.drawCircle(
          r.center - const Offset(0, 12),
          54,
          Paint()..color = const Color(0x1E0EA5E9),
        );
        final arrowY = r.bottom - 34;
        final arrowPath = Path()
          ..moveTo(r.right - 28, arrowY - 6)
          ..lineTo(r.left + 48, arrowY - 6)
          ..lineTo(r.left + 48, arrowY - 14)
          ..lineTo(r.left + 22, arrowY)
          ..lineTo(r.left + 48, arrowY + 14)
          ..lineTo(r.left + 48, arrowY + 6)
          ..lineTo(r.right - 28, arrowY + 6)
          ..close();
        canvas.drawPath(
          arrowPath.shift(const Offset(0, 2)),
          Paint()..color = const Color(0x33000000),
        );
        canvas.drawPath(arrowPath, Paint()..color = const Color(0xFFDC2626));

        _paintText(
          canvas,
          text: 'СТАРТ',
          center: r.center - const Offset(0, 34),
          maxWidth: r.width - 20,
          style: const TextStyle(
            color: Color(0xFF0284C7),
            fontSize: 27,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        );
        _paintText(
          canvas,
          text: customTitle != null
              ? '$customTitle\n+200 млн'
              : (isMoscow
                  ? 'Въезд в Москву\n+200 млн'
                  : 'Въезд в Белый\n+200 млн'),
          center: r.center + const Offset(0, 10),
          maxWidth: r.width - 18,
          style: const TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 15,
            fontWeight: FontWeight.w800,
            height: 1.18,
          ),
        );

      case TileType.jail:
        final cellRect = Rect.fromLTWH(r.right - 122, r.top + 4, 118, 118);
        final cellRRect =
            RRect.fromRectAndRadius(cellRect, const Radius.circular(12));
        canvas.drawRRect(
          cellRRect.shift(const Offset(0, 3)),
          Paint()..color = const Color(0x30000000),
        );
        canvas.drawRRect(
          cellRRect,
          Paint()
            ..shader = ui.Gradient.linear(
              cellRect.topLeft,
              cellRect.bottomRight,
              const <Color>[Color(0xFFFEF3C7), Color(0xFFFDE68A)],
            ),
        );
        final barPaint = Paint()
          ..color = const Color(0xFF1E3A8A)
          ..strokeWidth = 3.2;
        for (var i = 1; i <= 4; i++) {
          final x = cellRect.left + i * (cellRect.width / 5);
          canvas.drawLine(
            Offset(x, cellRect.top + 12),
            Offset(x, cellRect.bottom - 32),
            barPaint,
          );
        }
        canvas.drawRRect(
          cellRRect,
          Paint()
            ..color = const Color(0xFF1E3A8A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6,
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
            fontWeight: FontWeight.w800,
            height: 1.1,
          ),
        );

      case TileType.freeParking:
        canvas.drawCircle(
          r.center - const Offset(0, 14),
          46,
          Paint()..color = const Color(0x2410B981),
        );
        // Car silhouette on Switch Free Parking
        final carBody = Rect.fromCenter(
          center: r.center - const Offset(0, 50),
          width: 44,
          height: 16,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(carBody, const Radius.circular(6)),
          Paint()..color = const Color(0xFFEF4444),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: carBody.center - const Offset(0, 9),
              width: 26,
              height: 12,
            ),
            const Radius.circular(4),
          ),
          Paint()..color = const Color(0xFFDC2626),
        );
        _paintText(
          canvas,
          text: isMoscow ? 'ПАРК\nЗАРЯДЬЕ' : 'ПАРК\nОТДЫХА',
          center: r.center - const Offset(0, 4),
          maxWidth: r.width - 20,
          style: const TextStyle(
            color: Color(0xFF059669),
            fontSize: 20,
            fontWeight: FontWeight.w900,
            height: 1.08,
          ),
        );
        if (viewModel.rulesConfig.freeParkingJackpot &&
            viewModel.freeParkingPot > 0) {
          final potPill = Rect.fromCenter(
            center: r.center + const Offset(0, 46),
            width: 118,
            height: 24,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(potPill, const Radius.circular(12)),
            Paint()..color = const Color(0xFF059669),
          );
          _paintText(
            canvas,
            text: '+${viewModel.freeParkingPot} млн',
            center: potPill.center,
            maxWidth: 110,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
            ),
          );
        } else {
          _paintText(
            canvas,
            text: isMoscow ? 'У стен Кремля' : 'Набережная Обши',
            center: r.center + const Offset(0, 46),
            maxWidth: r.width - 16,
            style: const TextStyle(
              color: Color(0xFF475569),
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          );
        }

      case TileType.goToJail:
        final sirenOn = sin(_pulseTime * 6.0) > 0;
        canvas.drawCircle(
          r.center - const Offset(0, 14),
          46,
          Paint()..color = const Color(0x22EF4444),
        );
        // Alternating police light bar
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: r.center - const Offset(0, 52),
              width: 44,
              height: 14,
            ),
            const Radius.circular(7),
          ),
          Paint()..color = const Color(0xFF0F172A),
        );
        canvas.drawCircle(
          r.center + const Offset(-10, -52),
          6,
          Paint()
            ..color =
                sirenOn ? const Color(0xFFEF4444) : const Color(0x44EF4444),
        );
        canvas.drawCircle(
          r.center + const Offset(10, -52),
          6,
          Paint()
            ..color =
                !sirenOn ? const Color(0xFF38BDF8) : const Color(0x4438BDF8),
        );
        _paintText(
          canvas,
          text: 'ПАТРУЛЬ!',
          center: r.center - const Offset(0, 14),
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
          center: r.center + const Offset(0, 32),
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
        _drawBuildings(canvas, tile.index, headerRect, geom.side, prop.level);
      }
    } else {
      contentRect = r.deflate(8);
    }

    String? badge;
    IconData? badgeIcon;
    Color badgeColor = const Color(0xFF0F172A);
    switch (tile.type) {
      case TileType.transport:
        badgeIcon = Icons.directions_transit_rounded;
        badgeColor = const Color(0xFF1E3A8A);
      case TileType.utility:
        badgeIcon = Icons.bolt_rounded;
        badgeColor = const Color(0xFF0D9488);
      case TileType.chance:
        badgeIcon = Icons.newspaper_rounded;
        badgeColor = const Color(0xFF0284C7);
      case TileType.chest:
        badgeIcon = Icons.account_balance_rounded;
        badgeColor = const Color(0xFF0D9488);
      case TileType.tax:
        badgeIcon = Icons.receipt_long_rounded;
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
    int tileIndex,
    Rect headerRect,
    TileSide side,
    int level,
  ) {
    if (level <= 0) return;
    final horizontal = side == TileSide.bottom || side == TileSide.top;
    final animLeft = _buildingPopAnim[tileIndex] ?? 0.0;
    final popScale =
        animLeft > 0 ? 1.0 + sin(animLeft * pi) * 0.32 : 1.0;

    if (level >= 5) {
      // 2.5D Business Center Tower (Бизнес-центр ★)
      canvas.save();
      canvas.translate(headerRect.center.dx, headerRect.center.dy);
      canvas.scale(popScale, popScale);
      canvas.translate(-headerRect.center.dx, -headerRect.center.dy);

      final centerRect = Rect.fromCenter(
        center: headerRect.center,
        width: horizontal ? 36 : 21,
        height: horizontal ? 20 : 36,
      );
      final rrect =
          RRect.fromRectAndRadius(centerRect, const Radius.circular(5));
      canvas.drawRRect(
        rrect.shift(const Offset(2, 3)),
        Paint()..color = const Color(0x66000000),
      );
      canvas.drawRRect(rrect, Paint()..color = const Color(0xFF991B1B));
      final roofRect = Rect.fromCenter(
        center: centerRect.center - const Offset(0, 2),
        width: centerRect.width - 5,
        height: centerRect.height - 5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(roofRect, const Radius.circular(3.5)),
        Paint()..color = const Color(0xFFDC2626),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = const Color(0xFFFCD34D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _paintText(
        canvas,
        text: '★',
        center: roofRect.center,
        maxWidth: 22,
        style: const TextStyle(
          color: Color(0xFFFEF08A),
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
      );
      canvas.restore();
      return;
    }

    // 1..4 2.5D houses (Филиалы)
    const boxSize = 15.0;
    const gap = 3.5;
    final totalSpan = level * boxSize + (level - 1) * gap;
    for (var i = 0; i < level; i++) {
      final offset = -totalSpan / 2 + boxSize / 2 + i * (boxSize + gap);
      final center = horizontal
          ? Offset(headerRect.center.dx + offset, headerRect.center.dy)
          : Offset(headerRect.center.dx, headerRect.center.dy + offset);
      final isNewest = i == level - 1;
      canvas.save();
      if (isNewest && popScale != 1.0) {
        canvas.translate(center.dx, center.dy);
        canvas.scale(popScale, popScale);
        canvas.translate(-center.dx, -center.dy);
      }

      final baseRect =
          Rect.fromCenter(center: center, width: boxSize, height: boxSize);
      final baseRRect =
          RRect.fromRectAndRadius(baseRect, const Radius.circular(3.5));
      canvas.drawRRect(
        baseRRect.shift(const Offset(1.5, 2.5)),
        Paint()..color = const Color(0x55000000),
      );
      canvas.drawRRect(baseRRect, Paint()..color = const Color(0xFF15803D));
      final roof = Path()
        ..moveTo(baseRect.left + 1.5, baseRect.center.dy)
        ..lineTo(baseRect.center.dx, baseRect.top + 2)
        ..lineTo(baseRect.right - 1.5, baseRect.center.dy)
        ..lineTo(baseRect.right - 1.5, baseRect.bottom - 2)
        ..lineTo(baseRect.left + 1.5, baseRect.bottom - 2)
        ..close();
      canvas.drawPath(roof, Paint()..color = const Color(0xFF22C55E));
      canvas.drawRRect(
        baseRRect,
        Paint()
          ..color = const Color(0xFFDCFCE7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(
        Offset(center.dx, center.dy + 2.5),
        1.8,
        Paint()..color = const Color(0xFFFEF08A),
      );
      canvas.restore();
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
