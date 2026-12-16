import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../view_models/game_view_model.dart';
import 'board_layout_geometry.dart';
import 'dice_pair_component.dart';
import 'monopoly_board_component.dart';
import 'player_token_component.dart';

class BelyMonopolyGame extends FlameGame
    with ScaleDetector, TapCallbacks, ScrollDetector {
  BelyMonopolyGame({
    required this.viewModel,
    required this.onInspectTile,
  });

  final GameViewModel viewModel;
  final ValueChanged<int> onInspectTile;

  late final World _boardWorld;
  late final CameraComponent _boardCamera;
  late final DicePairComponent _diceComponent;
  final Map<String, PlayerTokenComponent> _tokens =
      <String, PlayerTokenComponent>{};

  double _fitZoom = 1.0;
  double _userZoomMultiplier = 1.0;
  double _scaleStartMultiplier = 1.0;
  Vector2 _cameraTarget = Vector2.all(BoardLayoutGeometry.boardSize / 2);

  @override
  Color backgroundColor() => const Color(0xFF0B1320);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _boardWorld = World();
    _diceComponent = DicePairComponent(viewModel: viewModel);

    await _boardWorld.add(MonopolyBoardComponent(viewModel: viewModel));
    await _boardWorld.add(_diceComponent);

    _boardCamera = CameraComponent(world: _boardWorld)
      ..viewfinder.anchor = Anchor.center
      ..viewfinder.position = _cameraTarget.clone();

    await addAll(<Component>[_boardWorld, _boardCamera]);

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
  }

  void _syncTokens() {
    if (!isLoaded) return;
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
    if (isLoaded) {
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
    _userZoomMultiplier = 1.0;
    _cameraTarget = Vector2.all(BoardLayoutGeometry.boardSize / 2);
    _applyZoomAndClamp();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!isLoaded) return;

    if (viewModel.cameraFollowActive) {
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
    _scaleStartMultiplier = _userZoomMultiplier;
  }

  @override
  void onScaleUpdate(ScaleUpdateInfo info) {
    if (viewModel.cameraFollowActive) return;

    final scaleAvg = (info.scale.global.x + info.scale.global.y) / 2;
    if ((scaleAvg - 1.0).abs() > 0.01) {
      _userZoomMultiplier = (_scaleStartMultiplier * scaleAvg).clamp(1.0, 2.75);
    }

    final zoom = max(0.01, _boardCamera.viewfinder.zoom);
    _cameraTarget -= info.delta.global / zoom;
    _applyZoomAndClamp();
  }

  @override
  void onScroll(PointerScrollInfo info) {
    if (viewModel.cameraFollowActive) return;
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
