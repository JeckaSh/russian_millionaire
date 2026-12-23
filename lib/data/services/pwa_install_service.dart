import 'package:flutter/foundation.dart';

import 'pwa_install_bridge_stub.dart'
    if (dart.library.js_interop) 'pwa_install_bridge_web.dart';

class PwaInstallService extends ChangeNotifier {
  PwaInstallService({bool? isWebOverride}) : _isWeb = isWebOverride ?? kIsWeb {
    _bridge = createPwaInstallBridge(notifyListeners);
  }

  final bool _isWeb;
  late final PwaInstallBridge _bridge;

  bool get isWebPlatform => _isWeb;
  bool get isInstalled => _bridge.isInstalled;
  bool get canPromptInstall => _bridge.canPromptInstall;
  bool get isIosInstallable => _bridge.isIosInstallable;
  bool get shouldShowInstallPrompt => _isWeb && !isInstalled;
  bool get showInstallAction =>
      shouldShowInstallPrompt && (canPromptInstall || isIosInstallable);

  Future<bool> promptInstall() => _bridge.promptInstall();
}
