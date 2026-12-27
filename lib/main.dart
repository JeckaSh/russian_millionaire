import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/services/custom_board_service.dart';
import 'data/services/local_auth_database.dart';
import 'data/services/multiplayer_service.dart';
import 'data/services/pwa_install_service.dart';
import 'data/services/room_invite_helper.dart';
import 'data/services/settings_service.dart';
import 'data/services/web_platform_bridge.dart';
import 'domain/models/multiplayer_models.dart';
import 'domain/models/player.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/auth/views/auth_screen.dart';
import 'ui/features/game/view_models/game_view_model.dart';
import 'ui/features/game/views/game_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.bgDark,
    ),
  );
  runApp(const BelyMonopolyApp());
}

typedef RussianMillionaireApp = BelyMonopolyApp;

class BelyMonopolyApp extends StatefulWidget {
  const BelyMonopolyApp({
    super.key,
    this.viewModel,
    this.pwaInstallService,
    this.settingsService,
    this.multiplayerService,
    this.customBoardService,
    this.authDatabase,
    this.enableAuthGate = true,
    this.initialUri,
  });

  final GameViewModel? viewModel;
  final PwaInstallService? pwaInstallService;
  final SettingsService? settingsService;
  final MultiplayerService? multiplayerService;
  final CustomBoardService? customBoardService;
  final LocalAuthDatabase? authDatabase;
  final bool enableAuthGate;
  final Uri? initialUri;

  @override
  State<BelyMonopolyApp> createState() => _BelyMonopolyAppState();
}

class _BelyMonopolyAppState extends State<BelyMonopolyApp> {
  late final GameViewModel _viewModel;
  late final PwaInstallService _pwaService;
  late final SettingsService _settingsService;
  late final MultiplayerService _multiplayerService;
  late final CustomBoardService _customBoardService;
  late final LocalAuthDatabase _authDatabase;
  late final bool _ownsViewModel;
  late final bool _ownsSettings;
  late final bool _ownsMultiplayer;
  late final bool _ownsCustomBoards;
  late final bool _ownsAuthDatabase;
  String? _initialInviteRoomCode;
  bool _initialInviteAsSpectator = false;
  int _lastRecordedStatsToken = 0;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _ownsSettings = widget.settingsService == null;
    _ownsMultiplayer = widget.multiplayerService == null;
    _ownsCustomBoards = widget.customBoardService == null;
    _ownsAuthDatabase = widget.authDatabase == null;

    _viewModel = widget.viewModel ?? GameViewModel();
    _pwaService = widget.pwaInstallService ?? PwaInstallService();
    _settingsService = widget.settingsService ?? SettingsService();
    _multiplayerService = widget.multiplayerService ?? MultiplayerService();
    _customBoardService = widget.customBoardService ?? CustomBoardService();
    _authDatabase = widget.authDatabase ?? LocalAuthDatabase();

    _multiplayerService.attachViewModel(_viewModel);
    _lastRecordedStatsToken = _viewModel.completedMatchStatsToken;
    _settingsService.addListener(_syncLobbyNickname);
    _viewModel.addListener(_handleViewModelMatchCompletion);

    final launchUri = widget.initialUri ?? webPlatformBridge.currentBrowserUri;
    _initialInviteRoomCode = RoomInviteLinkHelper.extractRoomCodeFromUri(
      launchUri,
    );
    _initialInviteAsSpectator = RoomInviteLinkHelper.isSpectatorInviteUri(
      launchUri,
    );

