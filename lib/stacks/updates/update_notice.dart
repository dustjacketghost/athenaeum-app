import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/update_checker_service.dart';

/// Athenaeum: the app update waiting to be installed. The bell counts it, a
/// bubble under Home's bell shows it once, and the notification page keeps it
/// on top until it is installed or swiped away.
class UpdateNotice extends ChangeNotifier {
  UpdateNotice._();
  static final instance = UpdateNotice._();

  static const _readKey = 'stacks_update_read';
  static const _bubbleKey = 'stacks_update_bubble_shown';

  UpdateInfo? _info;
  bool _read = false;
  bool _bubbleDue = false;

  UpdateInfo? get info => _info;
  bool get read => _read;
  int get unread => _info != null && !_read ? 1 : 0;

  /// Whether the bubble still has to show for this version.
  bool get bubbleDue => _bubbleDue;

  Future<void> found(UpdateInfo info) async {
    final prefs = await SharedPreferences.getInstance();
    _info = info;
    _read = prefs.getString(_readKey) == info.latestVersion;
    _bubbleDue = !_read && prefs.getString(_bubbleKey) != info.latestVersion;
    notifyListeners();
  }

  Future<void> bubbleShown() => _remember(_bubbleKey, () => _bubbleDue = false);

  Future<void> markRead() => _remember(_readKey, () {
        _read = true;
        _bubbleDue = false;
      });

  /// Gone until a newer version comes out.
  Future<void> dismiss() async {
    final version = _info?.latestVersion;
    if (version == null) return;
    clear();
    await UpdateCheckerService.dismiss(version);
  }

  @visibleForTesting
  void clear() {
    _info = null;
    _read = false;
    _bubbleDue = false;
    notifyListeners();
  }

  Future<void> _remember(String key, VoidCallback change) async {
    final version = _info?.latestVersion;
    if (version == null) return;
    change();
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(key, version);
  }
}

(String, String?) _parts(String version) {
  final m = RegExp(r'^v?([^-+]+)(?:[-+](\d+))?$').firstMatch(version.trim());
  return m == null ? (version, null) : (m.group(1)!, m.group(2));
}

/// "v1.15.1-100376" as "Version 1.15.1, build 100376".
String describeVersion(String version) {
  final (name, build) = _parts(version);
  return build == null ? 'Version $name' : 'Version $name, build $build';
}

/// What is out and what this phone has. Most releases only differ in their
/// build number, so then the version is left out.
String describeUpdate(UpdateInfo info) {
  final (name, build) = _parts(info.latestVersion);
  final (hadName, hadBuild) = _parts(info.currentVersion);
  return name == hadName && build != null && hadBuild != null
      ? 'Build $build is out. You have $hadBuild.'
      : 'Version $name is out. You have $hadName.';
}
