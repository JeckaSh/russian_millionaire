import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../../../data/services/settings_service.dart';
import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';
import 'board_vfx_component.dart';
import 'dice_pair_component.dart';
import 'monopoly_board_component.dart';
import 'player_token_component.dart';

enum _CinematicFocusPhase {
  idle,
  zoomingIn,
  holding,
  returning,
}

class BelyMonopolyGame extends FlameGame
    with ScaleDetector, TapCallbacks, ScrollDetector {
  BelyMonopolyGame({
    required this.viewModel,
    required this.onInspectTile,
    this.settingsService,
  });

  final GameViewModel viewModel;
  final ValueChanged<int> onInspectTile;
  final SettingsService? settingsService;

  bool get isCinematicCameraEnabled =>
      settingsService?.cinematicCameraEnabled ?? true;

  bool get isCinematicFocusActive =>
      _cinematicPhase != _CinematicFocusPhase.idle;
  double get currentZoomMultiplier => _userZoomMultiplier;
  Vector2 get currentCameraTarget => _cameraTarget.clone();

  late final World _boardWorld;
  late final CameraComponent _boardCamera;
  late final DicePairComponent _diceComponent;
  final Map<String, PlayerTokenComponent> _tokens =
      <String, PlayerTokenComponent>{};

  double _fitZoom = 1.0;
  double _userZoomMultiplier = 1.0;
  double _scaleStartMultiplier = 1.0;
  Vector2 _cameraTarget = Vector2.all(BoardLayoutGeometry.boardSize / 2);
  bool _worldInitialized = false;

  static const double _cinematicZoomInDuration = 0.36;
  static const double _cinematicReturnDuration = 0.42;

  int _lastHandledCameraFocusSeq = 0;
  _CinematicFocusPhase _cinematicPhase = _CinematicFocusPhase.idle;
  double _cinematicPhaseElapsed = 0.0;
  double _cinematicHoldDuration = 1.0;
  double _cinematicStartZoom = 1.0;
  Vector2 _cinematicStartTarget =
      Vector2.all(BoardLayoutGeometry.boardSize / 2);
  double _cinematicTargetZoom = 1.85;
  Vector2 _cinematicDestination =
      Vector2.all(BoardLayoutGeometry.boardSize / 2);
  double _preCinematicZoom = 1.0;
  Vector2 _preCinematicTarget = Vector2.all(BoardLayoutGeometry.boardSize / 2);

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _boardWorld = World();
    _diceComponent = DicePairComponent(viewModel: viewModel);

    await _boardWorld.add(MonopolyBoardComponent(viewModel: viewModel));
    await _boardWorld.add(BoardVfxComponent(viewModel: viewModel));
    await _boardWorld.add(_diceComponent);

    _boardCamera = CameraComponent(world: _boardWorld)
      ..viewfinder.anchor = Anchor.center
      ..viewfinder.position = _cameraTarget.clone();

    await addAll(<Component>[_boardWorld, _boardCamera]);
    _worldInitialized = true;

    _lastHandledCameraFocusSeq = viewModel.latestCameraFocus?.seq ?? 0;
    _syncTokens();
    viewModel.addListener(_handleViewModelUpdate);
    _recalculateFitZoom();
  }

  @override
  void onRemove() {
    viewModel.removeListener(_handleViewModelUpdate);
    super.onRemove();
  }

  void _handleViewModelUpdate() {
    _syncTokens();
    _checkIncomingCameraFocus();
  }

  void _checkIncomingCameraFocus() {
    if (!_worldInitialized) return;
    final focus = viewModel.latestCameraFocus;
    if (focus == null || focus.seq == _lastHandledCameraFocusSeq) return;
    _lastHandledCameraFocusSeq = focus.seq;

    if (!isCinematicCameraEnabled || viewModel.cameraFollowActive) {
      return;
    }
    if (focus.tileIndex < 0 ||
        focus.tileIndex >= BoardLayoutGeometry.tiles.length) {
      return;
    }

    if (_cinematicPhase == _CinematicFocusPhase.idle) {
      _preCinematicZoom = _userZoomMultiplier;
      _preCinematicTarget = _cameraTarget.clone();
    }

    final tileCenter = BoardLayoutGeometry.tiles[focus.tileIndex].center;
    _cinematicStartZoom = _userZoomMultiplier;
    _cinematicStartTarget = _cameraTarget.clone();
    _cinematicTargetZoom = focus.zoom.clamp(1.35, 2.35);
    _cinematicDestination = Vector2(tileCenter.dx, tileCenter.dy);
    _cinematicHoldDuration = focus.holdSeconds.clamp(0.35, 2.5);
    _cinematicPhaseElapsed = 0.0;
    _cinematicPhase = _CinematicFocusPhase.zoomingIn;
  }

  void _cancelCinematicFocus() {
    _cinematicPhase = _CinematicFocusPhase.idle;
    _cinematicPhaseElapsed = 0.0;
  }

  void _syncTokens() {
    if (!_worldInitialized) return;
    final currentIds = viewModel.players.map((p) => p.id).toSet();

    for (final obsoleteId
        in _tokens.keys.where((id) => !currentIds.contains(id)).toList()) {
      _tokens.remove(obsoleteId)?.removeFromParent();
    }

    for (final player in viewModel.players) {
      if (!_tokens.containsKey(player.id)) {
        final token = PlayerTokenComponent(
          playerId: player.id,
          viewModel: viewModel,
        );
        _tokens[player.id] = token;
        _boardWorld.add(token);
      }
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (_worldInitialized) {
      _recalculateFitZoom();
    }
  }

  void _recalculateFitZoom() {
    if (size.x <= 0 || size.y <= 0) return;
    final minDim = min(size.x, size.y);
    _fitZoom = (minDim * 0.965) / BoardLayoutGeometry.boardSize;
    _applyZoomAndClamp();
  }

  void resetCameraOverview() {
    _cancelCinematicFocus();
    _userZoomMultiplier = 1.0;
    _cameraTarget = Vector2.all(BoardLayoutGeometry.boardSize / 2);
    _applyZoomAndClamp();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_worldInitialized) return;

    if (viewModel.cameraFollowActive) {
      if (_cinematicPhase != _CinematicFocusPhase.idle) {
        _cancelCinematicFocus();
      }
      final active = viewModel.currentPlayer;
      if (active != null) {
        final token = _tokens[active.id];
        final desiredPos = token != null
            ? token.position
            : Vector2(
                BoardLayoutGeometry.tiles[active.position].center.dx,
                BoardLayoutGeometry.tiles[active.position].center.dy,
              );
        _userZoomMultiplier =
            _userZoomMultiplier + (1.75 - _userZoomMultiplier) * min(1, dt * 4);
        _cameraTarget.lerp(desiredPos, min(1, dt * 4.5));
        _applyZoomAndClamp();
      }
      return;
    }

    if (_cinematicPhase != _CinematicFocusPhase.idle) {
      if (!isCinematicCameraEnabled) {
        _userZoomMultiplier = _preCinematicZoom;
        _cameraTarget = _preCinematicTarget.clone();
        _cancelCinematicFocus();
        _applyZoomAndClamp();
        return;
      }
      _updateCinematicFocus(dt);
    }
  }

  void _updateCinematicFocus(double dt) {
    _cinematicPhaseElapsed += dt;

    switch (_cinematicPhase) {
      case _CinematicFocusPhase.idle:
        return;

      case _CinematicFocusPhase.zoomingIn:
        final rawT =
            (_cinematicPhaseElapsed / _cinematicZoomInDuration).clamp(0.0, 1.0);
        final t = Curves.easeOutCubic.transform(rawT);
        _userZoomMultiplier = _cinematicStartZoom +
            (_cinematicTargetZoom - _cinematicStartZoom) * t;
        _cameraTarget
          ..setFrom(_cinematicStartTarget)
          ..lerp(_cinematicDestination, t);
        _applyZoomAndClamp();
        if (rawT >= 1.0) {
          _cinematicPhase = _CinematicFocusPhase.holding;
          _cinematicPhaseElapsed = 0.0;
        }

      case _CinematicFocusPhase.holding:
        _userZoomMultiplier = _cinematicTargetZoom;
        _cameraTarget.setFrom(_cinematicDestination);
        _applyZoomAndClamp();
        if (_cinematicPhaseElapsed >= _cinematicHoldDuration) {
          _cinematicStartZoom = _userZoomMultiplier;
          _cinematicStartTarget = _cameraTarget.clone();
          _cinematicPhase = _CinematicFocusPhase.returning;
          _cinematicPhaseElapsed = 0.0;
        }

      case _CinematicFocusPhase.returning:
        final rawT =
            (_cinematicPhaseElapsed / _cinematicReturnDuration).clamp(0.0, 1.0);
        final t = Curves.easeInOutCubic.transform(rawT);
        _userZoomMultiplier = _cinematicStartZoom +
            (_preCinematicZoom - _cinematicStartZoom) * t;
        _cameraTarget
          ..setFrom(_cinematicStartTarget)
          ..lerp(_preCinematicTarget, t);
        _applyZoomAndClamp();
        if (rawT >= 1.0) {
          _userZoomMultiplier = _preCinematicZoom;
          _cameraTarget = _preCinematicTarget.clone();
          _cancelCinematicFocus();
          _applyZoomAndClamp();
        }
    }
  }

  void _applyZoomAndClamp() {
    final effectiveZoom = _fitZoom * _userZoomMultiplier.clamp(1.0, 2.75);
    _boardCamera.viewfinder.zoom = effectiveZoom;

    const center = BoardLayoutGeometry.boardSize / 2;
    if (_userZoomMultiplier <= 1.03) {
      _cameraTarget.setValues(center, center);
    } else {
      final halfVisibleX = (size.x / effectiveZoom) / 2;
      final halfVisibleY = (size.y / effectiveZoom) / 2;
      final minX = min(center, halfVisibleX - 24);
      final maxX =
          max(center, BoardLayoutGeometry.boardSize - halfVisibleX + 24);
      final minY = min(center, halfVisibleY - 24);
      final maxY =
          max(center, BoardLayoutGeometry.boardSize - halfVisibleY + 24);
      _cameraTarget.x = _cameraTarget.x.clamp(minX, maxX);
      _cameraTarget.y = _cameraTarget.y.clamp(minY, maxY);
    }

    _boardCamera.viewfinder.position = _cameraTarget;
  }

  @override
  void onScaleStart(ScaleStartInfo info) {
    _cancelCinematicFocus();
    _scaleStartMultiplier = _userZoomMultiplier;
  }

  @override
  void onScaleUpdate(ScaleUpdateInfo info) {
    final scaleAvg = (info.scale.global.x + info.scale.global.y) / 2;
    final hasZoom = (scaleAvg - 1.0).abs() > 0.015;
    final hasPan = info.delta.global.length > 1.2;

    if (viewModel.cameraFollowActive) {
      if (!hasZoom && !hasPan) return;
      viewModel.setCameraFollow(false);
    }

    if (hasZoom) {
      _userZoomMultiplier = (_scaleStartMultiplier * scaleAvg).clamp(1.0, 2.75);
    }

    final zoom = max(0.01, _boardCamera.viewfinder.zoom);
    _cameraTarget -= info.delta.global / zoom;
    _applyZoomAndClamp();
  }

  @override
  void onScroll(PointerScrollInfo info) {
    if (viewModel.cameraFollowActive) {
      viewModel.setCameraFollow(false);
    }
    _cancelCinematicFocus();
    final factor = info.scrollDelta.global.y < 0 ? 1.12 : 0.9;
    _userZoomMultiplier = (_userZoomMultiplier * factor).clamp(1.0, 2.75);
    _applyZoomAndClamp();
  }

  @override
  void onTapUp(TapUpEvent event) {
    final worldVec = _boardCamera.globalToLocal(event.canvasPosition);
    final worldPoint = Offset(worldVec.x, worldVec.y);

    // Check center dice tap
    if (_diceComponent.boardHitRect.contains(worldPoint)) {
      if (viewModel.awaitingTurnHandoff) {
        return;
      }
      if (viewModel.phase == TurnPhase.determiningOrder &&
          viewModel.canControlRollOffTurn) {
        viewModel.rollForTurnOrder();
        return;
      }
      final canRoll = viewModel.phase == TurnPhase.waitingForRoll &&
          viewModel.canControlCurrentTurn;
      if (canRoll) {
        viewModel.rollDiceAndMove();
        return;
      }
    }

    final hitIndex = BoardLayoutGeometry.hitTestTile(worldPoint);
    if (hitIndex != null) {
      final wasAlreadySelected = viewModel.selectedTileIndex == hitIndex;
      viewModel.selectTile(hitIndex);
      if (wasAlreadySelected) {
        onInspectTile(hitIndex);
      }
    }
  }
}
