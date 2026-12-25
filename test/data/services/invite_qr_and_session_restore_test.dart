import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/data/services/multiplayer_service.dart';
import 'package:white_city_monopoly/data/services/multiplayer_session_store.dart';
import 'package:white_city_monopoly/data/services/room_invite_helper.dart';
import 'package:white_city_monopoly/data/services/room_transport.dart';
import 'package:white_city_monopoly/domain/models/multiplayer_models.dart';
import 'package:white_city_monopoly/main.dart';
import 'package:white_city_monopoly/ui/core/widgets/qr_code_view.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('3.1 — Direct Room Invite Links & QR Code Matrix', () {
    test('extracts 6-digit room code from query or hash and builds clean invite URLs', () {
      expect(
        RoomInviteLinkHelper.extractRoomCodeFromUri(
          Uri.parse('https://jeckash.github.io/white_city_monopoly/?room=482910'),
        ),
        equals('482910'),
      );
      expect(
        RoomInviteLinkHelper.extractRoomCodeFromUri(
          Uri.parse('https://jeckash.github.io/white_city_monopoly/#/?room=123456'),
        ),
        equals('123456'),
      );
      expect(
        RoomInviteLinkHelper.extractRoomCodeFromUri(
          Uri.parse('https://jeckash.github.io/white_city_monopoly/?room=12ab'),
        ),
        isNull,
      );

      final inviteUrl = RoomInviteLinkHelper.buildInviteUrl(
        '482910',
        currentUri: Uri.parse(
          'https://jeckash.github.io/white_city_monopoly/',
        ),
      );
      expect(
        inviteUrl,
        equals('https://jeckash.github.io/white_city_monopoly/?room=482910'),
      );
    });

    test('QrCodeMatrix encodes invite URL with valid ISO/IEC 18004 finder and timing patterns', () {
      const url = 'https://jeckash.github.io/white_city_monopoly/?room=482910';
      final matrix = QrCodeMatrix.encode(url);

      // 58-byte URL fits in QR Version 4-L (33x33 modules)
      expect(matrix.version, equals(4));
      expect(matrix.size, equals(33));

      // Verify 7x7 finder corners (outer ring dark, inner 3x3 center dark, white separator at index 7)
      expect(matrix.isDark(0, 0), isTrue);
      expect(matrix.isDark(3, 3), isTrue);
      expect(matrix.isDark(1, 1), isFalse);
      expect(matrix.isDark(7, 0), isFalse);
      expect(matrix.isDark(0, 7), isFalse);

      // Top-right and bottom-left finder centers
      expect(matrix.isDark(3, matrix.size - 4), isTrue);
      expect(matrix.isDark(matrix.size - 4, 3), isTrue);

      // Always-dark module at (4 * version + 9, 8)
      expect(matrix.isDark(4 * matrix.version + 9, 8), isTrue);

      // Alternating timing pattern along row 6
      expect(matrix.isDark(6, 8), isTrue);
      expect(matrix.isDark(6, 9), isFalse);
      expect(matrix.isDark(6, 10), isTrue);
    });

    testWidgets(
      'opening app with ?room=123456 auto-joins host room and displays Share Link & QR dialog',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final hub = InMemoryRoomTransportHub();
        final hostVm = GameViewModel(
          random: Random(101),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        final hostMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(201),
        )..attachViewModel(hostVm);

        final guestVm = GameViewModel(
          random: Random(102),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        final guestMp = MultiplayerService(
          transportFactory: hub.createTransport,
          random: Random(202),
        )..attachViewModel(guestVm);

        addTearDown(() {
          hostMp.dispose();
          guestMp.dispose();
          hostVm.dispose();
          guestVm.dispose();
        });

        final code = await hostMp.createRoom(
          hostNickname: 'Ведущий Белого',
          fixedRoomCodeForTest: '482910',
        );
        expect(code, equals('482910'));

        // Guest launches BelyMonopolyApp directly via ?room=482910 deep link!
        await tester.pumpWidget(
          BelyMonopolyApp(
            viewModel: guestVm,
            multiplayerService: guestMp,
            enableAuthGate: false,
            initialUri: Uri.parse(
              'https://jeckash.github.io/white_city_monopoly/?room=482910',
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        // Guest automatically entered the room without typing digits!
        expect(guestMp.status, equals(MultiplayerStatus.inLobby));
        expect(guestMp.roomCode, equals('482910'));
        expect(hostMp.slots.length, equals(2));
        expect(find.text('Поделиться ссылкой'), findsOneWidget);
        expect(find.text('QR-код'), findsOneWidget);

        // Tap QR-код button -> scannable QR dialog opens (use pump instead of pumpAndSettle because Guest lobby has an active waiting spinner)
        await tester.tap(find.text('QR-код'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('QR-код приглашения'), findsOneWidget);
        expect(find.byType(QrCodeView), findsOneWidget);

        hostMp.pauseTimersOnScreenDispose();
      },
    );
  });

  group('3.2 — Multiplayer Session Recovery via sessionStorage on Tab Refresh (F5)', () {
    test(
      'Guest and Host seamlessly recover peerId, slot, role, and match state within 60s window',
      () async {
        var now = DateTime(2026, 12, 18, 12, 0, 0);
        final hub = InMemoryRoomTransportHub();
        final hostSessionStore = InMemoryMultiplayerSessionStore();
        final guestSessionStore = InMemoryMultiplayerSessionStore();

        var hostVm = GameViewModel(
          random: Random(310),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        var guestVm = GameViewModel(
          random: Random(320),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );

        var hostMp = MultiplayerService(
          transportFactory: hub.createTransport,
          sessionStore: hostSessionStore,
          clock: () => now,
          random: Random(410),
        )..attachViewModel(hostVm);

        var guestMp = MultiplayerService(
          transportFactory: hub.createTransport,
          sessionStore: guestSessionStore,
          clock: () => now,
          random: Random(420),
        )..attachViewModel(guestVm);

        final code = await hostMp.createRoom(hostNickname: 'Хост');
        final originalHostPeerId = hostMp.peerId;
        final originalGuestPeerId = guestMp.peerId;

        expect(
          await guestMp.joinRoom(code: code!, nickname: 'Гость'),
          isTrue,
        );
        await Future<void>.delayed(const Duration(milliseconds: 25));

        expect(await hostMp.startMatch(), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 30));

        // Host rolls and buys tile 3 (60 млн), then ends turn -> now it's Guest's turn ('p_1')!
        await hostVm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
        expect(hostVm.buyCurrentProperty(), isTrue);
        hostVm.endTurn();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(guestVm.currentPlayer!.id, equals('p_1'));

        // --- SIMULATE GUEST ACCIDENTAL F5 TAB REFRESH AFTER 12 SECONDS ---
        now = now.add(const Duration(seconds: 12));
        guestMp.dispose();
        guestVm.dispose();

        guestVm = GameViewModel(
          random: Random(321),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        guestMp = MultiplayerService(
          transportFactory: hub.createTransport,
          sessionStore: guestSessionStore,
          clock: () => now,
          random: Random(999), // different seed, yet peerId must restore from sessionStore!
        )..attachViewModel(guestVm);

        expect(await guestMp.tryRestoreSession(), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(guestMp.peerId, equals(originalGuestPeerId));
        expect(guestMp.status, equals(MultiplayerStatus.inMatch));
        expect(guestVm.isMultiplayer, isTrue);
        expect(guestVm.localPlayerId, equals('p_1'));
        expect(guestVm.propertyStateOf(3).ownerId, equals('p_0'));
        expect(guestVm.canControlCurrentTurn, isTrue);

        // Restored Guest rolls remotely on Host (Host rolls authoritative dice for Guest)!
        await guestVm.rollDiceAndMove();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        final guestLandedTile = hostVm.players[1].position;
        expect(guestLandedTile, greaterThan(0));
        expect(guestVm.players[1].position, equals(guestLandedTile));

        if (guestVm.phase == TurnPhase.awaitingBuyDecision) {
          expect(guestVm.buyCurrentProperty(), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 40));
          expect(hostVm.propertyStateOf(guestLandedTile).ownerId, equals('p_1'));
        } else if (guestVm.phase == TurnPhase.showingEventCard) {
          await guestVm.resolveActiveEventCard();
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
        // If Guest rolled doubles, roll once more or verify state before Host refresh
        final guestPosBeforeHostRefresh = hostVm.players[1].position;

        // --- SIMULATE HOST ACCIDENTAL F5 TAB REFRESH AFTER 8 MORE SECONDS ---
        now = now.add(const Duration(seconds: 8));
        hostMp.dispose();
        hostVm.dispose();

        hostVm = GameViewModel(
          random: Random(311),
          enableAnimations: false,
          enableTurnOrderRollOff: false,
        );
        hostMp = MultiplayerService(
          transportFactory: hub.createTransport,
          sessionStore: hostSessionStore,
          clock: () => now,
          random: Random(888),
        )..attachViewModel(hostVm);

        expect(await hostMp.tryRestoreSession(), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(hostMp.peerId, equals(originalHostPeerId));
        expect(hostMp.isHost, isTrue);
        expect(hostMp.status, equals(MultiplayerStatus.inMatch));
        expect(hostVm.isMultiplayerHost, isTrue);
        expect(hostVm.propertyStateOf(3).ownerId, equals('p_0'));
        expect(hostVm.players[1].position, equals(guestPosBeforeHostRefresh));

        // Finish Guest's turn (handle extra roll if Guest had rolled doubles) -> restored Host receives turn!
        for (var guard = 0;
            guard < 4 && hostVm.currentPlayer!.id == 'p_1';
            guard++) {
          if (guestVm.phase == TurnPhase.waitingForRoll) {
            await guestVm.rollDiceAndMove();
            await Future<void>.delayed(const Duration(milliseconds: 35));
          } else if (guestVm.phase == TurnPhase.awaitingBuyDecision) {
            guestVm.buyCurrentProperty();
            await Future<void>.delayed(const Duration(milliseconds: 35));
          } else if (guestVm.phase == TurnPhase.showingEventCard) {
            await guestVm.resolveActiveEventCard();
            await Future<void>.delayed(const Duration(milliseconds: 35));
          } else if (guestVm.phase == TurnPhase.readyToEndTurn) {
            guestVm.endTurn();
            await Future<void>.delayed(const Duration(milliseconds: 35));
          }
        }
        expect(hostVm.currentPlayer!.id, equals('p_0'));
        expect(hostVm.canControlCurrentTurn, isTrue);

        // Explicit leaveRoom clears sessionStorage; stale (> 65s) sessions also expire
        await guestMp.leaveRoom();
        expect(guestSessionStore.load(), isNull);

        now = now.add(const Duration(seconds: 120));
        hostMp.dispose();
        hostVm.dispose();

        final expiredHostVm = GameViewModel(enableAnimations: false);
        final expiredHostMp = MultiplayerService(
          transportFactory: hub.createTransport,
          sessionStore: hostSessionStore,
          clock: () => now,
        )..attachViewModel(expiredHostVm);

        expect(await expiredHostMp.tryRestoreSession(), isFalse);
        expect(hostSessionStore.load(), isNull);

        expiredHostMp.dispose();
        expiredHostVm.dispose();
        guestMp.dispose();
        guestVm.dispose();
      },
    );
  });
}
