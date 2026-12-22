import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../main.dart' show einkModeNotifier;
import '../../screens/server_notifications_screen.dart';
import '../../services/api_service.dart';
import '../../services/bookorbit_notification_socket.dart';
import '../../services/server_notifications.dart';
import '../updates/update_notice.dart';

/// Athenaeum: server notifications arrive without an in-app pop-up. They go
/// to the notification list, and every bell on screen gives a short wiggle
/// instead. Each new arrival bumps this count.
final notificationNudges = ValueNotifier<int>(0);

void nudgeNotificationBells(ServerNotification _) => notificationNudges.value++;

/// The bell icon with its unread badge, which counts a waiting app update too. Wiggles once whenever a notification
/// arrives while it is on screen. [api] picks whose unread count it shows;
/// [fallbackCount] is used until the live feed has given one.
class NotificationBellIcon extends StatefulWidget {
  final ApiService? api;
  final int? fallbackCount;
  final bool showCount;
  final double size;
  final Color? color;

  const NotificationBellIcon({
    super.key,
    required this.api,
    this.fallbackCount,
    this.showCount = true,
    this.size = 24,
    this.color,
  });

  @override
  State<NotificationBellIcon> createState() => _NotificationBellIconState();
}

class _NotificationBellIconState extends State<NotificationBellIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _wiggle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    notificationNudges.addListener(_nudge);
  }

  @override
  void dispose() {
    notificationNudges.removeListener(_nudge);
    _wiggle.dispose();
    super.dispose();
  }

  void _nudge() {
    if (!mounted || einkModeNotifier.value || MediaQuery.disableAnimationsOf(context)) return;
    _wiggle.forward(from: 0);
  }

  // A swing that fades out: three back-and-forths, smaller each time.
  static double _angle(double t) => 0.3 * math.sin(t * 3 * 2 * math.pi) * (1 - t);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([BookOrbitNotificationSocket.instance.unread, UpdateNotice.instance]),
      builder: (context, _) {
        final count = (BookOrbitNotificationSocket.instance.unreadFor(widget.api) ?? widget.fallbackCount ?? 0) +
            UpdateNotice.instance.unread;
        final icon = AnimatedBuilder(
          animation: _wiggle,
          builder: (context, child) => Transform.rotate(
            angle: _wiggle.isAnimating ? _angle(_wiggle.value) : 0,
            alignment: const Alignment(0, -0.85),
            child: child,
          ),
          child: Icon(Icons.notifications_rounded, size: widget.size, color: widget.color ?? cs.onSurfaceVariant),
        );
        if (count <= 0) return icon;
        if (!widget.showCount) return Badge(smallSize: 8, child: icon);
        return Badge(
          label: Text(count > 99 ? '99+' : '$count'),
          offset: Offset(math.min(8, widget.size / 3), -4),
          child: icon,
        );
      },
    );
  }
}

/// A header button with the bell that opens the notification list.
class NotificationBellButton extends StatelessWidget {
  final ApiService? api;
  final String tooltip;
  final VoidCallback? onClosed;

  const NotificationBellButton({super.key, required this.api, required this.tooltip, this.onClosed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: NotificationBellIcon(api: api),
      onPressed: () async {
        await ServerNotificationsScreen.open(context);
        onClosed?.call();
      },
    );
  }
}
