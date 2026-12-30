import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/api_service.dart';
import '../discover/discover_screen.dart';
import '../site_icons.dart';

/// Athenaeum: Discover as a nav-tab hold shortcut. It keeps the saved id it had
/// as New Releases, so a shortcut picked before still works. Whether the account can
/// open it is a server check, made when the app shell starts (and retried for
/// a while if the server could not say yes yet) and remembered here for the synchronous availability test the hold menu and
/// the settings dropdown use.
class StacksNewReleasesHold {
  static const id = 'newReleases';
  static const label = 'Discover';
  static const icon = LucideIcons.compass;

  /// Discover opened on its Coming soon tab.
  static const soonId = 'discoverSoon';
  static const soonLabel = 'Discover: Coming soon';
  static const soonIcon = SiteIcons.calendarClock;

  static bool available = false;
  static bool soonAvailable = false;

  static int _latest = 0;

  /// Only the newest check may set these: after an account switch, the
  /// old account's answer can arrive last and must not replace the new one's.
  static Future<bool> refresh(ApiService? api) async {
    final call = ++_latest;
    final opens = api is BookOrbitApiService ? await api.stacksDiscoverOpens() : (any: false, soon: false);
    if (call == _latest) {
      available = opens.any;
      soonAvailable = opens.soon;
    }
    return opens.any;
  }

  static int _session = 0;

  /// The app shell's check, once per shell (so once per account). A "no" is
  /// asked again with growing pauses, about half an hour in all, so a server
  /// that was unreachable at start-up still unlocks the shortcut. Asking again
  /// costs nothing once the account's permissions have loaded. A newer shell's
  /// watch ends this one. [api] is read on every try, so a switch between the
  /// server's local and remote address is picked up.
  static Future<void> watch(
    ApiService? Function() api, {
    Duration firstPause = const Duration(seconds: 30),
    int tries = 6,
  }) async {
    final session = ++_session;
    available = soonAvailable = false;
    var pause = firstPause;
    for (var i = 0; i < tries; i++) {
      await refresh(api());
      if (available || session != _session) return;
      await Future<void>.delayed(pause);
      if (session != _session) return;
      pause *= 2;
    }
  }

  static void open(BuildContext context, ApiService? api, {DiscoverTab? tab}) {
    if (api is BookOrbitApiService) DiscoverScreen.open(context, api, tab: tab);
  }

  /// Runs the shortcut when [holdId] is one of these; false leaves it to Absorb's own actions.
  static bool run(BuildContext context, String holdId, ApiService? api) {
    if (holdId != id && holdId != soonId) return false;
    open(context, api, tab: holdId == soonId ? DiscoverTab.soon : null);
    return true;
  }
}
