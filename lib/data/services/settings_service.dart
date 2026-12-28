import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/player.dart';

class SettingsService extends ChangeNotifier {
  static const String _nicknameKey = 'bely_monopoly_player_nickname_v1';
  static const String _tokenKey = 'bely_monopoly_preferred_token_v1';
  static const String _matchesPlayedKey = 'bely_monopoly_stats_matches_v1';
  static const String _matchesWonKey = 'bely_monopoly_stats_wins_v1';
  static const String _highestNetWorthKey = 'bely_monopoly_stats_best_worth_v1';
  static const String _cinematicCameraKey =
      'bely_monopoly_cinematic_camera_v1';
  static const String _tabletop25DKey = 'russian_millionaire_tabletop_25d_v1';
  static const String _soundEnabledKey = 'russian_millionaire_sound_v1';
  static const String _hintsEnabledKey = 'russian_millionaire_hints_v1';
  static const String defaultNickname = 'Игрок';

  String? _activeUserId;
  String? get activeUserId => _activeUserId;

  String _nickname = defaultNickname;
  String get nickname => _nickname;

  TokenKind _preferredToken = TokenKind.car;
  TokenKind get preferredToken => _preferredToken;

  int _matchesPlayed = 0;
  int get matchesPlayed => _matchesPlayed;

  int _matchesWon = 0;
  int get matchesWon => _matchesWon;

  int _highestNetWorth = 0;
  int get highestNetWorth => _highestNetWorth;

  bool _cinematicCameraEnabled = true;
  bool get cinematicCameraEnabled => _cinematicCameraEnabled;

  bool _tabletop25DEnabled = true;
  bool get tabletop25DEnabled => _tabletop25DEnabled;

  bool _soundEnabled = true;
  bool get soundEnabled => _soundEnabled;

  bool _hintsEnabled = true;
  bool get hintsEnabled => _hintsEnabled;

  int get winRatePercent => _matchesPlayed <= 0
      ? 0
      : ((_matchesWon * 100) / _matchesPlayed).round().clamp(0, 100);

  bool _loaded = false;
  bool get isLoaded => _loaded;

  String _scopedKey(String base) {
    final uid = _activeUserId;
    if (uid == null || uid.isEmpty) return base;
    return '${base}_$uid';
  }

  Future<void> initialize({String? userId}) async {
    _activeUserId = userId;
    await _loadFromPrefs();
  }

  Future<void> setActiveUserId(
    String? userId, {
    String? fallbackNickname,
  }) async {
    if (_activeUserId == userId && _loaded) return;
    _activeUserId = userId;
    await _loadFromPrefs(fallbackNickname: fallbackNickname);
  }

