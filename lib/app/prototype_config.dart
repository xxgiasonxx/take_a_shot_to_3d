import 'package:flutter/foundation.dart';

abstract final class PrototypeConfig {
  static const String _screenOverride = String.fromEnvironment('SCREEN');
  static const bool _freezeOverride = bool.fromEnvironment('FREEZE');

  static String screen = 'capture';
  static bool freeze = false;
  static bool openDrawer = false;
  static bool autoRotate = true;
  static String viewerItem = 'dog';

  static void load() {
    if (!kIsWeb) {
      if (_screenOverride.isNotEmpty) screen = _screenOverride;
      if (_freezeOverride) freeze = true;
      return;
    }
    final query = Uri.base.queryParameters;
    screen = query['screen'] ?? 'capture';
    freeze = query['freeze'] == '1';
    openDrawer = query['drawer'] == '1';
    autoRotate = query['auto'] != '0';
    viewerItem = query['item'] ?? 'dog';
  }
}
