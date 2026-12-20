/// Achievement unlocks on the phone: the medal's name and what it was for in
/// the notification itself, and a tap that opens that medal rather than the
/// notification list. BookOrbit's notification only carries the name, so the
/// description comes from the achievement list.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../screens/achievements_screen.dart';
import '../../services/achievements.dart';
import '../../services/api_service.dart';
import '../../services/server_notifications.dart';
import '../../services/user_account_service.dart';

const achievementUnlockedType = 'achievement_unlocked';

/// The achievement a notification is about, when it is an unlock.
String? achievementKeyOf(ServerNotification n) {
  if (n.type != achievementUnlockedType) return null;
  final key = n.meta['achievementKey'];
  return key is String && key.isNotEmpty ? key : null;
}

/// The tier set or single medal that holds [key], to open its sheet.
AchievementEntry? achievementEntryFor(AchievementCatalogue catalogue, String key) {
  for (final e in catalogue.entries) {
    if (e.tiers.any((t) => t.key == key)) return e;
  }
  return null;
}

Achievement? _find(AchievementCatalogue catalogue, String key) {
  for (final a in catalogue.achievements) {
    if (a.key == key) return a;
  }
  return null;
}

/// The achievement list, fresh, when [notes] hold an unlock to describe.
Future<AchievementCatalogue?> unlockCatalogue(ApiService api, Iterable<ServerNotification> notes) async =>
    notes.any((n) => achievementKeyOf(n) != null) ? api.achievements(fresh: true) : null;

/// [plain] with the whole of [body] shown when the notification is expanded.
NotificationDetails achievementDetails(NotificationDetails plain, String body) {
  final a = plain.android;
  return NotificationDetails(
    android: a == null
        ? null
        : AndroidNotificationDetails(
            a.channelId,
            a.channelName,
            channelDescription: a.channelDescription,
            icon: a.icon,
            importance: a.importance,
            priority: a.priority,
            styleInformation: BigTextStyleInformation(body),
          ),
    iOS: plain.iOS,
  );
}

/// What a tap on [n]'s phone notification opens.
String phonePayloadFor(ServerNotification n) {
  final key = achievementKeyOf(n);
  return key == null ? 'bonotif' : AchievementTap(n.id, key, UserAccountService().activeScopeKey).payload;
}

/// Marks the unlock read and opens its medal. False while no account is
/// signed in yet, so the caller can try again once the app is up.
bool openAchievementTap(BuildContext context, AchievementTap tap) {
  final ApiService? api;
  try {
    api = context.read<AuthProvider>().apiService;
  } catch (_) {
    return false;
  }
  if (api == null) return false;
  // A tap left over from another account would mark one of this account's
  // notifications read under the same number.
  if (tap.scope == UserAccountService().activeScopeKey) unawaited(api.markNotificationRead(tap.notificationId));
  unawaited(AchievementsScreen.open(context, focusKey: tap.key));
  return true;
}

/// The in-app pop-up for an unlock opens its medal. False for anything else.
bool openAchievementToast(NavigatorState navigator, ServerNotification n) {
  final key = achievementKeyOf(n);
  if (key == null) return false;
  return openAchievementTap(navigator.context, AchievementTap(n.id, key, UserAccountService().activeScopeKey));
}

/// What the phone shows for an unlock, or null to show the notification as
/// it came (not an unlock, or the medal couldn't be looked up).
({String title, String body})? achievementPhoneText(ServerNotification n, AchievementCatalogue? catalogue) {
  final key = achievementKeyOf(n);
  if (key == null || catalogue == null) return null;
  final a = _find(catalogue, key);
  if (a == null || a.description.trim().isEmpty) return null;
  final name = a.name.trim().isNotEmpty ? a.name.trim() : (n.message ?? '').trim();
  final book = a.contextBookTitle;
  return (
    title: name.isEmpty ? 'Achievement Unlocked!' : 'Achievement Unlocked: $name',
    body: book == null ? a.description.trim() : '${a.description.trim()}\n$book',
  );
}

/// Tap payloads for unlock notifications: the server row to mark read, the
/// medal to open, and the account the row belongs to.
class AchievementTap {
  static const _prefix = 'bonotif:achievement:';

  final int notificationId;
  final String key;
  final String scope;
  const AchievementTap(this.notificationId, this.key, [this.scope = '']);

  String get payload => '$_prefix$notificationId:$key:${Uri.encodeComponent(scope)}';

  static AchievementTap? parse(String? payload) {
    if (payload == null || !payload.startsWith(_prefix)) return null;
    final parts = payload.substring(_prefix.length).split(':');
    if (parts.length != 3 || parts[1].isEmpty) return null;
    final id = int.tryParse(parts[0]);
    if (id == null) return null;
    try {
      return AchievementTap(id, parts[1], Uri.decodeComponent(parts[2]));
    } on FormatException {
      return null;
    }
  }
}
