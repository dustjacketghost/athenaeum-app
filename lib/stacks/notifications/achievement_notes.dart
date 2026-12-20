/// Achievement unlocks on the phone: the medal's name and what it was for in
/// the notification itself, and a tap that opens that medal rather than the
/// notification list. BookOrbit's notification only carries the name, so the
/// description comes from the achievement list.
library;

import '../../services/achievements.dart';
import '../../services/server_notifications.dart';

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

/// Tap payloads for unlock notifications: the server row to mark read and
/// the medal to open.
class AchievementTap {
  static const _prefix = 'bonotif:achievement:';

  final int notificationId;
  final String key;
  const AchievementTap(this.notificationId, this.key);

  String get payload => '$_prefix$notificationId:$key';

  static AchievementTap? parse(String? payload) {
    if (payload == null || !payload.startsWith(_prefix)) return null;
    final rest = payload.substring(_prefix.length);
    final split = rest.indexOf(':');
    if (split <= 0 || split == rest.length - 1) return null;
    final id = int.tryParse(rest.substring(0, split));
    if (id == null) return null;
    return AchievementTap(id, rest.substring(split + 1));
  }
}
