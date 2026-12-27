import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_platform_bridge_stub.dart';
export 'web_platform_bridge_stub.dart' show WebPlatformBridge;

@JS('window')
external _JsWindow get _window;

extension type _JsWindow._(JSObject _) implements JSObject {
  external _JsLocation get location;
  external _JsHistory get history;
  external _JsNavigator get navigator;
  external _JsStorage? get sessionStorage;
  external _JsPersistentStore? get rmPersistentStore;
}

extension type _JsPersistentStore._(JSObject _) implements JSObject {
  external JSPromise<JSString?> getItem(String key);
  external JSPromise<JSAny?> setItem(String key, String value);
  external JSPromise<JSAny?> removeItem(String key);
}

extension type _JsLocation._(JSObject _) implements JSObject {
  external String get href;
}

extension type _JsHistory._(JSObject _) implements JSObject {
  external void replaceState(JSAny? data, String unused, String? url);
}

extension type _JsStorage._(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

extension type _JsNavigator._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> share(_JsShareData data);
}

extension type _JsShareData._(JSObject _) implements JSObject {
  external factory _JsShareData({
    String title,
    String text,
    String url,
  });
}

class _BrowserWebPlatformBridge implements WebPlatformBridge {
  @override
  Uri get currentBrowserUri {
    try {
      return Uri.parse(_window.location.href);
    } catch (_) {
      return Uri.base;
    }
  }

  @override
  String? readSessionStorage(String key) {
    try {
      return _window.sessionStorage?.getItem(key);
    } catch (_) {
      return null;
    }
  }

  @override
  void writeSessionStorage(String key, String value) {
    try {
      _window.sessionStorage?.setItem(key, value);
    } catch (_) {}
  }

  @override
  void removeSessionStorage(String key) {
    try {
      _window.sessionStorage?.removeItem(key);
    } catch (_) {}
  }

  @override
  Future<String?> readPersistentValue(String key) async {
    try {
      final store = _window.rmPersistentStore;
      if (store == null) return null;
      final result = await store.getItem(key).toDart;
      return result?.toDart;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writePersistentValue(String key, String value) async {
    try {
      final store = _window.rmPersistentStore;
      if (store == null) return;
      await store.setItem(key, value).toDart;
    } catch (_) {}
  }

  @override
  Future<void> removePersistentValue(String key) async {
    try {
      final store = _window.rmPersistentStore;
      if (store == null) return;
      await store.removeItem(key).toDart;
    } catch (_) {}
  }

  @override
  bool get canNativeShare {
    try {
      return (_window.navigator as JSObject).has('share');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> shareInviteLink({
    required String title,
    required String text,
    required String url,
  }) async {
    if (!canNativeShare) return false;
    try {
      await _window.navigator
          .share(_JsShareData(title: title, text: text, url: url))
          .toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void clearRoomQueryParamFromUrl() {
    try {
      final uri = currentBrowserUri;
      if (!uri.queryParameters.containsKey('room') &&
          !uri.fragment.contains('room=')) {
        return;
      }
      final filteredParams = Map<String, String>.of(uri.queryParameters)
        ..remove('room');
      var cleanedFragment = uri.fragment;
      if (cleanedFragment.contains('room=')) {
        cleanedFragment = '';
      }
      final updated = Uri(
        scheme: uri.scheme,
        userInfo: uri.userInfo,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: uri.path,
        queryParameters: filteredParams.isEmpty ? null : filteredParams,
        fragment: cleanedFragment.isEmpty ? null : cleanedFragment,
      );
      _window.history.replaceState(null, '', updated.toString());
    } catch (_) {}
  }
}

WebPlatformBridge createWebPlatformBridge() => _BrowserWebPlatformBridge();
