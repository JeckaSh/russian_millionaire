import 'web_platform_bridge.dart';

/// Utilities for parsing and building 6-digit multiplayer room invite links
/// (`?room=123456`).
class RoomInviteLinkHelper {
  const RoomInviteLinkHelper._();

  static const String fallbackPagesBaseUrl =
      'https://jeckash.github.io/white_city_monopoly/';

  /// Extracts a valid 6-digit room code from `?room=123456` (or fragment query
  /// `#/?room=123456`), returning `null` if none is present.
  static String? extractRoomCodeFromUri(Uri uri) {
    final direct = uri.queryParameters['room'];
    final normalizedDirect = _normalizeRoomCode(direct);
    if (normalizedDirect != null) return normalizedDirect;

    if (uri.fragment.isNotEmpty) {
      final frag = uri.fragment;
      final qIdx = frag.indexOf('?');
      if (qIdx != -1 && qIdx + 1 < frag.length) {
        try {
          final fragParams = Uri.splitQueryString(frag.substring(qIdx + 1));
          final fromFrag = _normalizeRoomCode(fragParams['room']);
          if (fromFrag != null) return fromFrag;
        } catch (_) {}
      }
      final match = RegExp(r'(?:^|[?&])room=(\d{6})(?:$|&)').firstMatch(frag);
      if (match != null) return match.group(1);
    }
    return null;
  }

  /// Builds a direct shareable room invite link (`https://.../?room=123456`)
  /// preserving the deployment base path (such as `/white_city_monopoly/`).
  static String buildInviteUrl(String roomCode, {Uri? currentUri}) {
    final cleanedCode = _normalizeRoomCode(roomCode) ?? roomCode.trim();
    final base = currentUri ?? webPlatformBridge.currentBrowserUri;

    if (base.scheme == 'http' || base.scheme == 'https') {
      final params = Map<String, String>.of(base.queryParameters);
      params['room'] = cleanedCode;
      final cleanPath = base.path.isEmpty ? '/' : base.path;
      return Uri(
        scheme: base.scheme,
        host: base.host,
        port: base.hasPort ? base.port : null,
        path: cleanPath,
        queryParameters: params,
      ).toString();
    }

    return '$fallbackPagesBaseUrl?room=$cleanedCode';
  }

  static String? _normalizeRoomCode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final cleaned = raw.replaceAll(RegExp(r'[\s-]'), '');
    if (RegExp(r'^\d{6}$').hasMatch(cleaned)) {
      return cleaned;
    }
    return null;
  }
}