    _bootstrapApp();
  }

  Future<void> _bootstrapApp() async {
    await _authDatabase.initialize();
    final currentUser = _authDatabase.currentUser;
    await Future.wait<void>(<Future<void>>[
      _viewModel.initialize(),
      _settingsService.initialize(userId: currentUser?.id),
      _customBoardService.initialize(userId: currentUser?.id),
    ]);
    if (!mounted) return;
    if (currentUser != null &&
        _settingsService.nickname != currentUser.nickname) {
      await _settingsService.setNickname(currentUser.nickname);
    }

    // 1. Attempt seamless session recovery from sessionStorage (< 65s after F5 / swipe refresh)
    if (_multiplayerService.status == MultiplayerStatus.idle &&
        _viewModel.phase == TurnPhase.setup) {
      final restored = await _multiplayerService.tryRestoreSession(
        fallbackNickname: _settingsService.nickname,
      );
      if (restored) {
        webPlatformBridge.clearRoomQueryParamFromUrl();
        return;
      }
    }

    // 2. Otherwise auto-join room if opened via direct invite URL (?room=123456 or ?room=123456&tv=1)
    final inviteCode = _initialInviteRoomCode;
    if (inviteCode != null &&
        _multiplayerService.status == MultiplayerStatus.idle &&
        _viewModel.phase == TurnPhase.setup) {
      webPlatformBridge.clearRoomQueryParamFromUrl();
      if (_initialInviteAsSpectator) {
        await _multiplayerService.joinAsSpectator(code: inviteCode);
      } else {
        final joined = await _multiplayerService.joinRoom(
          code: inviteCode,
          nickname: _settingsService.nickname,
        );
        if (joined && _settingsService.preferredToken != TokenKind.car) {
          _multiplayerService.updateMyToken(_settingsService.preferredToken);
        }
      }
    }
  }

  void _syncLobbyNickname() {
    _multiplayerService.updateMyNickname(_settingsService.nickname);
    _authDatabase.updateCurrentNickname(_settingsService.nickname);
  }

  void _handleViewModelMatchCompletion() {
    final token = _viewModel.completedMatchStatsToken;
    if (token == _lastRecordedStatsToken ||
        _viewModel.phase != TurnPhase.gameOver) {
      return;
    }
    _lastRecordedStatsToken = token;
    if (_viewModel.isSpectator) return;

    Player? profilePlayer;
    if (_viewModel.isMultiplayer) {
      profilePlayer = _viewModel.localPlayer;
    } else {
      final humans = _viewModel.players.where((p) => !p.isBot).toList();
      if (humans.isEmpty) return;
      profilePlayer = humans.firstWhere(
        (p) => p.name == _settingsService.nickname,
        orElse: () => humans.first,
      );
    }
    if (profilePlayer == null) return;

    final didWin = _viewModel.winner?.id == profilePlayer.id;
    final finalWorth = profilePlayer.isBankrupt
        ? 0
        : _viewModel.calculateNetWorth(profilePlayer.id);
    _settingsService.recordCompletedMatch(
      didWin: didWin,
      finalNetWorth: finalWorth,
    );
  }

  @override
  void dispose() {
    _viewModel.removeListener(_handleViewModelMatchCompletion);
    _settingsService.removeListener(_syncLobbyNickname);
    if (_ownsMultiplayer) {
      _multiplayerService.dispose();
    }
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
    if (_ownsSettings) {
      _settingsService.dispose();
    }
    if (_ownsCustomBoards) {
      _customBoardService.dispose();
    }
    if (_ownsAuthDatabase) {
      _authDatabase.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gameScreen = GameScreen(
      viewModel: _viewModel,
      pwaService: _pwaService,
      settingsService: _settingsService,
      multiplayerService: _multiplayerService,
      customBoardService: _customBoardService,
      authDatabase: _authDatabase,
      initialInviteRoomCode: _initialInviteRoomCode,
    );

    return MaterialApp(
      title: 'Русский Миллионер',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(),
      home: widget.enableAuthGate
          ? ListenableBuilder(
              listenable: _authDatabase,
              builder: (context, _) {
                if (!_authDatabase.isInitialized) {
                  return Scaffold(
                    body: Container(
                      decoration: AppTheme.screenBackdropDecoration,
                      child: const Center(
                        child: CircularProgressIndicator(color: AppTheme.gold),
                      ),
                    ),
                  );
                }
                if (!_authDatabase.isAuthenticated) {
                  return AuthScreen(
                    authDatabase: _authDatabase,
                    onAuthenticated: (user) async {
                      await _settingsService.setActiveUserId(
                        user.id,
                        fallbackNickname: user.nickname,
                      );
                      await _customBoardService.setActiveUserId(user.id);
                      await _settingsService.setNickname(user.nickname);
                    },
                  );
                }
                return gameScreen;
              },
            )
          : gameScreen,
    );
  }
}
