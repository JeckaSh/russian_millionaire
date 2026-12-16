import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/data/services/multiplayer_service.dart';
import 'package:white_city_monopoly/data/services/room_transport.dart';
import 'package:white_city_monopoly/domain/models/board_tile.dart';
import 'package:white_city_monopoly/domain/models/player.dart';
import 'package:white_city_monopoly/domain/models/trade_and_auction_models.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group(
    'Nintendo Switch Monopoly Mechanics — Auctions, Trading & City Pool',
    () {
      test('declining purchase opens live auction, supports bidding increments, and awards monopoly bonus', () async {
        final vm = GameViewModel(random: Random(12), enableAnimations: false, enableTurnOrderRollOff: false);
        addTearDown(vm.dispose);

        await vm.startNewGame(const <PlayerConfig>[
          PlayerConfig(
            name: 'Игрок А',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Игрок Б',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.boat,
          ),
        ]);

        // Player A buys tile 1 directly (60 млн)
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
        expect(vm.buyCurrentProperty(), isTrue);
        vm.endTurn();

        // Player B lands on tile 3 (list price 60 млн) and declines -> opens Auction!
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
        expect(vm.phase, equals(TurnPhase.awaitingBuyDecision));
        vm.skipBuyingProperty();

        expect(vm.phase, equals(TurnPhase.auction));
        expect(vm.auctionState, isNotNull);
        expect(vm.auctionState!.tileIndex, equals(3));
        expect(vm.latestBanner?.tag, equals('АУКЦИОН!'));

        // Turn order starts with Player B ('p_1'), who passes
        expect(vm.activeAuctionBidder!.id, equals('p_1'));
        expect(vm.passAuction(), isTrue);

        // Player A ('p_0') bids +50 млн and immediately wins since B already passed!
        expect(vm.activeAuctionBidder!.id, equals('p_0'));
        expect(vm.placeAuctionBid(increment: 50), isTrue);

        expect(vm.phase, equals(TurnPhase.readyToEndTurn));
        expect(vm.propertyStateOf(3).ownerId, equals('p_0'));
        expect(vm.players[0].cash, equals(1500 - 60 - 50));
        expect(vm.ownsFullDistrict('p_0', DistrictGroup.brown), isTrue);
        expect(vm.calculateRent(3), equals(8)); // doubled monopoly rent
        expect(vm.latestBanner?.tag, equals('МОНОПОЛИЯ!'));
      });

      test('AI opponent bids strategically in live auctions', () async {
        final vm = GameViewModel(random: Random(21), enableAnimations: false, enableTurnOrderRollOff: false);
        addTearDown(vm.dispose);

        await vm.startNewGame(const <PlayerConfig>[
          PlayerConfig(
            name: 'Человек',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'ИИ Девелопер',
            isBot: true,
            colorValue: 0xFF1E88E5,
            token: TokenKind.business,
          ),
        ]);

        // Human lands on tile 5 (Автостанция «Белый», 200 млн) and sends it to auction
        await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
        vm.skipBuyingProperty();
        expect(vm.phase, equals(TurnPhase.auction));

        // Human passes -> AI bids and wins the transport hub at a bargain!
        expect(vm.passAuction(), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(vm.phase, equals(TurnPhase.readyToEndTurn));
        expect(vm.propertyStateOf(5).ownerId, equals('p_1'));
        expect(vm.players[1].cash, lessThan(1500));
      });

      test('player-to-player trading exchanges properties + cash and forbids trading improved districts', () async {
        final vm = GameViewModel(random: Random(31), enableAnimations: false, enableTurnOrderRollOff: false);
        addTearDown(vm.dispose);

        await vm.startNewGame(const <PlayerConfig>[
          PlayerConfig(
            name: 'Инвестор А',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'Инвестор Б',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.gadget,
          ),
        ]);

        // A buys tile 1 (brown, 60 млн)
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
        expect(vm.buyCurrentProperty(), isTrue);
        vm.endTurn();

        // B buys tile 3 (brown, 60 млн)
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
        expect(vm.buyCurrentProperty(), isTrue);
        vm.endTurn();

        // A buys tile 6 (lightBlue, 100 млн)
        await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
        expect(vm.buyCurrentProperty(), isTrue);
        expect(vm.phase, equals(TurnPhase.readyToEndTurn));

        // A proposes trading tile 6 to B in exchange for tile 3 + 20 млн
        const offer = TradeOffer(
          proposerId: 'p_0',
          recipientId: 'p_1',
          offeredTileIndices: <int>[6],
          requestedTileIndices: <int>[3],
          offeredCash: 0,
          requestedCash: 20,
        );
        expect(vm.isTradeOfferValid(offer), isTrue);
        expect(vm.proposeTrade(offer), isTrue);
        expect(vm.phase, equals(TurnPhase.awaitingTradeResponse));

        // B accepts trade -> A now owns full brown district (tiles 1 & 3)!
        expect(vm.acceptActiveTrade(), isTrue);
        expect(vm.phase, equals(TurnPhase.readyToEndTurn));
        expect(vm.propertyStateOf(3).ownerId, equals('p_0'));
        expect(vm.propertyStateOf(6).ownerId, equals('p_1'));
        expect(vm.ownsFullDistrict('p_0', DistrictGroup.brown), isTrue);

        // A builds 1 branch on tile 1 -> brown district tiles can no longer be traded!
        expect(vm.buildStructure(1), isTrue);
        expect(
          vm.tradablePropertiesOf('p_0').map((t) => t.index),
          isNot(contains(1)),
        );
        expect(
          vm.tradablePropertiesOf('p_0').map((t) => t.index),
          isNot(contains(3)),
        );
      });

      test('AI trade evaluator declines unfair monopoly giveaways and accepts fair deals', () async {
        final vm = GameViewModel(random: Random(44), enableAnimations: false, enableTurnOrderRollOff: false);
        addTearDown(vm.dispose);

        await vm.startNewGame(const <PlayerConfig>[
          PlayerConfig(
            name: 'Человек',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.car,
          ),
          PlayerConfig(
            name: 'ИИ Стратег',
            isBot: true,
            colorValue: 0xFF1E88E5,
            token: TokenKind.business,
          ),
        ]);

        // Human buys tile 1 (brown)
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
        expect(vm.buyCurrentProperty(), isTrue);
        vm.endTurn();

        // Wait for AI turn to finish
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(vm.currentPlayer!.id, equals('p_0'));

        // Give AI tile 3 via auction: Human lands on tile 3 and passes auction so AI buys it
        await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 0);
        vm.skipBuyingProperty();
        vm.passAuction();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(vm.propertyStateOf(3).ownerId, equals('p_1'));

        // Lopsided offer: Human offers only 20 млн for tile 3 (which gives Human a monopoly!)
        const unfairOffer = TradeOffer(
          proposerId: 'p_0',
          recipientId: 'p_1',
          requestedTileIndices: <int>[3],
          offeredCash: 20,
        );
        expect(vm.evaluateTradeForBot('p_1', unfairOffer).accepted, isFalse);

        // Generous offer: Human offers 220 млн for tile 3 (60 млн face value + monopoly premium covered)
        const generousOffer = TradeOffer(
          proposerId: 'p_0',
          recipientId: 'p_1',
          requestedTileIndices: <int>[3],
          offeredCash: 220,
        );
        expect(
          vm.evaluateTradeForBot('p_1', generousOffer).accepted,
          isTrue,
        );
        expect(vm.proposeTrade(generousOffer), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(vm.propertyStateOf(3).ownerId, equals('p_0'));
        expect(vm.ownsFullDistrict('p_0', DistrictGroup.brown), isTrue);
      });

      test('city building pool tracks 32 branches and 12 business centers and frees 4 branches on upgrade', () async {
        final vm = GameViewModel(random: Random(51), enableAnimations: false, enableTurnOrderRollOff: false);
        addTearDown(vm.dispose);

        await vm.startNewGame(const <PlayerConfig>[
          PlayerConfig(
            name: 'Застройщик',
            isBot: false,
            colorValue: 0xFFE53935,
            token: TokenKind.business,
          ),
          PlayerConfig(
            name: 'Соперник',
            isBot: false,
            colorValue: 0xFF1E88E5,
            token: TokenKind.car,
          ),
        ]);

        expect(vm.availableCityBranches, equals(32));
        expect(vm.availableCityCenters, equals(12));

        // Acquire brown district (tiles 1 & 3)
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 0);
        vm.buyCurrentProperty();
        vm.endTurn();
        // Соперник lands on tile 3 (1 + 2) and sends it to auction
        await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
        expect(vm.phase, equals(TurnPhase.awaitingBuyDecision));
        vm.skipBuyingProperty();
        expect(vm.passAuction(), isTrue); // Соперник passes
        expect(vm.placeAuctionBid(increment: 50), isTrue); // Застройщик wins
        expect(vm.propertyStateOf(3).ownerId, equals('p_0'));
        vm.endTurn();
        expect(vm.currentPlayer!.id, equals('p_0'));

        // Now it is Застройщик's turn: build 4 branches on each of tile 1 and tile 3 (8 total)
        for (var level = 0; level < 4; level++) {
          expect(vm.buildStructure(1), isTrue);
          expect(vm.buildStructure(3), isTrue);
        }
        expect(vm.usedCityBranches, equals(8));
        expect(vm.availableCityBranches, equals(24));
        expect(vm.usedCityCenters, equals(0));

        // Upgrade tile 1 to Business Center (level 5) -> frees 4 branches and uses 1 Business Center!
        expect(vm.buildStructure(1), isTrue);
        expect(vm.propertyStateOf(1).level, equals(5));
        expect(vm.usedCityBranches, equals(4));
        expect(vm.availableCityBranches, equals(28));
        expect(vm.usedCityCenters, equals(1));
        expect(vm.availableCityCenters, equals(11));
      });

      test(
        'online multiplayer syncs auctions and trades between Host and Guest',
        () async {
          final hub = InMemoryRoomTransportHub();
          final hostVm = GameViewModel(
            random: Random(71),
            enableAnimations: false, enableTurnOrderRollOff: false,
          );
          final guestVm = GameViewModel(
            random: Random(72),
            enableAnimations: false, enableTurnOrderRollOff: false,
          );

          final hostMp = MultiplayerService(
            transportFactory: hub.createTransport,
            random: Random(701),
          )..attachViewModel(hostVm);
          final guestMp = MultiplayerService(
            transportFactory: hub.createTransport,
            random: Random(702),
          )..attachViewModel(guestVm);

          addTearDown(() {
            hostMp.dispose();
            guestMp.dispose();
            hostVm.dispose();
            guestVm.dispose();
          });

          final code = await hostMp.createRoom(hostNickname: 'Хост');
          expect(
            await guestMp.joinRoom(code: code!, nickname: 'Гость'),
            isTrue,
          );
          await Future<void>.delayed(const Duration(milliseconds: 20));
          expect(await hostMp.startMatch(), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));

          // Host lands on tile 3 and puts it up for auction
          await hostVm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
          hostVm.skipBuyingProperty();
          await Future<void>.delayed(const Duration(milliseconds: 30));

          expect(guestVm.phase, equals(TurnPhase.auction));
          expect(hostVm.canControlAuctionTurn, isTrue);
          expect(guestVm.canControlAuctionTurn, isFalse);

          // Host bids 20 млн -> Guest's turn to bid!
          expect(hostVm.placeAuctionBid(increment: 20), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(guestVm.canControlAuctionTurn, isTrue);

          // Guest bids +50 млн (to 70 млн) remotely, then Host passes -> Guest wins tile 3!
          expect(guestVm.placeAuctionBid(increment: 50), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(hostVm.auctionState!.currentBid, equals(70));
          expect(hostVm.passAuction(), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));

          expect(hostVm.propertyStateOf(3).ownerId, equals('p_1'));
          expect(guestVm.propertyStateOf(3).ownerId, equals('p_1'));

          // Host proposes buying tile 3 from Guest for 100 млн; Guest accepts remotely!
          const trade = TradeOffer(
            proposerId: 'p_0',
            recipientId: 'p_1',
            requestedTileIndices: <int>[3],
            offeredCash: 100,
          );
          expect(hostVm.proposeTrade(trade), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));

          expect(guestVm.phase, equals(TurnPhase.awaitingTradeResponse));
          expect(guestVm.canRespondToActiveTrade, isTrue);
          expect(guestVm.acceptActiveTrade(), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));

          expect(hostVm.propertyStateOf(3).ownerId, equals('p_0'));
          expect(guestVm.propertyStateOf(3).ownerId, equals('p_0'));
        },
      );
    },
  );
}
