import 'web_platform_bridge_stub.dart'
    if (dart.library.js_interop) 'web_platform_bridge_web.dart';

export 'web_platform_bridge_stub.dart' show WebPlatformBridge;

final WebPlatformBridge webPlatformBridge = createWebPlatformBridge();
