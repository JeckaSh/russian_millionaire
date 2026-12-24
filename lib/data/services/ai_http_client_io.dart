import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<String?> postJsonText(
  Uri uri,
  Map<String, dynamic> body, {
  Duration timeout = const Duration(seconds: 25),
}) async {
  final client = HttpClient();
  client.connectionTimeout = timeout;
  try {
    final request = await client.postUrl(uri).timeout(timeout);
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final response = await request.close().timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return null;
    }
    return await utf8.decodeStream(response).timeout(timeout);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
