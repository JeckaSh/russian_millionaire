abstract class WebPlatformBridge {
  Uri get currentBrowserUri;

  String? readSessionStorage(String key);

  void writeSessionStorage(String key, String value);

  void removeSessionStorage(String key);

  Future<String?> readPersistentValue(String key);

  Future<void> writePersistentValue(String key, String value);

  Future<void> removePersistentValue(String key);

  bool get canNativeShare;

  Future<bool> shareInviteLink({
    required String title,
    required String text,
    required String url,
  });

  void clearRoomQueryParamFromUrl();
}

class _StubWebPlatformBridge implements WebPlatformBridge {
  @override
  Uri get currentBrowserUri => Uri.base;

  @override
  String? readSessionStorage(String key) => null;

  @override
  void writeSessionStorage(String key, String value) {}

  @override
  void removeSessionStorage(String key) {}

  @override
  Future<String?> readPersistentValue(String key) async => null;

  @override
  Future<void> writePersistentValue(String key, String value) async {}

  @override
  Future<void> removePersistentValue(String key) async {}

  @override
  bool get canNativeShare => false;

  @override
  Future<bool> shareInviteLink({
    required String title,
    required String text,
    required String url,
  }) async {
    return false;
  }

  @override
  void clearRoomQueryParamFromUrl() {}
}

WebPlatformBridge createWebPlatformBridge() => _StubWebPlatformBridge();
