import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../../../domain/models/trade_and_auction_models.dart';
import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';

class _VfxParticle {
  _VfxParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.radius,
    required this.color,
    required this.maxLife,
    this.isStar = false,
  }) : life = maxLife;

  double x;
  double y;
  double vx;
  double vy;
  final double radius;
  final Color color;
  final double maxLife;
  final bool isStar;
  double life;
}

class _VfxRing {
  _VfxRing({
    required this.center,
    required this.color,
    required this.maxRadius,
    this.maxLife = 0.75,
  }) : life = maxLife;

  final Offset center;
  final Color color;
  final double maxRadius;
  final double maxLife;
  double life;
}

/// Lightweight Switch-inspired particle & shockwave layer rendered above board tiles.
class BoardVfxComponent extends PositionComponent {
  BoardVfxComponent({required this.viewModel})
      : super(
          position: Vector2.zero(),
          size: Vector2.all(BoardLayoutGeometry.boardSize),
          priority: 40,
        );

  final GameViewModel viewModel;
  final Random _rng = Random();
  final List<_VfxParticle> _particles = <_VfxParticle>[];
  final List<_VfxRing> _rings = <_VfxRing>[];

  final Map<int, int> _lastLevels = <int, int>{};
  int _lastBannerSeq = 0;

  @override
  void onMount() {
    super.onMount();
    for (final entry in viewModel.properties.entries) {
      _lastLevels[entry.key] = entry.value.level;
    }
    _lastBannerSeq = viewModel.latestBanner?.seq ?? 0;
  }

  @override
  void update(double dt) {
    super.update(dt);

    // Building upgrades trigger sparkles & shockwave
    for (final entry in viewModel.properties.entries) {
      final prev = _lastLevels[entry.key] ?? 0;
      final curr = entry.value.level;
      if (curr > prev && entry.key < BoardLayoutGeometry.tiles.length) {
        final center = BoardLayoutGeometry.tiles[entry.key].center;
        _spawnBurst(
          center: center,
          count: curr >= 5 ? 24 : 12,
          colors: curr >= 5
              ? const <Color>[
                  Color(0xFFFDE047),
                  Color(0xFFEF4444),
                  Color(0xFF38BDF8),
                ]
              : const <Color>[Color(0xFF4ADE80), Color(0xFFFEF08A)],
          speed: curr >= 5 ? 165 : 110,
          stars: true,
        );
        _rings.add(
          _VfxRing(
            center: center,
            color: curr >= 5
                ? const Color(0xFFFACC15)
                : const Color(0xFF22C55E),
            maxRadius: curr >= 5 ? 92 : 62,
          ),
        );
      }
      _lastLevels[entry.key] = curr;
    }

    // Banner tones trigger coins, monopoly fireworks, or patrol rings
    final banner = viewModel.latestBanner;
    if (banner != null && banner.seq != _lastBannerSeq) {
      _lastBannerSeq = banner.seq;
      final pos = viewModel.currentPlayer?.position ?? 0;
      final tileCenter = BoardLayoutGeometry
          .tiles[pos.clamp(0, BoardLayoutGeometry.tiles.length - 1)].center;

      switch (banner.tone) {
        case ConsoleBannerTone.monopoly:
          _spawnBurst(
            center: tileCenter,
            count: 26,
            colors: const <Color>[
              Color(0xFFFACC15),
              Color(0xFF38BDF8),
              Color(0xFF34D399),
              Color(0xFFF472B6),
            ],
            speed: 190,
            stars: true,
          );
          _rings.add(
            _VfxRing(
              center: tileCenter,
              color: const Color(0xFFFACC15),
              maxRadius: 110,
            ),
          );
        case ConsoleBannerTone.deal:
          _spawnBurst(
            center: tileCenter,
            count: 14,
            colors: const <Color>[Color(0xFFFDE047), Color(0xFF34D399)],
            speed: 120,
          );
        case ConsoleBannerTone.alert:
          _rings.add(
            _VfxRing(
              center: tileCenter,
              color: const Color(0xFFEF4444),
              maxRadius: 84,
            ),
          );
        case ConsoleBannerTone.auction:
        case ConsoleBannerTone.info:
          break;
      }
    }

    // Step particles
    for (var i = _particles.length - 1; i >= 0; i--) {
      final p = _particles[i];
      p.life -= dt;
      if (p.life <= 0) {
        _particles.removeAt(i);
        continue;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vy += 120 * dt; // subtle gravity
    }

    for (var i = _rings.length - 1; i >= 0; i--) {
      final r = _rings[i];
      r.life -= dt;
      if (r.life <= 0) {
        _rings.removeAt(i);
      }
    }
  }

  void _spawnBurst({
    required Offset center,
    required int count,
    required List<Color> colors,
    required double speed,
    bool stars = false,
  }) {
    if (_particles.length > 140) return;
    for (var i = 0; i < count; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final mag = speed * (0.4 + _rng.nextDouble() * 0.75);
      _particles.add(
        _VfxParticle(
          x: center.dx,
          y: center.dy,
          vx: cos(angle) * mag,
          vy: sin(angle) * mag - 45,
          radius: 3.2 + _rng.nextDouble() * 3.4,
          color: colors[i % colors.length],
          maxLife: 0.65 + _rng.nextDouble() * 0.45,
          isStar: stars && i.isEven,
        ),
      );
    }
  }

  @override
  void render(Canvas canvas) {
    for (final ring in _rings) {
      final progress = 1.0 - (ring.life / ring.maxLife).clamp(0.0, 1.0);
      final radius = 16.0 + progress * ring.maxRadius;
      canvas.drawCircle(
        ring.center,
        radius,
        Paint()
          ..color = ring.color.withValues(alpha: (1.0 - progress) * 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5 * (1.0 - progress * 0.5),
      );
    }

    for (final p in _particles) {
      final alpha = (p.life / p.maxLife).clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withValues(alpha: alpha);
      if (p.isStar) {
        final rect = Rect.fromCenter(
          center: Offset(p.x, p.y),
          width: p.radius * 2,
          height: p.radius * 2,
        );
        canvas.save();
        canvas.translate(p.x, p.y);
        canvas.rotate(p.life * 6);
        canvas.translate(-p.x, -p.y);
        canvas.drawRect(rect, paint);
        canvas.restore();
      } else {
        canvas.drawCircle(Offset(p.x, p.y), p.radius, paint);
      }
    }
  }
}
