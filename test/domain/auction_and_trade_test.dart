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

          // Host proposes buying tile 3 back? No, Host owns tile 3 now; Host offers tile 3 for 80 млн,
          // Guest sends a counter-offer (tile 3 for 50 млн), and Host accepts!
          const secondTrade = TradeOffer(
            proposerId: 'p_0',
            recipientId: 'p_1',
            offeredTileIndices: <int>[3],
            requestedCash: 80,
          );
          expect(hostVm.proposeTrade(secondTrade), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));

          expect(guestVm.canRespondToActiveTrade, isTrue);
          const guestCounter = TradeOffer(
            proposerId: 'p_1',
            recipientId: 'p_0',
            offeredCash: 50,
            requestedTileIndices: <int>[3],
          );
          expect(guestVm.counterActiveTrade(guestCounter), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));

          expect(hostVm.phase, equals(TurnPhase.awaitingTradeResponse));
          expect(hostVm.activeTradeOffer!.proposerId, equals('p_1'));
          expect(hostVm.activeTradeOffer!.recipientId, equals('p_0'));
          expect(hostVm.activeTradeOffer!.counterRound, equals(1));
          expect(hostVm.canRespondToActiveTrade, isTrue);

          expect(hostVm.acceptActiveTrade(), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(hostVm.propertyStateOf(3).ownerId, equals('p_1'));
          expect(guestVm.propertyStateOf(3).ownerId, equals('p_1'));
        },
      );

      test(
        'counter-offers flip proposer/recipient, increment counterRound, and allow AI auto-counter',
        () async {
          final vm = GameViewModel(
            random: Random(88),
            enableAnimations: false,
            enableTurnOrderRollOff: false,
          );
          addTearDown(vm.dispose);

          await vm.startNewGame(const <PlayerConfig>[
            PlayerConfig(
              name: 'Человек',
              isBot: false,
              colorValue: 0xFFE53935,
              token: TokenKind.car,
            ),
            PlayerConfig(
              name: 'ИИ Партнёр',
              isBot: true,
              colorValue: 0xFF1E88E5,
              token: TokenKind.business,
            ),
          ]);

          // Human buys tile 6 (lightBlue, price 100 млн)
          await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 4);
          expect(vm.buyCurrentProperty(), isTrue);
          vm.endTurn();
          await Future<void>.delayed(const Duration(milliseconds: 50));

          // Next human turn: land on tile 12 (utility, 150 млн) and auction it to AI
          await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 4);
          vm.skipBuyingProperty();
          vm.passAuction();
          await Future<void>.delayed(const Duration(milliseconds: 40));
          expect(vm.propertyStateOf(12).ownerId, equals('p_1'));

          // Human offers 120 млн for AI's tile 12 (price 150 млн -> shortfall 30 млн <= 80 млн)
          // AI should respond with a smart counter-offer instead of flatly declining!
          const slightlyLowOffer = TradeOffer(
            proposerId: 'p_0',
            recipientId: 'p_1',
            requestedTileIndices: <int>[12],
            offeredCash: 120,
          );
          expect(vm.proposeTrade(slightlyLowOffer), isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 40));

          expect(vm.phase, equals(TurnPhase.awaitingTradeResponse));
          expect(vm.activeTradeOffer, isNotNull);
          expect(vm.activeTradeOffer!.proposerId, equals('p_1'));
          expect(vm.activeTradeOffer!.recipientId, equals('p_0'));
          expect(vm.activeTradeOffer!.counterRound, equals(1));
          expect(vm.activeTradeOffer!.requestedCash, greaterThan(120));

          // Human accepts AI's counter-offer!
          expect(vm.acceptActiveTrade(), isTrue);
          expect(vm.propertyStateOf(12).ownerId, equals('p_0'));
          expect(vm.phase, equals(TurnPhase.readyToEndTurn));
        },
      );

      test(
        'receiving mortgaged property in trade enforces 10% rule (immediate unmortgage vs 10% fee)',
        () async {
          final vm = GameViewModel(
            random: Random(91),
            enableAnimations: false,
            enableTurnOrderRollOff: false,
          );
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

          // Player A buys tile 6 (price 100 млн -> mortgageValue 50 млн, fee 5 млн, unmortgageCost 55 млн)
          // and mortgages it!
          await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 4);
          expect(vm.buyCurrentProperty(), isTrue);
          expect(vm.mortgageProperty(6), isTrue);
          expect(vm.propertyStateOf(6).isMortgaged, isTrue);
          vm.endTurn();

          // Player B buys tile 5 (price 200 млн -> mortgageValue 100 млн, fee 10 млн, unmortgageCost 110 млн)
          // and mortgages it!
          await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
          expect(vm.buyCurrentProperty(), isTrue);
          expect(vm.mortgageProperty(5), isTrue);
          expect(vm.propertyStateOf(5).isMortgaged, isTrue);

          final cashABefore = vm.players[0].cash;
          final cashBBefore = vm.players[1].cash;

          // Player B proposes swapping mortgaged tile 5 for Player A's mortgaged tile 6
          const swapMortgaged = TradeOffer(
            proposerId: 'p_1',
            recipientId: 'p_0',
            offeredTileIndices: <int>[5],
            requestedTileIndices: <int>[6],
          );
          expect(vm.proposeTrade(swapMortgaged), isTrue);
          expect(vm.acceptActiveTrade(), isTrue);

          // Both mortgaged tiles enter the PendingMortgageTransfer queue!
          expect(vm.phase, equals(TurnPhase.resolvingMortgageTransfer));
          expect(vm.mortgageTransferBatchTotal, equals(2));

          // 1st item: Player A received tile 5 -> chooses to keep mortgaged & pay 10% fee (-10 млн)
          expect(vm.activeMortgageTransfer!.ownerId, equals('p_0'));
          expect(vm.activeMortgageTransfer!.tileIndex, equals(5));
          expect(
            vm.resolvePendingMortgageTransfer(unmortgageNow: false),
            isTrue,
          );
          expect(vm.propertyStateOf(5).isMortgaged, isTrue);
          expect(vm.players[0].cash, equals(cashABefore - 10));

          // 2nd item: Player B received tile 6 -> chooses immediate unmortgage (-55 млн)
          expect(vm.phase, equals(TurnPhase.resolvingMortgageTransfer));
          expect(vm.activeMortgageTransfer!.ownerId, equals('p_1'));
          expect(vm.activeMortgageTransfer!.tileIndex, equals(6));
          expect(
            vm.resolvePendingMortgageTransfer(unmortgageNow: true),
            isTrue,
          );
          expect(vm.propertyStateOf(6).isMortgaged, isFalse);
          expect(vm.players[1].cash, equals(cashBBefore - 55));

          // Queue finished -> returns cleanly to Player B's readyToEndTurn!
          expect(vm.phase, equals(TurnPhase.readyToEndTurn));
        },
      );

      test(
        'creditor inheriting mortgaged property from bankrupt debtor gets 10% mortgage choice before turn advances',
        () async {
          final vm = GameViewModel(
            random: Random(99),
            enableAnimations: false,
            enableTurnOrderRollOff: false,
          );
          addTearDown(vm.dispose);

          await vm.startNewGame(const <PlayerConfig>[
            PlayerConfig(
              name: 'Кредитор',
              isBot: false,
              colorValue: 0xFFE53935,
              token: TokenKind.car,
            ),
            PlayerConfig(
              name: 'Должник',
              isBot: false,
              colorValue: 0xFF1E88E5,
              token: TokenKind.boat,
            ),
            PlayerConfig(
              name: 'Третий участник',
              isBot: false,
              colorValue: 0xFF43A047,
              token: TokenKind.plane,
            ),
          ]);

          // Turn 1 (p_0): roll 5+6=11 -> buy tile 11 (rent 10 млн)
          await vm.rollDiceAndMove(forcedDie1: 5, forcedDie2: 6);
          expect(vm.buyCurrentProperty(), isTrue);
          vm.endTurn();

          // Turn 1 (p_1): roll 2+3=5 -> buy tile 5 (200 млн) and mortgage it (+100 млн -> cash 1400 млн)
          await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 3);
          expect(vm.buyCurrentProperty(), isTrue);
          expect(vm.mortgageProperty(5), isTrue);
          expect(vm.propertyStateOf(5).isMortgaged, isTrue);
          vm.endTurn();

          // Turn 1 (p_2): roll 1+2=3 -> buy tile 3, then sell tile 3 to p_1 for all 1400 млн so p_1 has 0 млн
          await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
          expect(vm.buyCurrentProperty(), isTrue);
          expect(
            vm.proposeTrade(
              const TradeOffer(
                proposerId: 'p_2',
                recipientId: 'p_1',
                offeredTileIndices: <int>[3],
                requestedCash: 1400,
              ),
            ),
            isTrue,
          );
          expect(vm.acceptActiveTrade(), isTrue);
          expect(vm.players[1].cash, equals(0));
          vm.endTurn();

          // Turn 2 (p_0): roll 1+2=3 -> tile 14, buy it and end turn
          await vm.rollDiceAndMove(forcedDie1: 1, forcedDie2: 2);
          expect(vm.buyCurrentProperty(), isTrue);
          vm.endTurn();

          // Turn 2 (p_1): at pos 5 with 0 млн -> roll 2+4=6 -> lands on p_0's tile 11 (rent 10 млн) -> debt!
          await vm.rollDiceAndMove(forcedDie1: 2, forcedDie2: 4);
          expect(vm.phase, equals(TurnPhase.resolvingDebt));
          expect(vm.pendingCreditorId, equals('p_0'));

          final creditorCashBefore = vm.players[0].cash;
          vm.declareBankruptcy();

          // p_1 is bankrupt; p_0 inherited mortgaged tile 5 -> must resolve 10% mortgage rule before turn advances!
          expect(vm.players[1].isBankrupt, isTrue);
          expect(vm.propertyStateOf(5).ownerId, equals('p_0'));
          expect(vm.phase, equals(TurnPhase.resolvingMortgageTransfer));
          expect(vm.activeMortgageTransfer!.ownerId, equals('p_0'));
          expect(vm.activeMortgageTransfer!.tileIndex, equals(5));
          expect(
            vm.activeMortgageTransfer!.source,
            equals(MortgageTransferSource.bankruptcy),
          );

          // Creditor immediately unmortgages tile 5 (-110 млн) -> mortgage cleared & turn advances to p_2!
          expect(
            vm.resolvePendingMortgageTransfer(unmortgageNow: true),
            isTrue,
          );
          expect(vm.propertyStateOf(5).isMortgaged, isFalse);
          expect(vm.players[0].cash, equals(creditorCashBefore - 110));
          expect(vm.phase, equals(TurnPhase.waitingForRoll));
          expect(vm.currentPlayer!.id, equals('p_2'));
        },
      );
    },
  );
}
