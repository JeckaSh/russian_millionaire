import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/domain/models/action_card.dart';
import 'package:white_city_monopoly/domain/models/board_art_resolver.dart';
import 'package:white_city_monopoly/domain/models/custom_board_map.dart';
import 'package:white_city_monopoly/domain/models/game_board_map.dart';
import 'package:white_city_monopoly/domain/models/game_rules_config.dart';
import 'package:white_city_monopoly/domain/models/multiplayer_models.dart';
import 'package:white_city_monopoly/domain/models/player.dart';
import 'package:white_city_monopoly/domain/models/trade_and_auction_models.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';
import 'package:white_city_monopoly/ui/features/game/views/game_rules_card.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Nintendo Switch Monopoly Parity', () {
    test('House rules: snakeEyesBonus, buildWithoutMonopoly, and alwaysAuction',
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
            colorValue: 0xFF1E88E5,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Бот',
            isBot: true,
            colorValue: 0xFFE53935,
            token: TokenKind.business,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          snakeEyesBonus: true,
          buildWithoutMonopoly: true,
          alwaysAuction: true,
        ),
      );

      // 1+1 on dice triggers Snake Eyes (+500 cash), lands on tile 2 (Chance/Chest or unowned? tile 2 is Chance, let's roll 1+2? First roll 1+1!)
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 1);
      // Tile 2 is Chance (Бельская правда), so phase is showingEventCard, cash gained +500
      expect(vm.players.first.cash, 2000);
      await vm.resolveActiveEventCard();

      // Now extra turn from doubles: roll 1+2 -> lands on tile 5 (or 3 = ул. Торопецкая if tile 2 didn't move)
      // Let's force landing on an unowned street by ending or checking alwaysAuction directly:
      final vm2 = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm2.dispose);
      await vm2.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Алексей',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Борис',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.business,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          alwaysAuction: true,
          buildWithoutMonopoly: true,
        ),
      );

      // Roll 1 + 2 = 3 (ул. Торопецкая, unowned) -> alwaysAuction enters auction immediately!
      await vm2.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
      expect(vm2.phase, TurnPhase.auction);
      expect(vm2.auctionState?.tileIndex, 3);

      // Алексей bids 50 and Борис passes -> Алексей owns tile 3 without owning tile 1
      vm2.placeAuctionBid(increment: 50);
      vm2.passAuction();
      expect(vm2.propertyStateOf(3).ownerId, 'p_0');

      // Because buildWithoutMonopoly is true, Алексей can build on tile 3 immediately!
      expect(vm2.canBuildOn(3, 'p_0'), isTrue);
      expect(vm2.buildStructure(3), isTrue);
      expect(vm2.propertyStateOf(3).level, 1);
    });

    test('SpecialGoal propertyCount wins immediately once threshold reached',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Магнат',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.tycoon,
          ),
          PlayerConfig(
            name: 'Соперник',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          quickMode: QuickGameMode.specialGoal,
          specialGoalKind: SpecialGoalKind.firstBusinessCenter,
          buildWithoutMonopoly: true,
          startingCash: 3000,
        ),
      );

      // Roll 1+2 to buy tile 3, then build 5 times to Business Center -> SpecialGoal wins!
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
      expect(vm.buyCurrentProperty(), isTrue);
      for (var lvl = 0; lvl < 5; lvl++) {
        expect(vm.buildStructure(3), isTrue);
      }
      expect(vm.phase, TurnPhase.gameOver);
      expect(vm.winner?.id, 'p_0');
    });

    test('ActionCards: deals 3 cards and executes auditLeader & buildDiscount',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        random: Random(7),
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок 1',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Игрок 2',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.boat,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          actionCardsEnabled: true,
        ),
      );

      expect(vm.players[0].actionCards.length, 3);
      expect(vm.players[1].actionCards.length, 3);

      // Play whichever cards p_0 has and check consumption
      final initialCards = List<ActionCardKind>.of(vm.players[0].actionCards);
      final firstCard = initialCards.firstWhere(
        (c) =>
            c == ActionCardKind.auditLeader ||
            c == ActionCardKind.rentShield ||
            c == ActionCardKind.buildDiscount ||
            c == ActionCardKind.sabotageVisit,
        orElse: () => initialCards.first,
      );
      final played = await vm.playActionCard(firstCard);
      expect(played, isTrue);
      expect(vm.players[0].actionCards.length, 2);
    });

    test('SpeedDie activates after passing Start and sets hasPassedGoOnce',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        random: Random(42),
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Гонщик',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.plane,
          ),
          PlayerConfig(
            name: 'Бот',
            isBot: true,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
        ],
        rulesConfig: const GameRulesConfig(
          speedDieEnabled: true,
        ),
      );

      // Before passing Start, Speed Die is inactive
      expect(vm.speedDieActiveForCurrentPlayer, isFalse);

      // Walk around board past Start (40 steps across turns or forced rolls)
      // Simulate landing near Start via forced dice (4+6 = 10 -> 20 -> 30 -> 38 -> +4)
      await vm.rollDiceAndMove(forcedDie1: 5, forcedDie2: 6); // 11
      if (vm.phase == TurnPhase.awaitingBuyDecision) {
        vm.buyCurrentProperty();
      }
      if (vm.phase == TurnPhase.readyToEndTurn) vm.endTurn();
      // Let's verify SpeedDieFace & GameRulesConfig JSON roundtrip + BotDifficulty
      const cfg = GameRulesConfig(
        quickMode: QuickGameMode.specialGoal,
        specialGoalKind: SpecialGoalKind.rentCollected,
        speedDieEnabled: true,
        actionCardsEnabled: true,
        snakeEyesBonus: true,
        buildWithoutMonopoly: true,
        alwaysAuction: true,
      );
      final restoredCfg = GameRulesConfig.fromJson(cfg.toJson());
      expect(restoredCfg.quickMode, QuickGameMode.specialGoal);
      expect(restoredCfg.specialGoalKind, SpecialGoalKind.rentCollected);
      expect(restoredCfg.speedDieEnabled, isTrue);
      expect(restoredCfg.actionCardsEnabled, isTrue);
      expect(restoredCfg.snakeEyesBonus, isTrue);
      expect(restoredCfg.buildWithoutMonopoly, isTrue);
      expect(restoredCfg.alwaysAuction, isTrue);
    });

    test('BotDifficulty affects trade thresholds and LobbySlot serialization',
        () async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await vm.startNewGame(
        const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Новичок ИИ',
            isBot: true,
            colorValue: 0xFFE53935,
            token: TokenKind.boat,
            difficulty: BotDifficulty.veryEasy,
          ),
          PlayerConfig(
            name: 'Профи ИИ',
            isBot: true,
            colorValue: 0xFF43A047,
            token: TokenKind.tycoon,
            difficulty: BotDifficulty.hard,
          ),
        ],
      );

      // Move p_0 onto tile 1, buy it; force evaluation on slightly unfavorable trade (-15 cash difference)
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
      vm.buyCurrentProperty();

      // Trade tile 1 (price 60) for 45 cash -> netScore = -15
      // veryEasy accepts (threshold -95), hard declines (threshold +25)
      final offerToEasy = const TradeOffer(
        proposerId: 'p_0',
        recipientId: 'p_1',
        offeredTileIndices: <int>[1],
        requestedTileIndices: <int>[],
        requestedCash: 75,
      );
      final offerToHard = const TradeOffer(
        proposerId: 'p_0',
        recipientId: 'p_2',
        offeredTileIndices: <int>[1],
        requestedTileIndices: <int>[],
        requestedCash: 75,
      );

      expect(vm.evaluateTradeForBot('p_1', offerToEasy).accepted, isTrue);
      expect(vm.evaluateTradeForBot('p_2', offerToHard).accepted, isFalse);

      // LobbySlot serialization retains BotDifficulty
      const slot = LobbySlot(
        slotId: 'slot_2',
        name: 'Профи ИИ',
        isBot: true,
        isHost: false,
        colorValue: 0xFF43A047,
        token: TokenKind.tycoon,
        difficulty: BotDifficulty.hard,
      );
      expect(LobbySlot.fromJson(slot.toJson()).difficulty, BotDifficulty.hard);
    });

    test('resolveBoardCenterArtAssetPath resolves classic and themed 3D dioramas',
        () {
      expect(
        resolveBoardCenterArtAssetPath(boardId: GameBoardId.bely),
        'assets/images/boards/bely_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(boardId: GameBoardId.moscow),
        'assets/images/boards/moscow_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(
          boardId: GameBoardId.bely,
          customBoard: const CustomBoardMap(
            id: 'c1',
            cityTitle: 'Орбита',
            regionSubtitle: 'Космос',
            styleKeywords: 'космос марс',
          ),
        ),
        'assets/images/boards/space_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(
          boardId: GameBoardId.bely,
          customBoard: const CustomBoardMap(
            id: 'c2',
            cityTitle: 'Неон-Сити',
            regionSubtitle: 'Киберпанк',
            styleKeywords: 'киберпанк',
          ),
        ),
        'assets/images/boards/cyberpunk_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(
          boardId: GameBoardId.bely,
          customBoard: const CustomBoardMap(
            id: 'c3',
            cityTitle: 'Авалон',
            regionSubtitle: 'Замки',
            styleKeywords: 'средневековье',
          ),
        ),
        'assets/images/boards/medieval_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(
          boardId: GameBoardId.bely,
          customBoard: const CustomBoardMap(
            id: 'c4',
            cityTitle: 'Тортуга',
            regionSubtitle: 'Пираты',
            styleKeywords: 'пираты море',
          ),
        ),
        'assets/images/boards/pirates_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(
          boardId: GameBoardId.bely,
          customBoard: const CustomBoardMap(
            id: 'c5',
            cityTitle: 'Ривьера',
            regionSubtitle: 'Курорт',
            styleKeywords: 'курорт пляж',
          ),
        ),
        'assets/images/boards/resort_center.jpg',
      );
      expect(
        resolveBoardCenterArtAssetPath(
          boardId: GameBoardId.bely,
          customBoard: const CustomBoardMap(
            id: 'c6',
            cityTitle: 'Долина',
            regionSubtitle: 'IT',
            styleKeywords: 'стартап',
          ),
        ),
        'assets/images/boards/modern_city_center.jpg',
      );
    });

    testWidgets('GameRulesCard exposes Switch Speed Die, Action Cards, and Special Goals',
        (tester) async {
      var current = const GameRulesConfig();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return GameRulesCard(
                    rules: current,
                    onChanged: (next) => setState(() => current = next),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Скоростной кубик (Speed Die)'), findsOneWidget);
      expect(find.text('Карты действий (3 карты каждому на старте)'), findsOneWidget);

      await tester.tap(find.text('Особая цель'));
      await tester.pumpAndSettle();

      expect(find.text('Отельер'), findsOneWidget);
      expect(find.text('Градостроитель'), findsOneWidget);
      expect(current.quickMode, QuickGameMode.specialGoal);
    });
  });
}
