import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/player_settings.dart';
import '../../utils/read_status.dart';
import '../../widgets/settings_tiles.dart';
import 'reading_status.dart';

/// The reading status to show on a library cover: one set on this phone
/// since the list loaded wins over the one the list came with. Null when the
/// book has none (or is Unread), so the cover stays clean.
String? coverReadStatus(Map<String, dynamic> item) {
  final id = item['id'];
  final saved = id is String ? ReadStatusMemory.of(id) : null;
  final listed = ((item['bookOrbit'] as Map?)?['readStatus'] as Map?)?['status'];
  final status = saved ?? (listed is String ? listed : null);
  if (status == null || status == 'unread') return null;
  return status;
}

/// A small round badge in the status's own color, for the top right corner
/// of a library cover. Matches the tag on the book details cover. Draws
/// nothing when the setting is off or the book has no status. [below] is the
/// cover's other top right badge, which moves down under it when it shows.
class CoverStatusBadge extends StatelessWidget {
  final Map<String, dynamic> item;
  final Widget? below;

  const CoverStatusBadge({super.key, required this.item, this.below});

  static const double size = 20;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, String>>(
      valueListenable: ReadStatusMemory.known,
      builder: (context, _, _) {
        final status = coverReadStatus(item);
        if (status == null || !PlayerSettings.showStatusBadge) return below ?? const SizedBox.shrink();
        final l = AppLocalizations.of(context)!;
        final badge = Semantics(
          label: '${l.readStatusTitle}: ${readStatusLabel(l, status)}',
          excludeSemantics: true,
          child: Container(
            key: const ValueKey('cover-status-badge'),
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: readStatusColor(status).withValues(alpha: 0.95),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black.withValues(alpha: 0.35), width: 0.8),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 3, offset: Offset(0, 1))],
            ),
            child: Icon(readStatusIcon(status), size: 13, color: const Color(0xFF1B1514)),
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
