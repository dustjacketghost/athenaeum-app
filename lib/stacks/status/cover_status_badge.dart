import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/player_settings.dart';
import '../../utils/read_status.dart';
import '../../widgets/settings_tiles.dart';
import 'reading_status.dart';

/// The reading status to show on a library cover: one saved on this phone
/// in this run wins over the one the list came with (only fetched ones don't,
/// since a refreshed list may be newer). Null when the book has none (or is
/// Unread), so the cover stays clean.
String? coverReadStatus(Map<String, dynamic> item) {
  // Only BookOrbit books have reading statuses; Audiobookshelf ones don't.
  if (item['bookOrbit'] is! Map) return null;
  final id = item['id'];
  final saved = id is String ? PhoneSavedStatus.of(id) : null;
  final status = saved ?? _listedStatus(item);
  if (status == null || status == 'unread' || !bookOrbitReadStatuses.contains(status)) return null;
  return status;
}

/// The last status saved on this phone per book, kept apart from statuses
/// only fetched, which [ReadStatusMemory] holds in the same map. A save is
/// seen by its save count going up.
class PhoneSavedStatus {
  PhoneSavedStatus._();

  static final Map<String, int> _seen = {};
  static final Map<String, String> _saved = {};
  static bool _listening = false;

  static String? of(String itemId, {String? account}) {
    if (!_listening) {
      _listening = true;
      ReadStatusMemory.known.addListener(_sync);
    }
    _sync();
    return _saved['${account ?? ReadStatusMemory.accountKey()}|$itemId'];
  }

  static void _sync() {
    final known = ReadStatusMemory.known.value;
    // A book forgotten since its save has its override dropped too, so the
    // next list shows through.
    for (final key in _saved.keys.where((key) => !known.containsKey(key)).toList()) {
      final cut = key.indexOf('|');
      final count = ReadStatusMemory.phoneSaves(key.substring(cut + 1), account: key.substring(0, cut));
      if (count == (_seen[key] ?? 0)) continue;
      _seen[key] = count;
      _saved.remove(key);
    }
    for (final MapEntry(:key, :value) in known.entries) {
      final cut = key.indexOf('|');
      final count = ReadStatusMemory.phoneSaves(key.substring(cut + 1), account: key.substring(0, cut));
      if (count == (_seen[key] ?? 0)) continue;
      _seen[key] = count;
      _saved[key] = value;
    }
  }

  @visibleForTesting
  static void clear() {
    _seen.clear();
    _saved.clear();
  }
}

/// After a bulk "not finished", moves a remembered Finished status back to
/// Reading so the cover stops showing Finished. A status saved on the phone
/// wins over a fetched one, and other statuses are left alone.
void rememberUnfinished(String itemId, {required String account}) {
  final known = ReadStatusMemory.of(itemId, account: account);
  final saved = PhoneSavedStatus.of(itemId, account: account);
  final current = saved ?? known;
  if (current == null || isFinishedStatus(current)) {
    ReadStatusMemory.remember(itemId, 'reading', account: account);
  }
}

String? _listedStatus(Map<String, dynamic> item) {
  if (item['bookOrbit'] case {'readStatus': {'status': final String status}}) return status;
  return null;
}

/// The website's cover badge: the status icon in its color on a dark circle,
/// for the top right corner of a library cover. Draws
/// nothing when the setting is off or the book has no status. [below] is the
/// cover's other top right badge, which moves down under it when it shows.
class CoverStatusBadge extends StatelessWidget {
  final Map<String, dynamic> item;
  final Widget? below;

  const CoverStatusBadge({super.key, required this.item, this.below});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ReadStatusMemory.known, PlayerSettings.settingsChanged]),
      builder: (context, _) {
        final status = coverReadStatus(item);
        if (status == null || !PlayerSettings.showStatusBadge) return below ?? const SizedBox.shrink();
        final l = AppLocalizations.of(context)!;
        final badge = Semantics(
          label: '${l.readStatusTitle}: ${readStatusLabel(l, status)}',
          excludeSemantics: true,
          child: Container(
            key: const ValueKey('cover-status-badge'),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
            child: Icon(readStatusIcon(status), size: 12, color: readStatusColor(status)),
          ),
        );
        if (below == null) return badge;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [badge, const SizedBox(height: 4), below!],
        );
      },
    );
  }
}

/// Settings > Library switch for the cover badges.
class StatusBadgeSettingTile extends StatefulWidget {
  const StatusBadgeSettingTile({super.key});

  @override
  State<StatusBadgeSettingTile> createState() => _StatusBadgeSettingTileState();
}

class _StatusBadgeSettingTileState extends State<StatusBadgeSettingTile> {
  bool _on = PlayerSettings.showStatusBadge;

  @override
  void initState() {
    super.initState();
    PlayerSettings.settingsChanged.addListener(_changed);
  }

  @override
  void dispose() {
    PlayerSettings.settingsChanged.removeListener(_changed);
    super.dispose();
  }

  /// A restored backup can change the setting while this screen is open.
  void _changed() {
    if (mounted && _on != PlayerSettings.showStatusBadge) setState(() => _on = PlayerSettings.showStatusBadge);
  }

  Future<void> _set(bool value) async {
    setState(() => _on = value);
    await PlayerSettings.setShowStatusBadge(value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SettingsSwitchTile(
      key: const ValueKey('status-badge-setting'),
      title: l.showStatusBadge,
      subtitle: _on ? l.showStatusBadgeOnSubtitle : l.showStatusBadgeOffSubtitle,
      value: _on,
      onChanged: _set,
    );
  }
}
