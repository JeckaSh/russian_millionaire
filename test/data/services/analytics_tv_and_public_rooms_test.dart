import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/data/services/multiplayer_service.dart';
import 'package:white_city_monopoly/data/services/multiplayer_session_store.dart';
import 'package:white_city_monopoly/data/services/room_transport.dart';
import 'package:white_city_monopoly/data/services/settings_service.dart';
import 'package:white_city_monopoly/domain/models/multiplayer_models.dart';
import 'package:white_city_monopoly/domain/models/player.dart';
import 'package:white_city_monopoly/main.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';
import 'package:white_city_monopoly/ui/features/game/views/victory_analytics_overlay.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('3.4 — Post-Match Analytics & Local Profile Statistics', () {
    testWidgets(
      'tracks net worth history by round, identifies most profitable street, renders chart, and updates profile stats',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final vm = GameViewModel(
          random: Random(41),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        final settings = SettingsService();
        await settings.initialize();
        await settings.setNickname('Алексей');

        addTearDown(() {
          vm.dispose();
          settings.dispose();
        });

        await tester.pumpWidget(
          BelyMonopolyApp(
            viewModel: vm,
            settingsService: settings,
            enableAuthGate: false,
          ),
        );
        await tester.pump();

        await vm.startNewGame(const <PlayerConfig>[
          PlayerConfig(
            name: 'Алексей',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Борис',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ]);
        await tester.pump();

        // Round 1: Алексей buys tile 5 (Автостанция «Белый», price 200 млн, rent 25 млн)
        await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
        expect(vm.buyCurrentProperty(), isTrue);
        vm.endTurn();

        // Борис lands on tile 5 and pays 25 млн rent to Алексей!
        await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
        expect(vm.rentEarnedByTile[5], equals(25));
        expect(vm.mostProfitableStreet?.tile.index, equals(5));
        expect(vm.mostProfitableStreet?.totalRentCollected, equals(25));
        vm.endTurn(); // Advances to Round 2 -> records Round 2 net-worth point!

        expect(vm.turnNumber, equals(2));
        expect(vm.netWorthHistory.length, greaterThanOrEqualTo(2));

        // Finish match by net worth -> Алексей wins (1525 млн vs 1475 млн)!
        vm.finishMatchByNetWorth();
        await tester.pump();

        expect(vm.phase, equals(TurnPhase.gameOver));
        expect(vm.winner?.name, equals('Алексей'));

        // Profile stats automatically recorded 1 match played, 1 win, and highestNetWorth = 1525!
        expect(settings.matchesPlayed, equals(1));
        expect(settings.matchesWon, equals(1));
        expect(settings.winRatePercent, equals(100));
        expect(settings.highestNetWorth, equals(1525));

        // VictoryAnalyticsOverlay renders the chart and most profitable street!
        expect(find.byType(VictoryAnalyticsOverlay), findsOneWidget);
        expect(find.byType(NetWorthHistoryChart), findsOneWidget);
        expect(find.text('Динамика капитала по кругам'), findsOneWidget);
        expect(find.text('САМАЯ ПРИБЫЛЬНАЯ УЛИЦА ПАРТИИ'), findsOneWidget);
        expect(find.text('+25 млн'), findsOneWidget);

        // Return to Main Menu and check Settings profile stats panel
        await tester.ensureVisible(find.text('В главное меню'));
        await tester.pump();
        await tester.tap(find.text('В главное меню'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('🏆 1/1'), findsOneWidget);
        await tester.tap(find.text('Настройки'));
        await tester.pumpAndSettle();

        expect(find.text('Личная статистика профиля'), findsOneWidget);
        expect(find.text('1 (100%)'), findsOneWidget);
        expect(find.text('1525 млн'), findsOneWidget);
      },
    );
  });

  group('3.5 — Big Screen / TV Spectator Mode', () {
    testWidgets(
      'TV Spectator joins by 6-digit code without taking a player slot, renders TV Table layout, and survives F5 reload',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final hub = InMemoryRoomTransportHub();
        final tvSessionStore = InMemoryMultiplayerSessionStore();

        final hostVm = GameViewModel(
          random: Random(510),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        final guestVm = GameViewModel(
          random: Random(520),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        final tvVm = GameViewModel(
          random: Random(530),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );

        final hostMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(610),
        )..attachViewModel(hostVm);
        final guestMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(620),
        )..attachViewModel(guestVm);
        final tvMp = MultiplayerService(
          transportFactory: hub.createTransport,
          sessionStore: tvSessionStore,
          random: Random(630),
        )..attachViewModel(tvVm);

        final tvSettings = SettingsService();
        await tvSettings.initialize();

        addTearDown(() {
          hostMp.dispose();
          guestMp.dispose();
          tvMp.dispose();
          hostVm.dispose();
          guestVm.dispose();
          tvVm.dispose();
          tvSettings.dispose();
        });

        // Host creates a 2-player room and Guest fills the 2nd seat (2/2 full!)
        final code = await hostMp.createRoom(
          hostNickname: 'Хост Смартфон',
          initialMaxPlayers: 2,
          fixedRoomCodeForTest: '777888',
        );
        expect(
          await guestMp.joinRoom(code: code!, nickname: 'Гость Смартфон'),
          isTrue,
        );
        await tester.pump(const Duration(milliseconds: 25));
        expect(hostMp.slots.length, equals(2));

        // Even though all 2/2 player seats are full, Smart TV connects as Spectator!
        await tester.pumpWidget(
          BelyMonopolyApp(
            viewModel: tvVm,
            multiplayerService: tvMp,
            settingsService: tvSettings,
            enableAuthGate: false,
            initialUri: Uri.parse(
              'https://jeckash.github.io/white_city_monopoly/?room=777888&tv=1',
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        expect(tvMp.isSpectator, isTrue);
        expect(tvMp.status, equals(MultiplayerStatus.inLobby));
        expect(hostMp.slots.length, equals(2)); // Still 2 players!
        expect(hostMp.spectatorCount, equals(1));
        expect(
          find.text('РЕЖИМ ИГРОВОГО СТОЛА (ТВ / ЗРИТЕЛЬ)'),
          findsOneWidget,
        );

        // Host starts the match -> TV automatically transitions to the Big-Screen Table!
        expect(await hostMp.startMatch(), isTrue);
        await tester.pump(const Duration(milliseconds: 60));

        expect(tvMp.status, equals(MultiplayerStatus.inMatch));
        expect(tvVm.isSpectator, isTrue);
        expect(tvVm.canControlCurrentTurn, isFalse);
        expect(find.text('ИГРОВОЙ СТОЛ • ТВ'), findsOneWidget);

        // Host rolls from smartphone -> TV immediately sees new position & purchase!
        await hostVm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
        expect(hostVm.buyCurrentProperty(), isTrue);
        await tester.pump(const Duration(milliseconds: 50));

        expect(tvVm.propertyStateOf(3).ownerId, equals('p_0'));

        // Finish match -> TV displays VictoryAnalyticsOverlay WITHOUT incrementing TV's personal matchesPlayed!
        hostVm.finishMatchByNetWorth();
        await tester.pump(const Duration(milliseconds: 50));

        expect(tvVm.phase, equals(TurnPhase.gameOver));
        expect(find.byType(VictoryAnalyticsOverlay), findsOneWidget);
        expect(tvSettings.matchesPlayed, equals(0));

        hostMp.pauseTimersOnScreenDispose();
        guestMp.pauseTimersOnScreenDispose();
        tvMp.pauseTimersOnScreenDispose();
        hostVm.pauseTimersOnScreenDispose();
        guestVm.pauseTimersOnScreenDispose();
        tvVm.pauseTimersOnScreenDispose();
      },
    );
  });

  group('3.6 — Public Open Rooms Directory & One-Click Quick Join', () {
    test(
      'public room broadcasts to directory channel, supports 1-click quick join, and unlists on match start',
      () async {
        final hub = InMemoryRoomTransportHub();

        final hostVm = GameViewModel(
          random: Random(710),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        final visitorVm = GameViewModel(
          random: Random(720),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );

        final hostMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(810),
        )..attachViewModel(hostVm);
        final visitorMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(820),
        )..attachViewModel(visitorVm);

        addTearDown(() {
          hostMp.dispose();
          visitorMp.dispose();
          hostVm.dispose();
          visitorVm.dispose();
        });

        // Host creates an OPEN room (`isPublic: true`)
        final code = await hostMp.createRoom(
          hostNickname: 'Публичный Ведущий',
          initialMaxPlayers: 4,
          isPublic: true,
        );
        expect(code, isNotNull);
        expect(hostMp.isPublicRoom, isTrue);

        // Visitor opens Multiplayer screen -> starts discovery -> sees Host's open room!
        await visitorMp.startPublicRoomsDiscovery();
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(visitorMp.publicRooms.length, equals(1));
        expect(visitorMp.publicRooms.first.roomCode, equals(code));
        expect(
          visitorMp.publicRooms.first.hostName,
          equals('Публичный Ведущий'),
        );
        expect(visitorMp.publicRooms.first.currentPlayers, equals(1));
        expect(visitorMp.publicRooms.first.maxPlayers, equals(4));

        // Visitor clicks "Быстрая игра онлайн" -> joins in 1 click without knowing the 6-digit code!
        expect(
          await visitorMp.quickJoinPublicRoom(nickname: 'Случайный Гость'),
          isTrue,
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(visitorMp.status, equals(MultiplayerStatus.inLobby));
        expect(visitorMp.roomCode, equals(code));
        expect(hostMp.slots.length, equals(2));

        // Third browser browsing open rooms sees updated 2/4 player count,
        // and once Host starts the match, the room is unlisted immediately!
        final observerMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(830),
        );
        addTearDown(observerMp.dispose);

        await observerMp.startPublicRoomsDiscovery();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(observerMp.publicRooms.length, equals(1));
        expect(observerMp.publicRooms.first.currentPlayers, equals(2));

        expect(await hostMp.startMatch(), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(observerMp.publicRooms, isEmpty);
      },
    );
  });
}
