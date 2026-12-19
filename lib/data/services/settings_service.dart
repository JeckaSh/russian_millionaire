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
  static const String defaultNickname = 'Игрок';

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

  int get winRatePercent => _matchesPlayed <= 0
      ? 0
      : ((_matchesWon * 100) / _matchesPlayed).round().clamp(0, 100);

  bool _loaded = false;
  bool get isLoaded => _loaded;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_nicknameKey)?.trim();
    if (saved != null && saved.isNotEmpty) {
      _nickname = saved;
    }
    final savedToken = prefs.getString(_tokenKey);
    if (savedToken != null) {
      for (final tk in TokenKind.values) {
        if (tk.name == savedToken) {
          _preferredToken = tk;
          break;
        }
      }
    }
    _matchesPlayed = prefs.getInt(_matchesPlayedKey) ?? 0;
    _matchesWon = prefs.getInt(_matchesWonKey) ?? 0;
    _highestNetWorth = prefs.getInt(_highestNetWorthKey) ?? 0;
    _cinematicCameraEnabled = prefs.getBool(_cinematicCameraKey) ?? true;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setNickname(String value) async {
    final cleaned = value.trim();
    final effective = cleaned.isEmpty ? defaultNickname : cleaned;
    _nickname = effective;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nicknameKey, effective);
  }

  Future<void> setPreferredToken(TokenKind token) async {
    if (_preferredToken == token) return;
    _preferredToken = token;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.name);
  }

  Future<void> setCinematicCameraEnabled(bool enabled) async {
    if (_cinematicCameraEnabled == enabled) return;
    _cinematicCameraEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cinematicCameraKey, enabled);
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
    await prefs.setInt(_matchesPlayedKey, _matchesPlayed);
    await prefs.setInt(_matchesWonKey, _matchesWon);
    await prefs.setInt(_highestNetWorthKey, _highestNetWorth);
  }

  Future<void> resetProfileStats() async {
    _matchesPlayed = 0;
    _matchesWon = 0;
    _highestNetWorth = 0;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_matchesPlayedKey);
    await prefs.remove(_matchesWonKey);
    await prefs.remove(_highestNetWorthKey);
  }
}
