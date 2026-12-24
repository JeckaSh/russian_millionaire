import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('fetch')
external JSPromise<JSObject> _jsFetch(JSString url, [JSObject? init]);

Future<String?> postJsonText(
  Uri uri,
  Map<String, dynamic> body, {
  Duration timeout = const Duration(seconds: 25),
}) async {
  try {
    final headers = JSObject();
    headers['Content-Type'] = 'application/json'.toJS;
    final init = JSObject();
    init['method'] = 'POST'.toJS;
    init['headers'] = headers;
    init['body'] = jsonEncode(body).toJS;

    final response =
        await _jsFetch(uri.toString().toJS, init).toDart.timeout(timeout);
    final ok = (response['ok'] as JSBoolean?)?.toDart ?? false;
    if (!ok) {
      return null;
    }
    final textPromise = response.callMethod<JSPromise<JSString>>('text'.toJS);
    final text = await textPromise.toDart.timeout(timeout);
    return text.toDart;
  } catch (_) {
    return null;
  }
}
