import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/user_account.dart';
import 'web_platform_bridge.dart';

class AuthResult {
  const AuthResult._({
    required this.success,
    this.user,
    this.errorMessage,
  });

  factory AuthResult.ok(UserAccount user) =>
      AuthResult._(success: true, user: user);

  factory AuthResult.error(String message) =>
      AuthResult._(success: false, errorMessage: message);

  final bool success;
  final UserAccount? user;
  final String? errorMessage;
}

/// Lightweight local database backed by [SharedPreferences] storing the
/// `users` table (email login, salted password hash, nickname, timestamps)
/// and the active session user ID.
class LocalAuthDatabase extends ChangeNotifier {
  LocalAuthDatabase({WebPlatformBridge? platformBridge})
      : _platformBridge = platformBridge ?? webPlatformBridge;

  static const String _usersTableKey = 'rm_local_db_users_v1';
  static const String _sessionKey = 'rm_local_db_session_v1';

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  final WebPlatformBridge _platformBridge;
  final List<UserAccount> _users = <UserAccount>[];
  String? _currentUserId;
  bool _initialized = false;

  bool get isInitialized => _initialized;
  bool get isAuthenticated => currentUser != null;

  List<UserAccount> get allUsers => List<UserAccount>.unmodifiable(_users);

  UserAccount? get currentUser {
    final id = _currentUserId;
    if (id == null) return null;
    for (final u in _users) {
      if (u.id == id) return u;
    }
    return null;
  }

  static bool isValidEmail(String raw) {
    return _emailRegex.hasMatch(raw.trim());
  }

