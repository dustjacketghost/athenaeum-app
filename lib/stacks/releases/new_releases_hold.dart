import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import 'new_releases_screen.dart';

/// Athenaeum: New Releases as a nav-tab hold shortcut. Whether the account can
/// open it is a server check, so it is remembered here for the synchronous
/// availability test the hold menu and the settings dropdown use.
class StacksNewReleasesHold {
  static const id = 'newReleases';
  static const label = 'New Releases';
  static const icon = Icons.new_releases_outlined;

  static bool available = false;

  static Future<bool> refresh(ApiService? api) async {
    available = api is BookOrbitApiService && await api.stacksNewReleasesAvailable();
    return available;
  }

  static void open(BuildContext context, ApiService? api) {
    if (api is BookOrbitApiService) NewReleasesScreen.open(context, api);
  }
}
