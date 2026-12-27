import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/data/repositories/bely_board_repository.dart';
import 'package:white_city_monopoly/data/services/multiplayer_service.dart';
import 'package:white_city_monopoly/data/services/room_transport.dart';
import 'package:white_city_monopoly/domain/models/board_tile.dart';
import 'package:white_city_monopoly/domain/models/multiplayer_models.dart';
import 'package:white_city_monopoly/domain/models/player.dart';
import 'package:white_city_monopoly/domain/models/trade_and_auction_models.dart';
import 'package:white_city_monopoly/main.dart';
import 'package:white_city_monopoly/ui/features/game/flame/board_layout_geometry.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('BelyBoardRepository & Geometry', () {
    test('contains 40 authentic tiles of Bely, Tver Oblast', () {
      const tiles = BelyBoardRepository.tiles;
      expect(tiles.length, equals(40));
      expect(tiles[0].type, equals(TileType.start));
      expect(tiles[10].type, equals(TileType.jail));
      expect(tiles[20].type, equals(TileType.freeParking));
      expect(tiles[30].type, equals(TileType.goToJail));

      final names = tiles.map((t) => t.name).join(' | ');
      expect(names, contains('Парк «Бельская крепость»'));
      expect(names, contains('Соборная гора (Городской вал)'));
      expect(names, contains('Мост Патона через Обшу'));
      expect(names, contains('Автостанция «Белый»'));
      expect(names, contains('Краеведческий музей'));
      expect(names, contains('Храм Петра и Павла'));
      expect(names, contains('Памятник Николаю Японскому'));
      expect(names, contains('Танк-памятник Т-34'));
      expect(names, contains('Мемориал Сибирякам (Плоское)'));
      expect(names, contains('Газета «Бельская правда»'));
      expect(names, contains('Администрация города'));
    });

    test('hitTestTile maps all 40 tile centers accurately', () {
      for (var i = 0; i < 40; i++) {
        final center = BoardLayoutGeometry.tiles[i].center;
        expect(BoardLayoutGeometry.hitTestTile(center), equals(i));
      }
    });
  });

  group('GameViewModel Monopoly Rules', () {
    late GameViewModel vm;

    setUp(() async {
      vm = GameViewModel(
        random: Random(42),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      await vm.startNewGame(const <PlayerConfig>[
        PlayerConfig(
          name: 'Инвестор Иван',
          isBot: false,
          colorValue: 0xFFE53935,
          token: TokenKind.car,
        ),
        PlayerConfig(
          name: 'Девелопер Пётр',
          isBot: false,
          colorValue: 0xFF1E88E5,
          token: TokenKind.boat,
        ),
      ]);
    });

    tearDown(() {
      vm.dispose();
    });

    test('buying property, monopoly rent doubling, and even house building',
        () async {
      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
      expect(vm.currentPlayer!.position, equals(1));
      expect(vm.phase, equals(TurnPhase.awaitingBuyDecision));

      expect(vm.buyCurrentProperty(), isTrue);
      expect(vm.currentPlayer!.cash, equals(1440));
      expect(vm.calculateRent(1), equals(2));
      vm.endTurn();

      await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
      expect(vm.players[1].cash, equals(1498));
      expect(vm.players[0].cash, equals(1442));
      vm.endTurn();

      await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 0);
      expect(vm.currentPlayer!.position, equals(3));
      expect(vm.buyCurrentProperty(), isTrue);

      expect(vm.ownsFullDistrict('p_0', DistrictGroup.brown), isTrue);
      expect(vm.calculateRent(1), equals(4));
      expect(vm.calculateRent(3), equals(8));

      expect(vm.buildStructure(1), isTrue);
      expect(vm.canBuildOn(1), isFalse);
      expect(vm.canBuildOn(3), isTrue);
      expect(vm.buildStructure(3), isTrue);
      expect(vm.canBuildOn(1), isTrue);

      expect(vm.chronicle, isNotEmpty);
      expect(vm.chronicle.first.amountBadge, equals('-50 млн'));
      expect(vm.chronicle.first.details, contains('выросла до 20 млн'));
      expect(
        vm.chronicle.any((e) => e.details.contains('Собран весь квартал')),
        isTrue,
      );
    });

    test('supports up to 6 players with distinct tokens and non-overlapping board anchors',
        () async {
      final vm6 = GameViewModel(random: Random(99), enableAnimations: false);
      addTearDown(vm6.dispose);

      final configs = List<PlayerConfig>.generate(
        6,
        (i) => PlayerConfig(
          name: 'Участник ${i + 1}',
          isBot: i >= 2,
          colorValue: 0xFF100000 + i * 0x112233,
          token: TokenKind.values[i],
        ),
      );
      await vm6.startNewGame(configs);
      expect(vm6.players.length, equals(6));
      expect(vm6.players.every((p) => p.cash == 1500), isTrue);
      expect(vm6.chronicle.first.details, contains('1500 млн'));

      // Check 6 co-located token anchors on corner (0), edge (5, 15), and jail/visit (10)
      for (final tileIdx in const <int>[0, 5, 10, 15]) {
        final anchors = <Offset>{
          for (var slot = 0; slot < 6; slot++)
            BoardLayoutGeometry.tokenAnchor(
              tileIndex: tileIdx,
              inJail: false,
              slotIndex: slot,
              slotCount: 6,
            ),
        };
        expect(anchors.length, equals(6));
      }
      final jailAnchors = <Offset>{
        for (var slot = 0; slot < 6; slot++)
          BoardLayoutGeometry.tokenAnchor(
            tileIndex: 10,
            inJail: true,
            slotIndex: slot,
            slotCount: 6,
          ),
      };
      expect(jailAnchors.length, equals(6));
    });

    test('three consecutive doubles sends player to Police Department (tile 10)',
        () async {
      final vm2 = GameViewModel(
        random: Random(7),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      await vm2.startNewGame(const <PlayerConfig>[
        PlayerConfig(
          name: 'А',
          isBot: false,
          colorValue: 0xFFE53935,
          token: TokenKind.car,
        ),
        PlayerConfig(
          name: 'Б',
          isBot: false,
          colorValue: 0xFF1E88E5,
          token: TokenKind.boat,
        ),
      ]);
      await vm2.rollDiceAndMove(forcedDie1: 3, forcedDie2: 3);
      vm2.skipBuyingProperty();
      expect(vm2.phase, equals(TurnPhase.auction));
      vm2.passAuction();
      vm2.passAuction();
      expect(vm2.phase, equals(TurnPhase.waitingForRoll));

      await vm2.rollDiceAndMove(forcedDie1: 2, forcedDie2: 2);
      expect(vm2.currentPlayer!.inJail, isFalse);
      expect(vm2.phase, equals(TurnPhase.waitingForRoll));

      await vm2.rollDiceAndMove(forcedDie1: 4, forcedDie2: 4);
      expect(vm2.currentPlayer!.position, equals(10));
      expect(vm2.currentPlayer!.inJail, isTrue);
      expect(vm2.phase, equals(TurnPhase.readyToEndTurn));
      vm2.dispose();
    });

    test(
        'initial turn-order dice roll-off sorts 1st..Nth and resolves ties via tie-breaker round',
        () async {
      final rollVm = GameViewModel(
        random: Random(15),
        enableAnimations: false,
        enableTurnOrderRollOff: true,
      );
      addTearDown(rollVm.dispose);

      await rollVm.startNewGame(const <PlayerConfig>[
        PlayerConfig(
          name: 'Анна',
          isBot: false,
          colorValue: 0xFFE53935,
          token: TokenKind.car,
        ),
        PlayerConfig(
          name: 'Борис',
          isBot: false,
          colorValue: 0xFF1E88E5,
          token: TokenKind.business,
        ),
        PlayerConfig(
          name: 'Вера',
          isBot: false,
          colorValue: 0xFF43A047,
          token: TokenKind.boat,
        ),
        PlayerConfig(
          name: 'Глеб',
          isBot: false,
          colorValue: 0xFFFB8C00,
          token: TokenKind.gadget,
        ),
      ]);

      expect(rollVm.phase, equals(TurnPhase.determiningOrder));
      expect(rollVm.rollOffState, isNotNull);
      expect(rollVm.rollOffState!.round, equals(1));
      expect(rollVm.activeRollOffPlayer!.name, equals('Анна'));

      // Round 1 rolls: Анна=5, Борис=8, Вера=8 (tie for 2nd/3rd!), Глеб=11
      await rollVm.rollForTurnOrder(forcedDie1: 2, forcedDie2: 3); // Анна: 5
      await rollVm.rollForTurnOrder(forcedDie1: 4, forcedDie2: 4); // Борис: 8
      await rollVm.rollForTurnOrder(forcedDie1: 5, forcedDie2: 3); // Вера: 8
      await rollVm.rollForTurnOrder(forcedDie1: 6, forcedDie2: 5); // Глеб: 11

      // Tie-breaker round 2 starts ONLY for Борис ('p_1') and Вера ('p_2')!
      expect(rollVm.phase, equals(TurnPhase.determiningOrder));
      expect(rollVm.rollOffState!.round, equals(2));
      expect(
        rollVm.rollOffState!.pendingRollerIds,
        equals(const <String>['p_1', 'p_2']),
      );

      await rollVm.rollForTurnOrder(forcedDie1: 1, forcedDie2: 2); // Борис: 3
      await rollVm.rollForTurnOrder(forcedDie1: 5, forcedDie2: 4); // Вера: 9

      // Now turn order is finalized and match begins at waitingForRoll!
      expect(rollVm.phase, equals(TurnPhase.waitingForRoll));
      expect(
        rollVm.players.map((p) => p.name).toList(),
        equals(const <String>['Глеб', 'Вера', 'Борис', 'Анна']),
      );
      expect(rollVm.currentPlayer!.name, equals('Глеб'));
    });
  });

  group('Online Multiplayer (6-digit room, max players, bots & sync)', () {
    test('host creates 6-digit room, configures max players/bots, guest joins and plays',
        () async {
      final hub = InMemoryRoomTransportHub();

      final hostVm = GameViewModel(
        random: Random(11),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      final guestVm = GameViewModel(
        random: Random(22),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      final extraVm = GameViewModel(
        random: Random(33),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );

      final hostMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(101),
      )..attachViewModel(hostVm);

      final guestMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(202),
      )..attachViewModel(guestVm);

      final extraMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(303),
        joinTimeout: const Duration(milliseconds: 500),
      )..attachViewModel(extraVm);

      addTearDown(() {
        hostMp.dispose();
        guestMp.dispose();
        extraMp.dispose();
        hostVm.dispose();
        guestVm.dispose();
        extraVm.dispose();
      });

      // 1. Host creates room -> 6-digit code
      final code = await hostMp.createRoom(hostNickname: 'Девелопер Белого');
      expect(code, isNotNull);
      expect(RegExp(r'^\d{6}$').hasMatch(code!), isTrue);
      expect(hostMp.status, equals(MultiplayerStatus.inLobby));

      // 2. Host verifies 6-player max limit works, then configures maxPlayers = 3 and adds 1 AI bot
      hostMp.setMaxPlayers(6);
      expect(hostMp.maxPlayers, equals(6));
      hostMp.setMaxPlayers(3);
      expect(hostMp.maxPlayers, equals(3));
      expect(hostMp.addBot(), isTrue);
      expect(hostMp.slots.length, equals(2));

      // 3. Guest joins using the 6-digit code
      final joined = await guestMp.joinRoom(
        code: code,
        nickname: 'Гость из Твери',
      );
      expect(joined, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hostMp.slots.length, equals(3));
      expect(guestMp.slots.length, equals(3));
      expect(guestMp.maxPlayers, equals(3));

      // 4. Room is now full (3/3): 4th player is rejected
      final extraJoined = await extraMp.joinRoom(
        code: code,
        nickname: 'Лишний Инвестор',
      );
      expect(extraJoined, isFalse);
      expect(extraMp.errorMessage, contains('заполнена'));

      // 5. Host starts multiplayer match
      expect(await hostMp.startMatch(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(hostVm.isMultiplayer, isTrue);
      expect(guestVm.isMultiplayer, isTrue);
      expect(hostVm.players.length, equals(3));
      expect(guestVm.players.length, equals(3));

      // Turn 1: Host ('p_0') controls turn; Guest cannot control Host's turn
      expect(hostVm.canControlCurrentTurn, isTrue);
      expect(guestVm.canControlCurrentTurn, isFalse);

      await hostVm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2); // tile 3
      expect(hostVm.buyCurrentProperty(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Verify Guest sees Host's new position, purchase, and cash
      expect(guestVm.players[0].position, equals(3));
      expect(guestVm.propertyStateOf(3).ownerId, equals('p_0'));

      // Host ends turn -> Bot ('p_1') plays automatically -> Guest ('p_2') gets turn!
      hostVm.endTurn();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(hostVm.currentPlayer!.id, equals('p_2'));
      expect(guestVm.currentPlayer!.id, equals('p_2'));
      expect(hostVm.canControlCurrentTurn, isFalse);
      expect(guestVm.canControlCurrentTurn, isTrue);

      // Guest rolls dice remotely -> Host executes and syncs back to Guest
      await guestVm.rollDiceAndMove();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(hostVm.players[2].position, greaterThan(0));
      expect(guestVm.players[2].position, equals(hostVm.players[2].position));
    });

    test(
        'kicks inactive Guest after timeout and hands over control to AI automatically',
        () async {
      final hub = InMemoryRoomTransportHub();
      final hostVm = GameViewModel(
        random: Random(81),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        multiplayerInactivityTimeout: const Duration(milliseconds: 140),
      );
      final guestVm = GameViewModel(
        random: Random(82),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        multiplayerInactivityTimeout: const Duration(milliseconds: 140),
      );

      final hostMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(801),
      )..attachViewModel(hostVm);
      final guestMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(802),
      )..attachViewModel(guestVm);

      addTearDown(() {
        hostMp.dispose();
        guestMp.dispose();
        hostVm.dispose();
        guestVm.dispose();
      });

      final code = await hostMp.createRoom(hostNickname: 'Активный Хост');
      expect(
        await guestMp.joinRoom(code: code!, nickname: 'Спящий Гость'),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await hostMp.startMatch(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Host acts promptly and ends turn -> now waiting on Guest ('p_1')
      await hostVm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
      hostVm.buyCurrentProperty();
      hostVm.endTurn();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hostVm.currentPlayer!.id, equals('p_1'));

      // Guest shows no activity past the inactivity timeout
      await Future<void>.delayed(const Duration(milliseconds: 260));

      // Guest is kicked out of the match to Setup with a kick notice
      expect(guestVm.phase, equals(TurnPhase.setup));
      expect(guestMp.kickedNoticeMessage, isNotNull);
      expect(guestMp.kickedNoticeMessage, contains('60 секунд'));

      // On Host, Guest's slot is now an AI bot that took over and finished its turn!
      expect(hostVm.players[1].isBot, isTrue);
      expect(hostVm.players[1].name, equals('Спящий Гость (ИИ)'));
      expect(hostVm.players[1].position, greaterThan(0));
      expect(hostVm.currentPlayer!.id, equals('p_0'));
    });

    test(
        'kicks inactive Host after timeout, migrates Host role to Guest, and converts old Host to AI',
        () async {
      final hub = InMemoryRoomTransportHub();
      final hostVm = GameViewModel(
        random: Random(91),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        multiplayerInactivityTimeout: const Duration(milliseconds: 140),
      );
      final guestVm = GameViewModel(
        random: Random(92),
        enableAnimations: false,
        enableTurnOrderRollOff: false,
        multiplayerInactivityTimeout: const Duration(seconds: 5),
      );

      final hostMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(901),
      )..attachViewModel(hostVm);
      final guestMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(902),
      )..attachViewModel(guestVm);

      addTearDown(() {
        hostMp.dispose();
        guestMp.dispose();
        hostVm.dispose();
        guestVm.dispose();
      });

      final code = await hostMp.createRoom(hostNickname: 'Спящий Ведущий');
      expect(
        await guestMp.joinRoom(code: code!, nickname: 'Активный Гость'),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await hostMp.startMatch(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Host ('p_0') does nothing past the inactivity timeout
      await Future<void>.delayed(const Duration(milliseconds: 280));

      // Old Host is kicked to Setup with notice
      expect(hostVm.phase, equals(TurnPhase.setup));
      expect(hostMp.kickedNoticeMessage, isNotNull);

      // Guest is promoted to authoritative Host, old Host is now AI and played its turn!
      expect(guestMp.isHost, isTrue);
      expect(guestVm.isMultiplayerHost, isTrue);
      expect(guestVm.players[0].isBot, isTrue);
      expect(guestVm.players[0].name, equals('Спящий Ведущий (ИИ)'));
      expect(guestVm.currentPlayer!.id, equals('p_1'));
      expect(guestVm.canControlCurrentTurn, isTrue);
    });

    test(
        'online multiplayer synchronizes initial turn-order roll-off across Host, AI Bot, and Guest',
        () async {
      final hub = InMemoryRoomTransportHub();
      final hostVm = GameViewModel(
        random: Random(301),
        enableAnimations: false,
        enableTurnOrderRollOff: true,
      );
      final guestVm = GameViewModel(
        random: Random(302),
        enableAnimations: false,
        enableTurnOrderRollOff: true,
      );

      final hostMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(1301),
      )..attachViewModel(hostVm);
      final guestMp = MultiplayerService(
        transportFactory: hub.createTransport,
        random: Random(1302),
      )..attachViewModel(guestVm);

      addTearDown(() {
        hostMp.dispose();
        guestMp.dispose();
        hostVm.dispose();
        guestVm.dispose();
      });

      final code = await hostMp.createRoom(hostNickname: 'Хост');
      hostMp.addBot();
      expect(await guestMp.joinRoom(code: code!, nickname: 'Гость'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(await hostMp.startMatch(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(hostVm.phase, equals(TurnPhase.determiningOrder));
      expect(guestVm.phase, equals(TurnPhase.determiningOrder));

      // Complete all roll-off rounds (including any random tie-breaks)
      for (var step = 0;
          step < 10 && hostVm.phase == TurnPhase.determiningOrder;
          step++) {
        if (hostVm.canControlRollOffTurn) {
          await hostVm.rollForTurnOrder();
        } else if (guestVm.canControlRollOffTurn) {
          await guestVm.rollForTurnOrder();
        }
        await Future<void>.delayed(const Duration(milliseconds: 35));
      }

      expect(hostVm.phase, equals(TurnPhase.waitingForRoll));
      expect(guestVm.phase, equals(TurnPhase.waitingForRoll));
      expect(
        guestVm.players.map((p) => p.id).toList(),
        equals(hostVm.players.map((p) => p.id).toList()),
      );
    });
  });

  testWidgets(
      'renders main menu, updates nickname, tests multiplayer lobby & single player on phone',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final hub = InMemoryRoomTransportHub();
    final vm = GameViewModel(enableAnimations: false);
    final mp = MultiplayerService(
      transportFactory: hub.createTransport,
      random: Random(55),
    )..attachViewModel(vm);
    addTearDown(() {
      mp.dispose();
      vm.dispose();
    });

    await tester.pumpWidget(
      BelyMonopolyApp(
        viewModel: vm,
        multiplayerService: mp,
        enableAuthGate: false,
      ),
    );
    await tester.pump();

    // 1. Main Menu has active "Сетевая игра", "Одиночная игра", "Генератор полей", "Настройки", "Правила"
    expect(find.text('РУССКИЙ МИЛЛИОНЕР'), findsOneWidget);
    expect(find.text('Одиночная игра'), findsOneWidget);
    expect(find.text('Сетевая игра'), findsOneWidget);
    expect(find.text('Генератор полей'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Правила'), findsOneWidget);

    // Quick check: opening and closing Rules sheet from Main Menu
    await tester.tap(find.text('Правила'));
    await tester.pumpAndSettle();
    expect(find.text('Правила и механики игры'), findsOneWidget);
    await tester.tap(find.text('Понятно, к игре'));
    await tester.pumpAndSettle();

    final multiplayerButton = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Сетевая игра'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(multiplayerButton.onPressed, isNotNull);

    // 2. Open Settings and save custom nickname
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Бельский Инвестор');
    await tester.tap(find.text('Сохранить никнейм'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    final backToMenuBtn = find.text('Вернуться в главное меню');
    ScaffoldMessenger.of(tester.element(backToMenuBtn)).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.ensureVisible(backToMenuBtn);
    await tester.pumpAndSettle();
    await tester.tap(backToMenuBtn);
    await tester.pumpAndSettle();
    expect(find.text('Игрок: Бельский Инвестор'), findsOneWidget);

    // 3. Open Multiplayer -> "Через Интернет" -> Board -> Players -> Create room!
    await tester.tap(find.text('Сетевая игра'));
    await tester.pumpAndSettle();

    expect(find.text('На одном устройстве'), findsOneWidget);
    expect(find.text('Через Интернет'), findsOneWidget);
    await tester.tap(find.text('Через Интернет'));
    await tester.pumpAndSettle();

    expect(find.text('Создать игру'), findsOneWidget);
    expect(find.text('Присоединиться к комнате'), findsOneWidget);

    await tester.tap(find.text('Создать игру'));
    await tester.pumpAndSettle();
    expect(find.text('Выбор типа поля'), findsOneWidget);
    await tester.tap(find.text('Классические поля'));
    await tester.pumpAndSettle();
    expect(find.text('Выбор игрового поля'), findsOneWidget);
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    expect(find.text('Настройка количества игроков'), findsOneWidget);

    await tester.tap(find.text('Создать игру'));
    await tester.pumpAndSettle();

    expect(find.text('КОД КОМНАТЫ ДЛЯ ПОДКЛЮЧЕНИЯ'), findsOneWidget);
    expect(mp.roomCode?.length, equals(6));

    final addBotBtn = find.text('Добавить ИИ-бота в свободный слот');
    await tester.scrollUntilVisible(
      addBotBtn,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(addBotBtn);
    await tester.pumpAndSettle();

    final startNetBtn = find.textContaining('Начать сетевую партию');
    await tester.scrollUntilVisible(
      startNetBtn,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(startNetBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('БЕЛЫЙ • #${mp.roomCode}'), findsOneWidget);

    // 4. Match begins with Turn-Order Dice Roll-Off!
    expect(find.text('ЖЕРЕБЬЁВКА ОЧЕРЁДНОСТИ ХОДОВ'), findsOneWidget);
    expect(
      find.text('Бросить на очерёдность (Бельский Инвестор)'),
      findsOneWidget,
    );

    await tester.tap(find.text('Бросить на очерёдность (Бельский Инвестор)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    // If a random tie occurred with the AI bot, roll once more to break it
    while (vm.phase == TurnPhase.determiningOrder) {
      if (vm.canControlRollOffTurn) {
        await vm.rollForTurnOrder();
      }
      await tester.pump(const Duration(milliseconds: 60));
    }

    // If AI won 1st place in roll-off, it already plays its turn automatically in non-animated mode
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('Бросить кубики (Бельский Инвестор)'), findsOneWidget);
    expect(find.text('Сделка'), findsOneWidget);
    expect(find.text('Мои активы'), findsOneWidget);
  });

  testWidgets(
      'local setup lobby supports Single Player (1-5 bots) and On One Device (up to 6 players/bots)',
      (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final vm = GameViewModel(enableAnimations: false);
    addTearDown(vm.dispose);

    await tester.pumpWidget(BelyMonopolyApp(viewModel: vm, enableAuthGate: false));
    await tester.pump();

    // Open Single-Player setup from Main Menu (Category -> Board -> Players)
    await tester.tap(find.text('Одиночная игра'));
    await tester.pumpAndSettle();

    expect(find.text('Выбор типа поля'), findsOneWidget);
    expect(find.text('Классические поля'), findsOneWidget);
    expect(find.text('Пользовательские поля'), findsOneWidget);
    await tester.tap(find.text('Классические поля'));
    await tester.pumpAndSettle();

    expect(find.text('Выбор игрового поля'), findsOneWidget);
    expect(find.text('Город Белый'), findsOneWidget);
    expect(find.text('Москва'), findsOneWidget);
    expect(find.text('Назад'), findsOneWidget);
    expect(find.text('Далее'), findsOneWidget);

    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();

    // Step 2: Single-Player only (1-5 bots), without "На одном устройстве"
    expect(find.text('Настройка количества игроков'), findsOneWidget);
    expect(find.text('Количество ботов:'), findsOneWidget);
    expect(find.text('На одном устройстве'), findsNothing);
    expect(find.text('Назад'), findsOneWidget);
    expect(find.text('Начать игру'), findsOneWidget);

    // Return to Main Menu and open "Сетевая игра" -> "На одном устройстве"
    final backBtn = find.text('Назад');
    await tester.ensureVisible(backBtn);
    await tester.pumpAndSettle();
    await tester.tap(backBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Назад'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Назад'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сетевая игра'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('На одном устройстве'));
    await tester.pumpAndSettle();

    expect(find.text('Классические поля'), findsOneWidget);
    await tester.tap(find.text('Классические поля'));
    await tester.pumpAndSettle();

    expect(find.text('Выбор игрового поля'), findsOneWidget);
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Реальные игроки ходят по очереди с одного устройства'),
      findsOneWidget,
    );

    final addHumanBtn = find.text('+ Игрок');
    final addBotBtn = find.text('+ ИИ-бот');
    await tester.scrollUntilVisible(
      addHumanBtn,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(addHumanBtn); // 3rd participant (Human)
    await tester.pump();
    await tester.tap(addBotBtn); // 4th participant (Bot)
    await tester.pump();
    await tester.tap(addHumanBtn); // 5th participant (Human)
    await tester.pump();
    await tester.tap(addBotBtn); // 6th participant (Bot)
    await tester.pumpAndSettle();

    expect(find.textContaining('Сейчас участников: 6/6'), findsOneWidget);

    final startBtn = find.text('Начать игру');
    await tester.ensureVisible(startBtn);
    await tester.pumpAndSettle();
    await tester.tap(startBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(vm.players.length, equals(6));
    expect(vm.players[0].isBot, isFalse);
    expect(vm.players[1].isBot, isFalse);
    expect(vm.players[2].isBot, isFalse);
    expect(vm.players[3].isBot, isTrue);
    expect(find.text('1500 млн'), findsWidgets);
  });

  testWidgets(
      'trade builder displays clear itemized give/take bottom deal summary and completes trade',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final vm = GameViewModel(
      random: Random(19),
      enableAnimations: false,
      enableTurnOrderRollOff: false,
    );
    addTearDown(vm.dispose);

    await vm.startNewGame(const <PlayerConfig>[
      PlayerConfig(
        name: 'Алексей',
        isBot: false,
        colorValue: 0xFFE53935,
        token: TokenKind.car,
      ),
      PlayerConfig(
        name: 'Мария',
        isBot: false,
        colorValue: 0xFF1E88E5,
        token: TokenKind.business,
      ),
    ]);

    // Алексей buys tile 6 (Улица Смирнова, 100 млн), Мария buys tile 3 (Торопецкая улица, 60 млн)
    await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 4);
    expect(vm.buyCurrentProperty(), isTrue);
    vm.endTurn();

    await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
    expect(vm.buyCurrentProperty(), isTrue);
    vm.endTurn();

    await tester.pumpWidget(BelyMonopolyApp(viewModel: vm, enableAuthGate: false));
    await tester.pump();

    // Open Trade Builder Sheet during Алексей's turn
    await tester.tap(find.text('Сделка'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Конструктор сделки'), findsOneWidget);
    expect(find.text('1. Вы отдаёте'), findsOneWidget);
    expect(find.text('2. Вы забираете'), findsOneWidget);
    expect(find.text('ВЫ ОТДАЁТЕ'), findsOneWidget);
    expect(find.text('ВЫ ЗАБИРАЕТЕ'), findsOneWidget);

    // Select Улица Смирнова + 50 млн on "1. Вы отдаёте"
    await tester.tap(find.text('+50 млн'));
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Улица Смирнова'),
      ),
    );
    await tester.pump();

    // Bottom summary shows exact property shortName chip ("ул. Смирнова") and total "150 млн"
    expect(find.text('ул. Смирнова'), findsOneWidget);
    expect(find.text('150 млн'), findsOneWidget);

    // Switch to "2. Вы забираете" and pick Торопецкая улица (60 млн)
    await tester.tap(find.text('2. Вы забираете'));
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Торопецкая улица'),
      ),
    );
    await tester.pump();

    // Bottom summary simultaneously shows both "ул. Смирнова" (give) and "ул. Торопецкая" (take)!
    expect(find.text('ул. Смирнова'), findsOneWidget);
    expect(find.text('ул. Торопецкая'), findsOneWidget);
    expect(find.text('60 млн'), findsOneWidget);

    // Submit trade offer -> IncomingTradeOverlayCard opens with clear recipient perspective
    await tester.tap(find.text('Предложить сделку игроку Мария'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('ПРЕДЛОЖЕНИЕ СДЕЛКИ'), findsOneWidget);
    expect(find.text('ВЫ ПОЛУЧИТЕ от Алексей:'), findsOneWidget);
    expect(find.text('ВЫ ОТДАДИТЕ игроку Алексей:'), findsOneWidget);

    final signBtn = find.text('Подписать');
    await tester.ensureVisible(signBtn);
    await tester.pump();
    await tester.tap(signBtn);
    await tester.pump();

    expect(vm.propertyStateOf(3).ownerId, equals('p_0'));
    expect(vm.propertyStateOf(6).ownerId, equals('p_1'));
  });

  testWidgets(
      'counter-offer button pre-populates trade builder and mortgaged trade shows 10% rule overlay',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final vm = GameViewModel(
      random: Random(23),
      enableAnimations: false,
      enableTurnOrderRollOff: false,
    );
    addTearDown(vm.dispose);

    await vm.startNewGame(const <PlayerConfig>[
      PlayerConfig(
        name: 'Алексей',
        isBot: false,
        colorValue: 0xFFE53935,
        token: TokenKind.car,
      ),
      PlayerConfig(
        name: 'Мария',
        isBot: false,
        colorValue: 0xFF1E88E5,
        token: TokenKind.business,
      ),
    ]);

    // Алексей buys tile 6 (Улица Смирнова, 100 млн) and mortgages it (залог 50 млн, комиссия 5 млн, выкуп 55 млн)
    await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 4);
    expect(vm.buyCurrentProperty(), isTrue);
    expect(vm.mortgageProperty(6), isTrue);
    vm.endTurn();

    // Мария buys tile 3 (Торопецкая улица, 60 млн)
    await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
    expect(vm.buyCurrentProperty(), isTrue);
    vm.endTurn();

    // Алексей proposes trading mortgaged tile 6 for Мария's tile 3
    expect(
      vm.proposeTrade(
        const TradeOffer(
          proposerId: 'p_0',
          recipientId: 'p_1',
          offeredTileIndices: <int>[6],
          requestedTileIndices: <int>[3],
        ),
      ),
      isTrue,
    );

    await tester.pumpWidget(BelyMonopolyApp(viewModel: vm, enableAuthGate: false));
    await tester.pump();

    // IncomingTradeOverlayCard shows "Встречное предложение" button!
    expect(find.text('Встречное предложение'), findsOneWidget);
    await tester.ensureVisible(find.text('Встречное предложение'));
    await tester.pump();
    await tester.tap(find.text('Встречное предложение'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Counter-offer builder opens from Мария's perspective with pre-filled inverted items
    expect(find.text('ул. Торопецкая'), findsOneWidget);
    expect(find.text('ул. Смирнова'), findsOneWidget);

    // Мария switches to "2. Вы забираете" and asks +50 млн extra from Алексей
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('2. Вы забираете'),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('+50 млн'),
      ),
    );
    await tester.pump();

    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Отправить встречное предложение (Алексей)'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Overlay updates to ВСТРЕЧНОЕ ПРЕДЛОЖЕНИЕ #1 for Алексей
    expect(find.text('ВСТРЕЧНОЕ ПРЕДЛОЖЕНИЕ #1'), findsOneWidget);
    final mariaCashBeforeSign = vm.players[1].cash;

    // Алексей signs the counter-offer -> Мария receives mortgaged tile 6 -> 10% overlay appears!
    final signBtn = find.text('Подписать');
    await tester.ensureVisible(signBtn);
    await tester.pump();
    await tester.tap(signBtn);
    await tester.pump();

    expect(vm.phase, equals(TurnPhase.resolvingMortgageTransfer));
    expect(find.text('ПЕРЕДАЧА ЗАЛОЖЕННОГО УЧАСТКА'), findsOneWidget);

    // Мария taps "Оставить в залоге • комиссия 10% (-5 млн)"
    await tester.ensureVisible(
      find.text('Оставить в залоге • комиссия 10% (-5 млн)'),
    );
    await tester.pump();
    await tester.tap(
      find.text('Оставить в залоге • комиссия 10% (-5 млн)'),
    );
    await tester.pump();

    expect(vm.propertyStateOf(6).ownerId, equals('p_1'));
    expect(vm.propertyStateOf(6).isMortgaged, isTrue);
    expect(vm.players[1].cash, equals(mariaCashBeforeSign + 50 - 5));
    expect(vm.phase, equals(TurnPhase.waitingForRoll));
  });
}
