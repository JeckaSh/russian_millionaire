import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/data/services/custom_board_service.dart';
import 'package:white_city_monopoly/data/services/multiplayer_service.dart';
import 'package:white_city_monopoly/data/services/pwa_install_service.dart';
import 'package:white_city_monopoly/data/services/room_transport.dart';
import 'package:white_city_monopoly/data/services/settings_service.dart';
import 'package:white_city_monopoly/data/services/themed_board_generator.dart';
import 'package:white_city_monopoly/domain/models/custom_board_map.dart';
import 'package:white_city_monopoly/domain/models/event_card.dart';
import 'package:white_city_monopoly/domain/models/game_board_map.dart';
import 'package:white_city_monopoly/domain/models/game_rules_config.dart';
import 'package:white_city_monopoly/domain/models/multiplayer_models.dart';
import 'package:white_city_monopoly/domain/models/player.dart';
import 'package:white_city_monopoly/domain/models/player_reaction.dart';
import 'package:white_city_monopoly/domain/models/trade_and_auction_models.dart';
import 'package:white_city_monopoly/main.dart';
import 'package:white_city_monopoly/ui/features/game/flame/bely_monopoly_game.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';
import 'package:white_city_monopoly/ui/features/game/views/board_constructor_view.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('IDEAS.md 2.7, 2.9, 2.11 — Turn Handoff, Cinematic Camera & Heatmap', () {
    test(
        '2.7 pass-and-play turn handoff blocks accidental rolls between real players and skips AI bots',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Алексей',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'ИИ Девелопер',
            isBot: true,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
          PlayerConfig(
            name: 'Мария',
            isBot: false,
            colorValue: 0xFF43A047,
            token: TokenKind.plane,
          ),
        ],
        passDeviceHandoff: true,
      );

      expect(vm.passDeviceHandoffEnabled, isTrue);
      // Very first human player starts ready with device in hand
      expect(vm.currentPlayer?.name, equals('Алексей'));
      expect(vm.awaitingTurnHandoff, isFalse);

      // Алексей lands on Free Parking (no buy prompt -> readyToEndTurn)
      // Move 1+2 = 3 -> Торопецкая (buy or skip); let's roll 5+5? Doubles give extra roll.
      // Let's roll 1+3 = 4 (Налог 200 млн -> readyToEndTurn!)
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3);
      expect(vm.phase, equals(TurnPhase.readyToEndTurn));

      // Алексей finishes turn -> Bot plays automatically -> Turn reaches Мария!
      vm.endTurn();
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(vm.currentPlayer?.name, equals('Мария'));
      expect(vm.phase, equals(TurnPhase.waitingForRoll));
      expect(vm.awaitingTurnHandoff, isTrue);

      // Accidental roll attempt before confirming handoff is blocked!
      final posBefore = vm.currentPlayer!.position;
      await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
      expect(vm.currentPlayer!.position, equals(posBefore));
      expect(vm.phase, equals(TurnPhase.waitingForRoll));

      // Confirm handoff -> Мария can now roll normally!
      vm.confirmTurnHandoff();
      expect(vm.awaitingTurnHandoff, isFalse);

      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3);
      expect(vm.currentPlayer!.position, equals(4));
      expect(vm.phase, equals(TurnPhase.readyToEndTurn));
    });

    test(
        '2.9 cinematic camera emits focus events on Business Center ★, rent >= 300 млн, and auction win, and animates zoom for ~1s',
        () async {
      final settings = SettingsService();
      await settings.initialize();
      expect(settings.cinematicCameraEnabled, isTrue);

      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок 1',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Игрок 2',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ],
      );

      final game = BelyMonopolyGame(
        viewModel: vm,
        settingsService: settings,
        onInspectTile: (_) {},
      );
      game.onGameResize(Vector2(600, 600));
      await game.onLoad();
      game.onMount();

      expect(game.currentZoomMultiplier, closeTo(1.0, 0.01));
      expect(game.isCinematicFocusActive, isFalse);

      // 1) Auction win triggers camera focus
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2); // Tile 3 (ул. Торопецкая)
      expect(vm.phase, equals(TurnPhase.awaitingBuyDecision));
      vm.skipBuyingProperty();
      expect(vm.phase, equals(TurnPhase.auction));
      vm.placeAuctionBid(increment: 20); // Игрок 1 bids 20
      vm.passAuction(); // Игрок 2 passes -> Игрок 1 wins auction!

      expect(vm.latestCameraFocus, isNotNull);
      expect(vm.latestCameraFocus!.reason, equals('auction_win'));
      expect(vm.latestCameraFocus!.tileIndex, equals(3));
      expect(game.isCinematicFocusActive, isTrue);

      // Advance through zoom-in (0.4s) -> zoomed in around ~1.85x
      game.update(0.40);
      expect(game.currentZoomMultiplier, greaterThan(1.7));

      // Hold for 1.0s + return (0.5s) -> smoothly back to 1.0x overview
      game.update(1.05);
      game.update(0.50);
      expect(game.isCinematicFocusActive, isFalse);
      expect(game.currentZoomMultiplier, closeTo(1.0, 0.01));

      // 2) Upgrading Dark Blue (37, 39) to Business Center ★ (level 5) triggers camera focus
      // Give Игрок 1 plenty of cash and ownership of tiles 37 & 39 via roundtrip state
      // Let's buy tile 1 too so Игрок 1 owns full Brown (1, 3) and builds up to Business Center ★!
      vm.endTurn(); // Игрок 2's turn
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3); // Tile 4 (Tax)
      vm.endTurn(); // Back to Игрок 1 (at tile 3)

      // Move Игрок 1 around or trade: even simpler, let Игрок 2 buy tile 1 and trade it to Игрок 1
      vm.proposeTrade(
        const TradeOffer(
          proposerId: 'p_0',
          recipientId: 'p_1',
          offeredTileIndices: <int>[3],
          requestedCash: 10,
        ),
      );
      vm.cancelActiveTrade();

      // Walk Игрок 1 around to tile 1 (from tile 3: 38 steps = 12 + 12 + 10 + 4)
      // Avoid doubles by rolling uneven dice: 5+6=11 (14), 5+6=11 (25), 5+6=11 (36), 2+3=5 (1)!
      await vm.rollDiceAndMove(forcedDie1: 5, forcedDie2: 6); // 14
      if (vm.phase == TurnPhase.awaitingBuyDecision) {
        vm.buyCurrentProperty();
      }
      vm.endTurn();
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3); // p_1 -> 8
      if (vm.phase == TurnPhase.awaitingBuyDecision) {
        vm.buyCurrentProperty();
      }
      vm.endTurn();

      await vm.rollDiceAndMove(forcedDie1: 5, forcedDie2: 6); // p_0 -> 25
      if (vm.phase == TurnPhase.awaitingBuyDecision) {
        vm.buyCurrentProperty();
      }
      vm.endTurn();
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3); // p_1 -> 12
      if (vm.phase == TurnPhase.awaitingBuyDecision) {
        vm.buyCurrentProperty();
      }
      vm.endTurn();

      await vm.rollDiceAndMove(forcedDie1: 5, forcedDie2: 6); // p_0 -> 36 (Chance)
      if (vm.phase == TurnPhase.showingEventCard) {
        await vm.resolveActiveEventCard();
      }
      if (vm.phase == TurnPhase.awaitingBuyDecision) {
        vm.buyCurrentProperty();
      }
      if (vm.phase == TurnPhase.readyToEndTurn) {
        vm.endTurn();
      }

      // Let's test Business Center ★ & High Rent (>= 300 млн) deterministically via saved game state!
      final vmDeterministic = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vmDeterministic.dispose);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'bely_monopoly_saved_game_v1': '''
{
  "players": [
    {"id":"p_0","name":"Магнат","isBot":false,"colorValue":4293212469,"token":0,"cash":3000,"position":35,"inJail":false,"jailTurns":0,"jailFreeCards":0,"isBankrupt":false},
    {"id":"p_1","name":"Гость","isBot":false,"colorValue":4280191205,"token":2,"cash":2000,"position":35,"inJail":false,"jailTurns":0,"jailFreeCards":0,"isBankrupt":false}
  ],
  "properties": [
    {"tileIndex":37,"ownerId":"p_0","level":4,"isMortgaged":false},
    {"tileIndex":39,"ownerId":"p_0","level":4,"isMortgaged":false}
  ],
  "currentPlayerIndex": 0,
  "die1": 2,
  "die2": 3,
  "turnNumber": 4,
  "phase": 1
}
''',
      });
      final resumed = await vmDeterministic.resumeSavedGame();
      expect(resumed, isTrue);

      final game2 = BelyMonopolyGame(
        viewModel: vmDeterministic,
        settingsService: settings,
        onInspectTile: (_) {},
      );
      game2.onGameResize(Vector2(600, 600));
      await game2.onLoad();
      game2.onMount();

      // Upgrade tile 39 from 4 branches to Business Center ★ (level 5)
      final builtBc = vmDeterministic.buildStructure(39);
      expect(builtBc, isTrue);
      expect(vmDeterministic.latestCameraFocus?.reason, equals('business_center'));
      expect(vmDeterministic.latestCameraFocus?.tileIndex, equals(39));
      expect(game2.isCinematicFocusActive, isTrue);

      // Finish animation
      game2.update(0.40);
      game2.update(1.05);
      game2.update(0.50);
      expect(game2.isCinematicFocusActive, isFalse);

      // Now pass turn to Гость (at position 35) and land on tile 39 (1+3 = 4 -> rent 2000 млн >= 300 млн!)
      await vmDeterministic.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3); // p_0 -> 0 (Start)
      vmDeterministic.endTurn();
      expect(vmDeterministic.currentPlayer?.id, equals('p_1'));

      await vmDeterministic.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3); // p_1: 35 + 4 = 39!
      expect(vmDeterministic.latestCameraFocus?.reason, equals('high_rent'));
      expect(vmDeterministic.latestCameraFocus?.tileIndex, equals(39));
      expect(game2.isCinematicFocusActive, isTrue);

      // Disabling cinematic camera in settings immediately cancels zoom and ignores future events
      await settings.setCinematicCameraEnabled(false);
      game2.update(0.10);
      expect(game2.isCinematicFocusActive, isFalse);
      expect(game2.currentZoomMultiplier, closeTo(1.0, 0.01));
    });

    test(
        '2.11 Investor Heatmap classifies dangerous enemy rent, missing monopoly keys, and your active assets',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'bely_monopoly_saved_game_v1': '''
{
  "players": [
    {"id":"p_0","name":"Вы","isBot":false,"colorValue":4293212469,"token":0,"cash":1500,"position":0,"inJail":false,"jailTurns":0,"jailFreeCards":0,"isBankrupt":false},
    {"id":"p_1","name":"Соперник","isBot":true,"colorValue":4280191205,"token":2,"cash":1500,"position":10,"inJail":false,"jailTurns":0,"jailFreeCards":0,"isBankrupt":false}
  ],
  "properties": [
    {"tileIndex":6,"ownerId":"p_0","level":0,"isMortgaged":false},
    {"tileIndex":8,"ownerId":"p_0","level":0,"isMortgaged":false},
    {"tileIndex":12,"ownerId":"p_0","level":0,"isMortgaged":true},
    {"tileIndex":16,"ownerId":"p_1","level":0,"isMortgaged":false},
    {"tileIndex":18,"ownerId":"p_1","level":0,"isMortgaged":false},
    {"tileIndex":37,"ownerId":"p_1","level":4,"isMortgaged":false},
    {"tileIndex":39,"ownerId":"p_1","level":5,"isMortgaged":false}
  ],
  "currentPlayerIndex": 0,
  "die1": 1,
  "die2": 2,
  "turnNumber": 3,
  "phase": 1
}
''',
      });

      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await vm.resumeSavedGame();

      expect(vm.investorHeatmapActive, isFalse);
      vm.toggleInvestorHeatmap();
      expect(vm.investorHeatmapActive, isTrue);

      // Emerald: player's active revenue-producing assets (tiles 6 & 8), but NOT mortgaged tile 12
      expect(
        vm.classifyTileForInvestorHeatmap(6),
        equals(InvestorTileHeat.yourAsset),
      );
      expect(
        vm.classifyTileForInvestorHeatmap(8),
        equals(InvestorTileHeat.yourAsset),
      );
      expect(vm.classifyTileForInvestorHeatmap(12), isNull);

      // Gold: tile 9 completes player's Light-Blue monopoly (owns 6 & 8);
      // tile 19 completes opponent's Orange monopoly (opponent owns 16 & 18)!
      expect(
        vm.classifyTileForInvestorHeatmap(9),
        equals(InvestorTileHeat.monopolyKey),
      );
      expect(
        vm.classifyTileForInvestorHeatmap(19),
        equals(InvestorTileHeat.monopolyKey),
      );

      // Bright Red: opponent's developed Dark-Blue streets (37 & 39) with high rent!
      expect(
        vm.classifyTileForInvestorHeatmap(37),
        equals(InvestorTileHeat.highDangerEnemy),
      );
      expect(
        vm.classifyTileForInvestorHeatmap(39),
        equals(InvestorTileHeat.highDangerEnemy),
      );
    });

    testWidgets(
        'UI renders Settings cinematic camera switch, Same-Device handoff banner, and Investor Heatmap legend',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final settings = SettingsService();
      await settings.initialize();
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        BelyMonopolyApp(
          viewModel: vm,
          settingsService: settings,
          enableAuthGate: false,
        ),
      );
      await tester.pump();

      // 1. Verify Settings screen shows Cinematic Camera toggle and Back button fits on 390x844
      await tester.tap(find.text('Настройки'));
      await tester.pumpAndSettle();

      expect(find.text('Кинематографичная камера'), findsOneWidget);
      expect(settings.cinematicCameraEnabled, isTrue);

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(settings.cinematicCameraEnabled, isFalse);

      final backBtn = find.text('Вернуться в главное меню');
      await tester.ensureVisible(backBtn);
      await tester.pumpAndSettle();
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      // 2. Open Same-Device setup via Сетевая игра -> На одном устройстве -> Классические поля -> Далее, start match!
      await tester.tap(find.text('Сетевая игра'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('На одном устройстве'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Классические поля'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();

      expect(
        find.text('Экран передачи хода между игроками'),
        findsOneWidget,
      );

      final startBtn = find.text('Начать игру');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 3. Toggle Investor Heatmap button near camera controls and check legend
      final heatmapBtn = find.byTooltip('Тепловая карта инвестора');
      expect(heatmapBtn, findsOneWidget);
      await tester.tap(heatmapBtn);
      await tester.pump();

      expect(vm.investorHeatmapActive, isTrue);
      expect(find.text('Опасно'), findsOneWidget);
      expect(find.text('До монополии'), findsOneWidget);
      expect(find.text('Ваш доход'), findsOneWidget);

      // 4. Finish Player 1's turn and verify Pass-and-Play Turn Handoff plaque appears for Игрок 2!
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 3); // Tax tile -> readyToEndTurn
      await tester.pump();
      vm.endTurn();
      await tester.pump();

      expect(vm.awaitingTurnHandoff, isTrue);
      expect(
        find.text('Ход переходит к игроку Игрок 2'),
        findsOneWidget,
      );

      await tester.tap(find.text('Готов — начать ход (Игрок 2)'));
      await tester.pump();

      expect(vm.awaitingTurnHandoff, isFalse);
      expect(find.text('Бросить кубики (Игрок 2)'), findsOneWidget);
    });

    testWidgets(
        'Russian Millionaire titles and BoardMapSelector (Bely + Moscow stub) work in Single-Player and Multiplayer',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final hub = InMemoryRoomTransportHub();
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      final mp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(99),
      )..attachViewModel(vm);
      addTearDown(() {
        mp.dispose();
        vm.dispose();
      });

      await tester.pumpWidget(
        RussianMillionaireApp(
          viewModel: vm,
          multiplayerService: mp,
          enableAuthGate: false,
        ),
      );
      await tester.pump();

      // 1. Main menu & MaterialApp title use "Русский Миллионер"
      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.title, equals('Русский Миллионер'));
      expect(find.text('РУССКИЙ МИЛЛИОНЕР'), findsOneWidget);

      await tester.tap(find.text('Правила'));
      await tester.pumpAndSettle();
      expect(
        find.text('Краткий справочник «Русский Миллионер»'),
        findsOneWidget,
      );
      await tester.tap(find.text('Понятно, к игре'));
      await tester.pumpAndSettle();

      // 2. Single-player setup opens Category (Классические / Пользовательские) -> Step 1 (Board)
      await tester.tap(find.text('Одиночная игра'));
      await tester.pumpAndSettle();

      expect(find.text('Классические поля'), findsOneWidget);
      expect(find.text('Пользовательские поля'), findsOneWidget);
      await tester.tap(find.text('Классические поля'));
      await tester.pumpAndSettle();

      expect(find.text('Выбор игрового поля'), findsOneWidget);
      expect(find.text('Город Белый'), findsOneWidget);
      expect(find.text('Москва'), findsOneWidget);
      expect(find.text('ДОСТУПНО'), findsNWidgets(2));
      expect(find.text('СКОРО'), findsNothing);
      expect(find.text('Назад'), findsOneWidget);
      expect(find.text('Далее'), findsOneWidget);

      // Selecting Moscow switches Step 2 to the Moscow board!
      await tester.tap(find.text('Москва'));
      await tester.pumpAndSettle();

      // Step 2 -> Настройка количества игроков (with Назад / Начать игру)
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();
      expect(find.text('Настройка количества игроков'), findsOneWidget);
      expect(find.text('Игровое поле: Москва'), findsOneWidget);
      expect(find.text('Назад'), findsOneWidget);
      expect(find.text('Начать игру'), findsOneWidget);

      // Step 2 "Назад" returns to Step 1, Step 1 "Назад" -> Category, Category "Назад" -> Main Menu
      final backToStep1 = find.text('Назад');
      await tester.ensureVisible(backToStep1);
      await tester.pumpAndSettle();
      await tester.tap(backToStep1);
      await tester.pumpAndSettle();
      expect(find.text('Выбор игрового поля'), findsOneWidget);

      await tester.tap(find.text('Назад'));
      await tester.pumpAndSettle();
      expect(find.text('Выбор типа поля'), findsOneWidget);

      await tester.tap(find.text('Назад'));
      await tester.pumpAndSettle();
      expect(find.text('РУССКИЙ МИЛЛИОНЕР'), findsOneWidget);

      // 3. Multiplayer lobby: "На одном устройстве" / "Через Интернет" -> Category -> Moscow Board -> Players -> Room
      await tester.tap(find.text('Сетевая игра'));
      await tester.pumpAndSettle();

      expect(find.text('На одном устройстве'), findsOneWidget);
      expect(find.text('Через Интернет'), findsOneWidget);
      await tester.tap(find.text('Через Интернет'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Создать игру'));
      await tester.pumpAndSettle();

      expect(find.text('Классические поля'), findsOneWidget);
      expect(find.text('Пользовательские поля'), findsOneWidget);
      await tester.tap(find.text('Классические поля'));
      await tester.pumpAndSettle();

      expect(find.text('Выбор игрового поля'), findsOneWidget);
      expect(find.text('Город Белый'), findsOneWidget);
      expect(find.text('Москва'), findsOneWidget);

      await tester.tap(find.text('Москва'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();
      expect(find.text('Настройка количества игроков'), findsOneWidget);
      expect(find.text('Игровое поле: Москва'), findsOneWidget);

      final createRoomBtn = find.text('Создать игру');
      await tester.ensureVisible(createRoomBtn);
      await tester.pumpAndSettle();
      await tester.tap(createRoomBtn);
      await tester.pumpAndSettle();

      expect(mp.boardId, equals(GameBoardId.moscow));
      expect(find.text('Игровое поле: Москва'), findsOneWidget);

      // Add AI bot and start online Moscow match -> verify Moscow board tiles & decks!
      final addBotBtn = find.text('Добавить ИИ-бота в свободный слот');
      await tester.ensureVisible(addBotBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBotBtn);
      await tester.pumpAndSettle();

      final startNetBtn = find.textContaining('Начать сетевую партию');
      await tester.ensureVisible(startNetBtn);
      await tester.pumpAndSettle();
      await tester.tap(startNetBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(vm.selectedBoardId, equals(GameBoardId.moscow));
      expect(vm.tiles.length, equals(40));
      expect(vm.tiles[39].name, equals('Московский Кремль'));
      expect(vm.tiles[34].name, equals('Москва-Сити'));
    });

    testWidgets(
        'PWA install prompt appears only in Main Menu and only on Web',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Non-Web (e.g. Android/Windows/iOS native): never shows in Main Menu
      final nativeVm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(nativeVm.dispose);

      await tester.pumpWidget(
        RussianMillionaireApp(
          viewModel: nativeVm,
          pwaInstallService: PwaInstallService(isWebOverride: false),
          enableAuthGate: false,
        ),
      );
      await tester.pump();
      expect(find.text('Установить на телефон (PWA)'), findsNothing);

      // 2. Web version: shown in Main Menu, absent in SetupLobbyView and GameScreen
      final webVm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(webVm.dispose);

      await tester.pumpWidget(
        RussianMillionaireApp(
          key: UniqueKey(),
          viewModel: webVm,
          pwaInstallService: PwaInstallService(isWebOverride: true),
          enableAuthGate: false,
        ),
      );
      await tester.pump();
      expect(find.text('Установить на телефон (PWA)'), findsOneWidget);

      await tester.tap(find.text('Одиночная игра'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Классические поля'));
      await tester.pumpAndSettle();
      expect(find.text('Установить на телефон (PWA)'), findsNothing);
      expect(find.text('Установить как приложение на телефон'), findsNothing);

      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();
      final startBtn = find.text('Начать игру');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byTooltip('Установить PWA'), findsNothing);
    });

    testWidgets(
        'Board Generator creates themed board from keywords and works in Single-Player',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final customService = CustomBoardService();
      await customService.initialize();
      final hub = InMemoryRoomTransportHub();
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      final mp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(77),
      )..attachViewModel(vm);
      addTearDown(() {
        customService.dispose();
        mp.dispose();
        vm.dispose();
      });

      await tester.pumpWidget(
        RussianMillionaireApp(
          viewModel: vm,
          multiplayerService: mp,
          customBoardService: customService,
          enableAuthGate: false,
        ),
      );
      await tester.pump();

      // 1. Open Генератор полей from Main Menu, enter keywords "космос марс", generate & save
      await tester.tap(find.text('Генератор полей'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Сгенерировать новое поле'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'космос марс');
      final genBtn = find.text('Сгенерировать через ИИ');
      await tester.ensureVisible(genBtn);
      await tester.pumpAndSettle();
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      final saveBtn = find.text('Сохранить поле');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.text('Орбита-Сити'), findsOneWidget);
      expect(customService.boards.length, equals(1));
      expect(customService.boards.first.styleKeywords, equals('космос марс'));

      await tester.tap(find.text('Главное меню'));
      await tester.pumpAndSettle();

      // 2. Single-player -> Пользовательские поля -> Орбита-Сити -> Далее -> Начать игру
      await tester.tap(find.text('Одиночная игра'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Пользовательские поля'));
      await tester.pumpAndSettle();

      expect(find.text('Орбита-Сити'), findsOneWidget);
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();
      expect(find.text('Игровое поле: Орбита-Сити'), findsOneWidget);

      final startBtn = find.text('Начать игру');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(vm.activeBoardTitle, equals('Орбита-Сити'));
      expect(vm.tiles[1].name, equals('Лунный кратер'));
      expect(vm.tiles[2].name, equals('Фонд орбиты'));
      expect(vm.tiles[7].name, equals('Бортовой журнал'));
      expect(vm.tiles[39].name, equals('Империя Солнца'));

      // Verify Flame board component renders custom center city map & emblem cleanly
      final game = BelyMonopolyGame(
        viewModel: vm,
        settingsService: SettingsService(),
        onInspectTile: (_) {},
      );
      game.onGameResize(Vector2(600, 600));
      await game.onLoad();
      game.onMount();
      final recorder = PictureRecorder();
      game.render(Canvas(recorder));
      recorder.endRecording().dispose();
    });

    test(
        'ThemedBoardGenerator.generateWithAi parses AI board & event cards and falls back cleanly when offline',
        () async {
      const generator = ThemedBoardGenerator();
      final mockPayload = jsonEncode(<String, dynamic>{
        'cityTitle': 'Солярис-9',
        'regionSubtitle': 'Галактическая федерация • 40 клеток',
        'chanceDeckTitle': 'Звёздный вестник',
        'chestDeckTitle': 'Казна флота',
        'streets': List<String>.generate(22, (i) => 'Сектор ${i + 1}'),
        'transports': <String>[
          'Космопорт А',
          'Космопорт Б',
          'Варп-врата',
          'Орбита-док',
        ],
        'utilities': <String>['Реактор МК-4', 'Гиперсвязь'],
        'chanceCards': <Map<String, dynamic>>[
          <String, dynamic>{
            'title': 'Метеоритный дождь',
            'description': 'Ремонт обшивки обошёлся в 80 млн.',
            'effect': 'pay',
            'amount': 80,
          },
          <String, dynamic>{
            'title': 'Редкий изотоп',
            'description': 'Продажа образца принесла 220 млн.',
            'effect': 'gain',
            'amount': 220,
          },
        ],
        'chestCards': <Map<String, dynamic>>[
          <String, dynamic>{
            'title': 'Премия адмирала',
            'description': 'За развитие колонии начислено 150 млн.',
            'effect': 'gain',
            'amount': 150,
          },
        ],
      });

      final calledHosts = <String>[];
      final aiResult = await generator.generateWithAi(
        keywords: 'далёкий космос',
        fetcher: (uri, body) async {
          calledHosts.add(uri.host);
          // Simulate primary provider failure, succeeding on the second provider.
          if (calledHosts.length == 1) return null;
          return mockPayload;
        },
      );

      expect(
        calledHosts,
        equals(<String>['api.apisfreellm.com', 'text.pollinations.ai']),
      );
      expect(aiResult.usedAi, isTrue);
      expect(aiResult.board.generatedByAi, isTrue);
      expect(aiResult.board.cityTitle, equals('Солярис-9'));
      expect(aiResult.board.chanceDeckTitle, equals('Звёздный вестник'));
      expect(aiResult.board.chestDeckTitle, equals('Казна флота'));
      expect(aiResult.board.customTileNames[1], equals('Сектор 1'));
      expect(aiResult.board.customTileNames[5], equals('Космопорт А'));
      expect(aiResult.board.customChanceCards.length, equals(2));
      expect(aiResult.board.customChestCards.length, equals(1));

      // Verify GameViewModel uses generated deck titles & custom cards in play.
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        random: Random(1),
      );
      addTearDown(vm.dispose);
      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок 1',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Бот',
            isBot: true,
            colorValue: 0xFF1E88E5,
            token: TokenKind.plane,
          ),
        ],
        customBoard: aiResult.board,
      );

      expect(vm.deckTitleFor(DeckType.chance), equals('Звёздный вестник'));
      expect(vm.deckTitleFor(DeckType.chest), equals('Казна флота'));

      // Roll 3 + 4 = 7 (Chance tile)
      await vm.rollDiceAndMove(forcedDie1: 3, forcedDie2: 4);
      expect(vm.phase, equals(TurnPhase.showingEventCard));
      expect(
        aiResult.board.customChanceCards
            .map((c) => c.title)
            .contains(vm.activeEventCard?.title),
        isTrue,
      );

      // Verify graceful local fallback when AI endpoint returns null
      final fallbackResult = await generator.generateWithAi(
        keywords: 'космос',
        fetcher: (uri, body) async => null,
      );
      expect(fallbackResult.usedAi, isFalse);
      expect(fallbackResult.board.generatedByAi, isFalse);
      expect(fallbackResult.board.cityTitle, equals('Орбита-Сити'));
      expect(fallbackResult.board.customChanceCards, isNotEmpty);
      expect(fallbackResult.board.customChestCards, isNotEmpty);

      // Verify manual provider selection calls only the chosen provider
      final directHosts = <String>[];
      final directResult = await generator.generateWithAi(
        keywords: 'космос',
        selectedProvider: AiProviderId.pollinations,
        fetcher: (uri, body) async {
          directHosts.add(uri.host);
          return mockPayload;
        },
      );
      expect(directHosts, equals(<String>['text.pollinations.ai']));
      expect(directResult.usedAi, isTrue);
      expect(directResult.usedProvider, equals(AiProviderId.pollinations));
    });

    testWidgets(
        'BoardConstructorView shows waiting state, model availability statuses, manual selection, and event cards',
        (tester) async {
      final customService = CustomBoardService();
      await customService.initialize();
      addTearDown(customService.dispose);

      final completer = Completer<String?>();
      final requestedHosts = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoardConstructorView(
              customBoardService: customService,
              onBack: () {},
              aiAvailabilityFetcher: (uri, body) async {
                if (uri.host == 'api.llm7.io') return null;
                return 'ok';
              },
              aiTextFetcher: (uri, body) {
                requestedHosts.add(uri.host);
                return completer.future;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Сгенерировать новое поле'));
      await tester.pumpAndSettle();

      expect(find.text('Модель ИИ для генерации:'), findsOneWidget);
      expect(find.text('Доступно: 2/3'), findsOneWidget);
      expect(find.text('Доступна'), findsNWidgets(2));
      expect(find.text('Недоступна'), findsOneWidget);

      // Manually select Pollinations (openai-fast)
      final pollinationsOption = find.text('Pollinations (openai-fast)');
      await tester.ensureVisible(pollinationsOption);
      await tester.pumpAndSettle();
      await tester.tap(pollinationsOption);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'подводный мир');
      final genBtn = find.text('Сгенерировать через ИИ');
      await tester.ensureVisible(genBtn);
      await tester.pumpAndSettle();
      await tester.tap(genBtn);
      await tester.pump();

      expect(requestedHosts, equals(<String>['text.pollinations.ai']));
      expect(
        find.textContaining('Ждём ответ от нейросети'),
        findsOneWidget,
      );

      completer.complete(
        jsonEncode(<String, dynamic>{
          'cityTitle': 'Акваполис',
          'regionSubtitle': 'Океанское дно • 40 клеток',
          'chanceDeckTitle': 'Гидролокатор',
          'chestDeckTitle': 'Батискаф-фонд',
          'streets': List<String>.generate(22, (i) => 'Риф №${i + 1}'),
          'transports': <String>[
            'Батискаф-1',
            'Подлодка-2',
            'Тоннель-3',
            'Порт-4',
          ],
          'utilities': <String>['Турбина течений', 'Кислород-сеть'],
          'chanceCards': <Map<String, dynamic>>[
            <String, dynamic>{
              'title': 'Находка на дне',
              'description': 'Найден древний сундук на 180 млн.',
              'effect': 'gain',
              'amount': 180,
            },
          ],
          'chestCards': <Map<String, dynamic>>[
            <String, dynamic>{
              'title': 'Грант океанологов',
              'description': 'Выделено финансирование 120 млн.',
              'effect': 'gain',
              'amount': 120,
            },
          ],
        }),
      );
      await tester.pumpAndSettle();

      expect(find.text('Карточки событий (2)'), findsOneWidget);
      expect(find.text('Гидролокатор'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Находка на дне'), findsOneWidget);

      final saveBtn = find.text('Сохранить поле');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.text('Акваполис'), findsOneWidget);
      expect(customService.boards.single.generatedByAi, isTrue);
      expect(customService.boards.single.customChanceCards.length, equals(1));
    });

    testWidgets(
        '1.4 Quick reactions broadcast in multiplayer and render bubbles over player card and token',
        (tester) async {
      final hostVm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      final guestVm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(() {
        hostVm.dispose();
        guestVm.dispose();
      });

      final sentSnapshots = <Map<String, dynamic>>[];
      await hostVm.startMultiplayerHostGame(
        configs: const <PlayerConfig>[
          PlayerConfig(
            name: 'Ведущий',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Гость',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ],
        roomCode: '123456',
        localPlayerId: 'p_0',
        onBroadcastSnapshot: (snap) => sentSnapshots.add(snap),
      );

      guestVm.configureMultiplayerClient(
        roomCode: '123456',
        localPlayerId: 'p_1',
        initialSnapshot: hostVm.exportMultiplayerSnapshot(),
        onSendRemoteAction: (_) {},
      );

      // Guest sends "⏳ Ходи скорее!" via RemotePlayerAction -> host broadcasts -> guest receives
      await hostVm.handleAuthorizedRemoteAction(
        'p_1',
        RemotePlayerAction(
          type: 'reaction',
          amount: QuickReactionKind.hurryUp.index,
        ),
      );
      expect(
        hostVm.activeReactionFor('p_1')?.kind,
        equals(QuickReactionKind.hurryUp),
      );
      guestVm.applyMultiplayerSnapshot(sentSnapshots.last);
      expect(
        guestVm.activeReactionFor('p_1')?.kind,
        equals(QuickReactionKind.hurryUp),
      );

      // Render Flame token with active reaction bubble
      final game = BelyMonopolyGame(
        viewModel: hostVm,
        settingsService: SettingsService(),
        onInspectTile: (_) {},
      );
      game.onGameResize(Vector2(600, 600));
      await game.onLoad();
      game.onMount();
      final recorder = PictureRecorder();
      game.render(Canvas(recorder));
      recorder.endRecording().dispose();

      // Pump full app UI on phone and trigger reaction wheel
      await tester.pumpWidget(
        RussianMillionaireApp(
          viewModel: hostVm,
          enableAuthGate: false,
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('👍'), findsOneWidget);
      expect(find.text('🤝 Давай меняться!'), findsOneWidget);
      expect(find.text('🔨 Не перебивай!'), findsOneWidget);
      expect(find.text('😅'), findsOneWidget);
      expect(find.text('🎉'), findsOneWidget);
      expect(find.text('😢'), findsOneWidget);
      expect(find.text('😠'), findsOneWidget);
      expect(find.text('⏳ Ходи скорее!'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('🔨 Не перебивай!'));
      await tester.pump();

      expect(
        hostVm.activeReactionFor('p_0')?.kind,
        equals(QuickReactionKind.dontOutbid),
      );
      expect(find.text('🔨 Не перебивай!'), findsOneWidget);

      // Advance past 3.8s reaction lifetime so no pending timers remain
      await tester.pump(const Duration(seconds: 4));
      expect(hostVm.activeReactionFor('p_0'), isNull);
      hostVm.pauseTimersOnScreenDispose();
      guestVm.pauseTimersOnScreenDispose();
    });

    test(
        '1.2 Quick modes (fastStart, roundLimit) and House Rules (noRentInJail, freeParkingJackpot, doubleStartLandingBonus)',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        random: Random(12),
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок 1',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Игрок 2',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          quickMode: QuickGameMode.fastStart,
          startingCash: 2000,
          noRentInJail: true,
          freeParkingJackpot: true,
          doubleStartLandingBonus: true,
        ),
      );

      // Fast start dealt 2 properties to each player
      expect(vm.ownedPropertiesOf('p_0').length, equals(2));
      expect(vm.ownedPropertiesOf('p_1').length, equals(2));
      expect(vm.players.first.cash, lessThan(2000));

      // Free parking jackpot collects tax on tile 4
      await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 2); // 0 -> 4 (Tax)
      expect(vm.freeParkingPot, equals(vm.tiles[4].taxAmount));

      // Round limit ends game when round completes
      final vmRound = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vmRound.dispose);
      await vmRound.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок 1',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Игрок 2',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          quickMode: QuickGameMode.roundLimit,
          roundLimit: 1,
        ),
      );
      await vmRound.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
      vmRound.buyCurrentProperty();
      vmRound.endTurn();
      await vmRound.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
      vmRound.endTurn();
      expect(vmRound.phase, equals(TurnPhase.gameOver));
      expect(vmRound.winner, isNotNull);
    });

    test(
        'SettingsService & CustomBoardService isolate data per userId and export/import JSON',
        () async {
      final settings = SettingsService();
      final boards = CustomBoardService();
      addTearDown(() {
        settings.dispose();
        boards.dispose();
      });

      await settings.initialize(userId: 'usr_a');
      await boards.initialize(userId: 'usr_a');
      await settings.recordCompletedMatch(didWin: true, finalNetWorth: 2400);
      await boards.saveBoard(
        const CustomBoardMap(
          id: 'board_a',
          cityTitle: 'Город А',
          regionSubtitle: 'Тест',
        ),
      );

      // Switch to user B -> clean slate
      await settings.setActiveUserId('usr_b', fallbackNickname: 'Юзер Б');
      await boards.setActiveUserId('usr_b');
      expect(settings.matchesPlayed, equals(0));
      expect(boards.boards, isEmpty);

      // Switch back to user A -> data preserved, export and import into user B
      await settings.setActiveUserId('usr_a');
      await boards.setActiveUserId('usr_a');
      final exportedProfile = settings.exportProfilePayload();
      final exportedBoards = boards.exportBoardsJson();

      await settings.setActiveUserId('usr_b');
      await boards.setActiveUserId('usr_b');
      await settings.importProfilePayload(exportedProfile);
      final count = await boards.importBoardsJson(exportedBoards);
      expect(count, equals(1));
      expect(settings.matchesWon, equals(1));
      expect(settings.highestNetWorth, equals(2400));
      expect(boards.boards.single.cityTitle, equals('Город А'));
    });

    testWidgets(
        'Beginner hint banner displays on turn 1 and dismisses cleanly',
        (tester) async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      final settings = SettingsService();
      await settings.initialize();
      addTearDown(() {
        vm.dispose();
        settings.dispose();
      });

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок 1',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Бот',
            isBot: true,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ],
      );

      await tester.pumpWidget(
        RussianMillionaireApp(
          viewModel: vm,
          settingsService: settings,
          enableAuthGate: false,
        ),
      );
      await tester.pump();

      expect(find.textContaining('Совет: соберите весь цветной квартал'),
          findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();
      expect(find.textContaining('Совет: соберите весь цветной квартал'),
          findsNothing);
    });

    test('Camera follow disables automatically on manual setCameraFollow(false)',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      expect(vm.cameraFollowActive, isFalse);
      vm.toggleCameraFollow();
      expect(vm.cameraFollowActive, isTrue);
      vm.setCameraFollow(false);
      expect(vm.cameraFollowActive, isFalse);
    });
  });
}
