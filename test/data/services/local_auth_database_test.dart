import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_city_monopoly/data/services/local_auth_database.dart';
import 'package:white_city_monopoly/data/services/web_platform_bridge_stub.dart';
import 'package:white_city_monopoly/main.dart';
import 'package:white_city_monopoly/ui/features/game/view_models/game_view_model.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('LocalAuthDatabase', () {
    test('validates email login, hashes passwords, persists DB & session, and logs out',
        () async {
      final db = LocalAuthDatabase();
      await db.initialize();
      expect(db.isAuthenticated, isFalse);

      // Invalid email rejected
      final badEmail = await db.register(
        email: 'not-an-email',
        password: 'secret123',
        nickname: 'Алексей',
      );
      expect(badEmail.success, isFalse);
      expect(badEmail.errorMessage, contains('почты'));

      // Short password rejected
      final badPass = await db.register(
        email: 'alex@example.ru',
        password: '123',
        nickname: 'Алексей',
      );
      expect(badPass.success, isFalse);

      // Valid registration stores hashed password (not plaintext) and opens session
      final ok = await db.register(
        email: '  Alex@Example.RU ',
        password: 'myPassword1',
        nickname: 'Алексей',
      );
      expect(ok.success, isTrue);
      expect(ok.user?.email, equals('alex@example.ru'));
      expect(ok.user?.passwordHash, isNot('myPassword1'));
      expect(ok.user?.passwordHash.length, equals(64));
      expect(db.isAuthenticated, isTrue);

      // Duplicate email rejected
      final dup = await db.register(
        email: 'alex@example.ru',
        password: 'otherPassword',
        nickname: 'Другой',
      );
      expect(dup.success, isFalse);
      expect(dup.errorMessage, contains('уже зарегистрирован'));

      // Session survives fresh DB instance initialization
      final db2 = LocalAuthDatabase();
      await db2.initialize();
      expect(db2.isAuthenticated, isTrue);
      expect(db2.currentUser?.email, equals('alex@example.ru'));
      expect(db2.currentUser?.nickname, equals('Алексей'));

      // Logout clears active session, wrong password fails, right password succeeds
      await db2.logout();
      expect(db2.isAuthenticated, isFalse);

      final wrongPass = await db2.login(
        email: 'alex@example.ru',
        password: 'wrong',
      );
      expect(wrongPass.success, isFalse);

      final loginOk = await db2.login(
        email: 'ALEX@example.ru',
        password: 'myPassword1',
      );
      expect(loginOk.success, isTrue);
      expect(db2.isAuthenticated, isTrue);
    });

    test('restores accounts and session from persistent backup if SharedPreferences is cleared',
        () async {
      final memoryStore = <String, String>{};
      final bridge = _InMemoryPersistentBridge(memoryStore);

      final db1 = LocalAuthDatabase(platformBridge: bridge);
      await db1.initialize();
      final reg = await db1.register(
        email: 'persist@mail.ru',
        password: 'password123',
        nickname: 'Хранитель',
      );
      expect(reg.success, isTrue);
      expect(memoryStore.isNotEmpty, isTrue);

      // Simulate SharedPreferences / localStorage being wiped across an update
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final db2 = LocalAuthDatabase(platformBridge: bridge);
      await db2.initialize();
      expect(db2.isAuthenticated, isTrue);
      expect(db2.currentUser?.email, 'persist@mail.ru');
      expect(db2.currentUser?.nickname, 'Хранитель');

      // And SharedPreferences was healed automatically
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rm_local_db_users_v1'), isNotNull);
    });
  });

  group('AuthScreen gate in BelyMonopolyApp', () {
    testWidgets(
        'gates entry with email registration/login, enters main menu, and supports logout in Settings',
        (tester) async {
      final vm = GameViewModel(
        enableAnimations: false,
        enableTurnOrderRollOff: false,
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        BelyMonopolyApp(
          viewModel: vm,
          enableAuthGate: true,
        ),
      );
      await tester.pumpAndSettle();

      // Starts on AuthScreen in Login mode by default, then switches to Registration
      expect(find.text('Вход и регистрация по e-mail'), findsOneWidget);
      expect(find.text('Войти в игру'), findsOneWidget);

      await tester.tap(find.text('Регистрация'));
      await tester.pumpAndSettle();
      expect(find.text('Зарегистрироваться и войти'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'player@mail.ru');
      await tester.enterText(fields.at(1), 'Дмитрий');
      await tester.enterText(fields.at(2), 'pass1234');
      await tester.enterText(fields.at(3), 'pass1234');

      final registerBtn = find.text('Зарегистрироваться и войти');
      await tester.ensureVisible(registerBtn);
      await tester.tap(registerBtn);
      await tester.pumpAndSettle();

      // Now in Main Menu
      expect(find.text('Одиночная игра'), findsOneWidget);

      // Open Settings -> verify email & logout
      final settingsBtn = find.text('Настройки');
      await tester.ensureVisible(settingsBtn);
      await tester.pumpAndSettle();
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('player@mail.ru'));
      expect(find.text('player@mail.ru'), findsOneWidget);

      final logoutBtn = find.text('Выйти');
      await tester.ensureVisible(logoutBtn);
      await tester.tap(logoutBtn);
      await tester.pumpAndSettle();

      // Returned to AuthScreen in Login mode with saved account chip
      expect(find.text('Войти в игру'), findsOneWidget);
      expect(find.text('Дмитрий (player@mail.ru)'), findsOneWidget);

      // Log back in with email and password
      await tester.enterText(find.byType(TextField).at(1), 'pass1234');
      final loginBtn = find.text('Войти в игру');
      await tester.ensureVisible(loginBtn);
      await tester.tap(loginBtn);
      await tester.pumpAndSettle();

      expect(find.text('Одиночная игра'), findsOneWidget);
    });
  });
}

class _InMemoryPersistentBridge implements WebPlatformBridge {
  _InMemoryPersistentBridge(this._store);
  final Map<String, String> _store;

  @override
  Uri get currentBrowserUri => Uri.base;

  @override
  String? readSessionStorage(String key) => null;

  @override
  void writeSessionStorage(String key, String value) {}

  @override
  void removeSessionStorage(String key) {}

  @override
  Future<String?> readPersistentValue(String key) async => _store[key];

  @override
  Future<void> writePersistentValue(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<void> removePersistentValue(String key) async {
    _store.remove(key);
  }

  @override
  bool get canNativeShare => false;

  @override
  Future<bool> shareInviteLink({
    required String title,
    required String text,
    required String url,
  }) async =>
      false;

  @override
  void clearRoomQueryParamFromUrl() {}
}