  Future<void> _loadFromPrefs({String? fallbackNickname}) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_scopedKey(_nicknameKey))?.trim();
    if (saved != null && saved.isNotEmpty) {
      _nickname = saved;
    } else if (fallbackNickname != null && fallbackNickname.trim().isNotEmpty) {
      _nickname = fallbackNickname.trim();
    } else {
      _nickname = defaultNickname;
    }

    _preferredToken = TokenKind.car;
    final savedToken = prefs.getString(_scopedKey(_tokenKey));
    if (savedToken != null) {
      for (final tk in TokenKind.values) {
        if (tk.name == savedToken) {
          _preferredToken = tk;
          break;
        }
      }
    }
    _matchesPlayed = prefs.getInt(_scopedKey(_matchesPlayedKey)) ?? 0;
    _matchesWon = prefs.getInt(_scopedKey(_matchesWonKey)) ?? 0;
    _highestNetWorth = prefs.getInt(_scopedKey(_highestNetWorthKey)) ?? 0;
    _cinematicCameraEnabled =
        prefs.getBool(_scopedKey(_cinematicCameraKey)) ?? true;
    _tabletop25DEnabled =
        prefs.getBool(_scopedKey(_tabletop25DKey)) ?? true;
    _soundEnabled = prefs.getBool(_scopedKey(_soundEnabledKey)) ?? true;
    _hintsEnabled = prefs.getBool(_scopedKey(_hintsEnabledKey)) ?? true;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setNickname(String value) async {
    final cleaned = value.trim();
    final effective = cleaned.isEmpty ? defaultNickname : cleaned;
    _nickname = effective;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_scopedKey(_nicknameKey), effective);
  }

  Future<void> setPreferredToken(TokenKind token) async {
    if (_preferredToken == token) return;
    _preferredToken = token;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_scopedKey(_tokenKey), token.name);
  }

  Future<void> setCinematicCameraEnabled(bool enabled) async {
    if (_cinematicCameraEnabled == enabled) return;
    _cinematicCameraEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scopedKey(_cinematicCameraKey), enabled);
  }

  Future<void> setTabletop25DEnabled(bool enabled) async {
    if (_tabletop25DEnabled == enabled) return;
    _tabletop25DEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scopedKey(_tabletop25DKey), enabled);
  }

  Future<void> setSoundEnabled(bool enabled) async {
    if (_soundEnabled == enabled) return;
    _soundEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scopedKey(_soundEnabledKey), enabled);
  }

  Future<void> setHintsEnabled(bool enabled) async {
    if (_hintsEnabled == enabled) return;
    _hintsEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scopedKey(_hintsEnabledKey), enabled);
  }

  Future<void> recordCompletedMatch({
    required bool didWin,
    required int finalNetWorth,
  }) async {
    _matchesPlayed += 1;
    if (didWin) {
      _matchesWon += 1;
    }
    if (finalNetWorth > _highestNetWorth) {
      _highestNetWorth = finalNetWorth;
    }
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_scopedKey(_matchesPlayedKey), _matchesPlayed);
    await prefs.setInt(_scopedKey(_matchesWonKey), _matchesWon);
    await prefs.setInt(_scopedKey(_highestNetWorthKey), _highestNetWorth);
  }

  Future<void> resetProfileStats() async {
    _matchesPlayed = 0;
    _matchesWon = 0;
    _highestNetWorth = 0;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_scopedKey(_matchesPlayedKey));
    await prefs.remove(_scopedKey(_matchesWonKey));
    await prefs.remove(_scopedKey(_highestNetWorthKey));
  }

  Map<String, dynamic> exportProfilePayload() => <String, dynamic>{
        'nickname': _nickname,
        'preferredToken': _preferredToken.name,
        'matchesPlayed': _matchesPlayed,
        'matchesWon': _matchesWon,
        'highestNetWorth': _highestNetWorth,
        'cinematicCameraEnabled': _cinematicCameraEnabled,
        'tabletop25DEnabled': _tabletop25DEnabled,
        'soundEnabled': _soundEnabled,
        'hintsEnabled': _hintsEnabled,
      };

  Future<void> importProfilePayload(Map<String, dynamic> json) async {
    final prefs = await SharedPreferences.getInstance();
    final nick = (json['nickname'] as String?)?.trim();
    if (nick != null && nick.isNotEmpty) {
      _nickname = nick;
      await prefs.setString(_scopedKey(_nicknameKey), nick);
    }
    final tok = json['preferredToken'] as String?;
    if (tok != null) {
      for (final tk in TokenKind.values) {
        if (tk.name == tok) {
          _preferredToken = tk;
          await prefs.setString(_scopedKey(_tokenKey), tk.name);
          break;
        }
      }
    }
    _matchesPlayed = (json['matchesPlayed'] as int?) ?? _matchesPlayed;
    _matchesWon = (json['matchesWon'] as int?) ?? _matchesWon;
    _highestNetWorth = (json['highestNetWorth'] as int?) ?? _highestNetWorth;
    _cinematicCameraEnabled =
        (json['cinematicCameraEnabled'] as bool?) ?? _cinematicCameraEnabled;
    _tabletop25DEnabled =
        (json['tabletop25DEnabled'] as bool?) ?? _tabletop25DEnabled;
    _soundEnabled = (json['soundEnabled'] as bool?) ?? _soundEnabled;
    _hintsEnabled = (json['hintsEnabled'] as bool?) ?? _hintsEnabled;

    await prefs.setInt(_scopedKey(_matchesPlayedKey), _matchesPlayed);
    await prefs.setInt(_scopedKey(_matchesWonKey), _matchesWon);
    await prefs.setInt(_scopedKey(_highestNetWorthKey), _highestNetWorth);
    await prefs.setBool(
      _scopedKey(_cinematicCameraKey),
      _cinematicCameraEnabled,
    );
    await prefs.setBool(
      _scopedKey(_tabletop25DKey),
      _tabletop25DEnabled,
    );
    await prefs.setBool(_scopedKey(_soundEnabledKey), _soundEnabled);
    await prefs.setBool(_scopedKey(_hintsEnabledKey), _hintsEnabled);
    notifyListeners();
  }
}
