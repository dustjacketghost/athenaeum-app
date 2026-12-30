import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Athenaeum: whether a screen reader is on. On Android,
/// `accessibleNavigation` also turns true once any app with accessibility
/// access, such as a password manager, reads the screen, so the phone is asked
/// there. Where it can't say, [MediaQuery]'s answer stands.
class ScreenReader {
  ScreenReader._();

  static const channel = MethodChannel('stacks/screen_reader');

  static Future<bool> isOn(BuildContext context) async {
    if (!MediaQuery.accessibleNavigationOf(context)) return false;
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await channel.invokeMethod<bool>('isOn') ?? true;
    } catch (e) {
      debugPrint('[Stacks] screen reader: $e');
      return true;
    }
  }
}
