import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../screens/server_notifications_screen.dart';
import '../../services/api_service.dart';
import '../../services/bookorbit_notification_socket.dart';
import '../updates/update_box.dart';
import '../updates/update_bubble.dart';
import '../updates/update_notice.dart';
import 'notification_bell.dart';

/// Athenaeum: the bell in Home's header, drawn like the other small buttons
/// there. Opens the notification page, so it isn't only in Settings.
/// Takes no room for an account without server notifications, unless there is
/// an app update to tell of.
class HeaderNotificationBell extends StatefulWidget {
  const HeaderNotificationBell({super.key});

  @override
  State<HeaderNotificationBell> createState() => _HeaderNotificationBellState();
}

class _HeaderNotificationBellState extends State<HeaderNotificationBell> {
  ApiService? _api;
  bool _has = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = context.watch<AuthProvider>().apiService;
    if (identical(api, _api)) return;
    _api = api;
    _has = false;
    if (api != null) _ask(api);
  }

  Future<void> _ask(ApiService api) async {
    final has = await api.hasServerNotifications();
    if (mounted && identical(api, _api) && has != _has) setState(() => _has = has);
    if (has) await _count(api);
  }

  /// The live feed keeps the count, but it may be down or not up yet.
  Future<void> _count(ApiService api) async {
    final count = await api.unreadNotificationCount();
    if (count == null || !mounted || !identical(api, _api)) return;
    BookOrbitNotificationSocket.instance.unread.value = (api: api, count: count);
  }

  Future<void> _open() async {
    final update = UpdateNotice.instance.info;
    if (!_has) {
      if (update != null) await showUpdateBox(context, update);
      return;
    }
    final api = _api;
    await ServerNotificationsScreen.open(context);
    if (api != null) await _count(api);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: UpdateNotice.instance,
        builder: (context, _) => _has || UpdateNotice.instance.info != null
            ? UpdateBubble(child: _bell(context))
            : const SizedBox.shrink(),
      );

  Widget _bell(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shape = StadiumBorder(side: BorderSide(color: cs.onSurface.withValues(alpha: 0.08)));
    return Tooltip(
      message: AppLocalizations.of(context)!.notifications,
      child: Semantics(
        button: true,
        child: Material(
          color: cs.onSurface.withValues(alpha: 0.06),
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: _open,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: NotificationBellIcon(api: _api, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}