  List<UserAccount> _decodeUsers(String? rawUsers) {
    if (rawUsers == null || rawUsers.isEmpty) return const <UserAccount>[];
    final result = <UserAccount>[];
    try {
      final decoded = jsonDecode(rawUsers);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final account = UserAccount.fromJson(item);
            if (account.id.isNotEmpty && account.email.isNotEmpty) {
              result.add(account);
            }
          }
        }
      }
    } catch (_) {
      // Ignore corrupted DB payload and fall back to backup.
    }
    return result;
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final prefsUsers = _decodeUsers(prefs.getString(_usersTableKey));
    final backupUsers = _decodeUsers(
      await _platformBridge.readPersistentValue(_usersTableKey),
    );

    final mergedById = <String, UserAccount>{};
    for (final user in backupUsers) {
      mergedById[user.id] = user;
    }
    for (final user in prefsUsers) {
      final existing = mergedById[user.id];
      if (existing == null || user.lastLoginAtMs >= existing.lastLoginAtMs) {
        mergedById[user.id] = user;
      }
    }

    _users
      ..clear()
      ..addAll(mergedById.values);

    final prefsSessionId = prefs.getString(_sessionKey);
    final backupSessionId =
        await _platformBridge.readPersistentValue(_sessionKey);
    final candidateSession = (prefsSessionId != null &&
            _users.any((u) => u.id == prefsSessionId))
        ? prefsSessionId
        : ((backupSessionId != null &&
                _users.any((u) => u.id == backupSessionId))
            ? backupSessionId
            : null);
    _currentUserId = candidateSession;

    // Heal either storage layer if one was wiped or needs migration.
    final needsSync = _users.isNotEmpty &&
        (prefsUsers.length != _users.length ||
            backupUsers.length != _users.length ||
            prefsSessionId != _currentUserId ||
            backupSessionId != _currentUserId);
    if (needsSync) {
      await _persistDatabase(saveSession: _currentUserId != null);
    }

    _initialized = true;
    notifyListeners();
  }

  Future<AuthResult> register({
    required String email,
    required String password,
    required String nickname,
    bool rememberMe = true,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isValidEmail(normalizedEmail)) {
      return AuthResult.error('Введите корректный адрес электронной почты.');
    }
    if (password.length < 6) {
      return AuthResult.error('Пароль должен содержать не менее 6 символов.');
    }
    final cleanedNickname = nickname.trim();
    if (cleanedNickname.length < 2) {
      return AuthResult.error('Введите имя игрока (минимум 2 символа).');
    }
    if (_users.any((u) => u.email == normalizedEmail)) {
      return AuthResult.error(
        'Аккаунт с почтой $normalizedEmail уже зарегистрирован.',
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final salt = _generateSalt();
    final hash = _hashPassword(password, salt);
    final user = UserAccount(
      id: 'usr_${now}_${Random.secure().nextInt(99999)}',
      email: normalizedEmail,
      nickname: cleanedNickname,
      passwordSalt: salt,
      passwordHash: hash,
      createdAtMs: now,
      lastLoginAtMs: now,
    );

    _users.add(user);
    _currentUserId = user.id;
    await _persistDatabase(saveSession: rememberMe);
    notifyListeners();
    return AuthResult.ok(user);
  }

  Future<AuthResult> login({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isValidEmail(normalizedEmail)) {
      return AuthResult.error('Введите корректный адрес электронной почты.');
    }
    if (password.isEmpty) {
      return AuthResult.error('Введите пароль.');
    }

    final index = _users.indexWhere((u) => u.email == normalizedEmail);
    if (index == -1) {
      return AuthResult.error('Пользователь с таким email не найден.');
    }

    final existing = _users[index];
    final computed = _hashPassword(password, existing.passwordSalt);
    if (computed != existing.passwordHash) {
      return AuthResult.error('Неверный пароль.');
    }

    final updated = existing.copyWith(
      lastLoginAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _users[index] = updated;
    _currentUserId = updated.id;
    await _persistDatabase(saveSession: rememberMe);
    notifyListeners();
    return AuthResult.ok(updated);
  }

  Future<void> logout() async {
    _currentUserId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await _platformBridge.removePersistentValue(_sessionKey);
    notifyListeners();
  }

  Future<void> updateCurrentNickname(String nickname) async {
    final id = _currentUserId;
    if (id == null) return;
    final cleaned = nickname.trim();
    if (cleaned.isEmpty) return;
    final idx = _users.indexWhere((u) => u.id == id);
    if (idx == -1) return;
    if (_users[idx].nickname == cleaned) return;
    _users[idx] = _users[idx].copyWith(nickname: cleaned);
    await _persistDatabase(saveSession: true);
    notifyListeners();
  }

  Future<void> _persistDatabase({required bool saveSession}) async {
    final encodedUsers =
        jsonEncode(_users.map((u) => u.toJson()).toList(growable: false));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_usersTableKey, encodedUsers);
    await _platformBridge.writePersistentValue(_usersTableKey, encodedUsers);
    if (saveSession && _currentUserId != null) {
      await prefs.setString(_sessionKey, _currentUserId!);
      await _platformBridge.writePersistentValue(_sessionKey, _currentUserId!);
    } else if (!saveSession) {
      await prefs.remove(_sessionKey);
      await _platformBridge.removePersistentValue(_sessionKey);
    }
  }

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _hashPassword(String password, String salt) {
    var digest = '$salt:$password';
    for (var i = 0; i < 64; i++) {
      digest = _sha256Hex('$digest:$salt');
    }
    return digest;
  }

  /// Pure-Dart SHA-256 (FIPS 180-4) for cross-platform Wasm/VM hashing.
  static String _sha256Hex(String input) {
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,
      0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
      0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
      0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
      0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
      0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
      0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
      0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
      0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
      0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
      0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    int rotr(int x, int n) => ((x & 0xffffffff) >> n) | ((x << (32 - n)) & 0xffffffff);

    final bytes = utf8.encode(input);
    final bitLen = bytes.length * 8;
    final padded = <int>[...bytes, 0x80];
    while ((padded.length % 64) != 56) {
      padded.add(0);
    }
    for (var shift = 56; shift >= 0; shift -= 8) {
      padded.add((bitLen >> shift) & 0xff);
    }

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    final w = List<int>.filled(64, 0);
    for (var offset = 0; offset < padded.length; offset += 64) {
      for (var i = 0; i < 16; i++) {
        final j = offset + i * 4;
        w[i] = ((padded[j] << 24) |
                (padded[j + 1] << 16) |
                (padded[j + 2] << 8) |
                padded[j + 3]) &
            0xffffffff;
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ ((w[i - 15] & 0xffffffff) >> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ ((w[i - 2] & 0xffffffff) >> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final sigma1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e) & g);
        final temp1 = (h + sigma1 + ch + k[i] + w[i]) & 0xffffffff;
        final sigma0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (sigma0 + maj) & 0xffffffff;
        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    String hex32(int v) => (v & 0xffffffff).toRadixString(16).padLeft(8, '0');
    return '${hex32(h0)}${hex32(h1)}${hex32(h2)}${hex32(h3)}'
        '${hex32(h4)}${hex32(h5)}${hex32(h6)}${hex32(h7)}';
  }
}
