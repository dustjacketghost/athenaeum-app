import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../services/server_notifications.dart';
import '../../services/update_checker_service.dart' show UpdateInfo;
import '../../widgets/absorb_page_header.dart';
import '../../widgets/expressive.dart';
import '../updates/update_box.dart';
import '../updates/update_notice.dart';
import 'notification_filters.dart';

/// Athenaeum: the notification page as an inbox. Flat rows with one line of
/// text each, and a floating pill of icons at the bottom that filters them.
/// The screen that holds it keeps the list and talks to the server.
class NotificationInbox extends StatefulWidget {
  final List<ServerNotification> items;
  final int unread;
  final bool hasMore;
  final bool loading;
  final bool failed;

  /// Loads the next page. False when nothing new came.
  final Future<bool> Function() onLoadMore;
  final Future<void> Function() onRefresh;
  final ValueChanged<ServerNotification> onOpen;
  final ValueChanged<ServerNotification> onDismiss;
  final VoidCallback onMarkAllRead;
  final VoidCallback onClearAll;
  final VoidCallback onSettings;

  const NotificationInbox({
    super.key,
    required this.items,
    required this.unread,
    required this.hasMore,
    required this.loading,
    required this.failed,
    required this.onLoadMore,
    required this.onRefresh,
    required this.onOpen,
    required this.onDismiss,
    required this.onMarkAllRead,
    required this.onClearAll,
    required this.onSettings,
  });

  @override
  State<NotificationInbox> createState() => _NotificationInboxState();
}

class _NotificationInboxState extends State<NotificationInbox> {
  final _scroll = ScrollController();
  NotificationFilter _filter = NotificationFilter.all;
  final _expanded = <int>{};

  /// Rows read while Unread is on. They stay until the filter changes, so a
  /// row doesn't vanish from under the finger that opened it.
  final _justRead = <int>{};
  bool _loadingMore = false;
  bool _stalled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _topUpAfterFrame();
  }

  @override
  void didUpdateWidget(NotificationInbox old) {
    super.didUpdateWidget(old);
    _topUpAfterFrame();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    _stalled = false;
    _topUp();
  }

  void _topUpAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) => _topUp());

  /// The server only pages the whole list, so a filter that matches little
  /// keeps asking for more until its rows reach past the screen.
  Future<void> _topUp() async {
    if (!mounted || _loadingMore || _stalled || widget.loading || !widget.hasMore) return;
    if (_scroll.hasClients && _scroll.position.extentAfter > 400) return;
    setState(() => _loadingMore = true);
    final more = await widget.onLoadMore();
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      _stalled = !more;
    });
    if (more) _topUpAfterFrame();
  }

  void _pick(NotificationFilter filter) {
    if (filter == _filter) return;
    setState(() {
      _filter = filter;
      _justRead.clear();
      _stalled = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _topUpAfterFrame();
  }

  void _toggle(ServerNotification n) =>
      setState(() => _expanded.contains(n.id) ? _expanded.remove(n.id) : _expanded.add(n.id));

  void _open(ServerNotification n) {
    if (!n.read && _filter == NotificationFilter.unread) _justRead.add(n.id);
    // With nowhere to go, a tap shows the whole text instead.
    if (n.link == null) _toggle(n);
    widget.onOpen(n);
  }

  bool _shows(ServerNotification n) =>
      _filter.matches(n) || (_filter == NotificationFilter.unread && _justRead.contains(n.id));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final shown = [
      for (final n in widget.items)
        if (_shows(n)) n,
    ];
    final searching = widget.hasMore && !_stalled;
    final update = switch (_filter) {
      NotificationFilter.all => UpdateNotice.instance.info,
      NotificationFilter.unread when !UpdateNotice.instance.read => UpdateNotice.instance.info,
      _ => null,
    };
    final top = update == null ? 0 : 1;

    return SafeArea(
      child: Stack(children: [
        Column(children: [
          _header(cs, l),
          const SizedBox(height: 8),
          if (widget.loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () {
                _stalled = false;
                return widget.onRefresh();
              },
              child: shown.isEmpty && update == null && !widget.loading && !searching
                  ? _empty(cs, l)
                  : ListView.separated(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: top + shown.length + (searching && !widget.loading ? 1 : 0),
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, indent: 72, color: cs.outlineVariant.withValues(alpha: 0.35)),
                      itemBuilder: (context, index) {
                        if (index < top) return _updateRow(cs, update!);
                        final i = index - top;
                        if (i >= shown.length) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                                child: SizedBox(width: 20, height: 20, child: AdaptiveSpinner(strokeWidth: 2))),
                          );
                        }
                        final n = shown[i];
                        return Dismissible(
                          key: ValueKey('notification-${n.id}'),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => widget.onDismiss(n),
                          background: _swipeBackground(cs),
                          child: _InboxRow(
                            notification: n,
                            expanded: _expanded.contains(n.id),
                            onTap: () => _open(n),
                            onLongPress: () => _toggle(n),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ]),
        Positioned(
          left: 16,
          right: 16,
          bottom: 14,
          child: Center(
            child: NotificationFilterPill(
              selected: _filter,
              unread: {
                if (UpdateNotice.instance.unread > 0) NotificationFilter.unread,
                for (final f in NotificationFilter.values)
                  if (f != NotificationFilter.all && widget.items.any((n) => !n.read && f.matches(n))) f,
              },
              onPick: _pick,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _swipeBackground(ColorScheme cs) => Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 20),
        color: cs.errorContainer,
        child: Icon(Icons.delete_outline_rounded, color: cs.onErrorContainer),
      );

  /// A new version of the app, above what the server sent until it is
  /// installed or swiped away.
  Widget _updateRow(ColorScheme cs, UpdateInfo info) => Dismissible(
        key: ValueKey('update-${info.latestVersion}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => UpdateNotice.instance.dismiss(),
        background: _swipeBackground(cs),
        child: _InboxRow(
          notification: ServerNotification(
            id: -1,
            type: 'app_update',
            title: 'Update ready',
            message: '${describeVersion(info.latestVersion)}. Tap to install.',
            read: UpdateNotice.instance.read,
            updatedAt: info.publishedAt,
          ),
          icon: Icons.system_update_rounded,
          expanded: false,
          onTap: () {
            UpdateNotice.instance.markRead();
            installUpdate(context, info);
          },
        ),
      );

  Widget _header(ColorScheme cs, AppLocalizations l) {
    Widget button(IconData icon, String tooltip, VoidCallback? onPressed) => IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          iconSize: 22,
          color: cs.onSurfaceVariant,
          icon: Icon(icon),
          onPressed: onPressed,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
      child: Row(children: [
        Expanded(
          child: AbsorbPageHeader(
            title: l.notifications,
            padding: EdgeInsets.zero,
            trailing: widget.unread <= 0
                ? null
                : Semantics(
                    label: l.boNotificationsUnread(widget.unread),
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(12)),
                      child: Text(widget.unread > 99 ? '99+' : '${widget.unread}',
                          style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                  ),
          ),
        ),
        button(Icons.done_all_rounded, l.boNotificationsMarkAllRead,
            widget.unread > 0 || widget.items.any((n) => !n.read) ? widget.onMarkAllRead : null),
        button(Icons.delete_sweep_rounded, l.boNotificationsClearAll, widget.items.isEmpty && UpdateNotice.instance.info == null ? null : widget.onClearAll),
        button(Icons.tune_rounded, l.boNotificationsSettings, widget.onSettings),
        button(Icons.close_rounded, MaterialLocalizations.of(context).closeButtonTooltip,
            () => Navigator.maybePop(context)),
      ]),
    );
  }

  Widget _empty(ColorScheme cs, AppLocalizations l) {
    final filtered = widget.items.isNotEmpty;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Icon(
            widget.failed
                ? Icons.cloud_off_rounded
                : filtered
                    ? _filter.icon
                    : Icons.notifications_none_rounded,
            size: 40,
            color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
        const SizedBox(height: 12),
        Center(
          child: Text(
            widget.failed
                ? l.boNotificationsLoadFailed
                : filtered
                    ? 'Nothing here'
                    : l.boNotificationsEmpty,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
          ),
        ),
      ],
    );
  }
}

/// "4m", "3h", "2d", then the date.
String notificationAge(AppLocalizations l, DateTime? when, String locale, {DateTime? now}) {
  if (when == null) return '';
  final age = (now ?? DateTime.now()).difference(when);
  if (age.inMinutes < 1) return l.justNow;
  if (age.inHours < 1) return '${age.inMinutes}m';
  if (age.inDays < 1) return '${age.inHours}h';
  if (age.inDays < 7) return '${age.inDays}d';
  return DateFormat.MMMd(locale).format(when);
}

class _InboxRow extends StatelessWidget {
  final ServerNotification notification;
  final IconData? icon;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _InboxRow({
    required this.notification,
    this.icon,
    required this.expanded,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context)!;
    final n = notification;
    final color = switch (n.severity) {
      NotificationSeverity.success => cs.primary,
      NotificationSeverity.warning => Colors.amber.shade700,
      NotificationSeverity.error => cs.error,
    };
    final age = notificationAge(l, n.when, Localizations.localeOf(context).toString());
    final overflow = expanded ? TextOverflow.visible : TextOverflow.ellipsis;

    return Material(
      color: n.read ? Colors.transparent : cs.primary.withValues(alpha: 0.05),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: expanded ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
                child: Icon(icon ?? notificationIcon(n), size: 20, color: color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(n.title,
                          maxLines: expanded ? null : 1,
                          overflow: overflow,
                          style: tt.bodyMedium?.copyWith(fontWeight: n.read ? FontWeight.w500 : FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [if (n.count > 1 && !expanded) '${n.count}×', age].where((s) => s.isNotEmpty).join(' · '),
                        style: tt.labelSmall?.copyWith(
                          color: n.read ? cs.onSurfaceVariant.withValues(alpha: 0.7) : cs.primary,
                          fontWeight: n.read ? FontWeight.w500 : FontWeight.w700,
                        ),
                      ),
                    ),
                  ]),
                  if (n.message != null || !n.read) ...[
                    const SizedBox(height: 2),
                    Row(children: [
                      Expanded(
                        child: Text(n.message ?? '',
                            maxLines: expanded ? null : 1,
                            overflow: overflow,
                            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      ),
                      if (!n.read)
                        Container(
                          margin: const EdgeInsetsDirectional.only(start: 8),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                        ),
                    ]),
                  ],
                  if (expanded && n.count > 1) ...[
                    const SizedBox(height: 4),
                    Text(l.boNotificationsOccurrences(n.count),
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One floating pill of icons, where the Library has its own. The chosen one
/// opens up to show its name; a dot marks filters with something unread.
class NotificationFilterPill extends StatelessWidget {
  final NotificationFilter selected;
  final Set<NotificationFilter> unread;
  final ValueChanged<NotificationFilter> onPick;

  const NotificationFilterPill({super.key, required this.selected, required this.unread, required this.onPick});

  static const _slot = 38.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh.withValues(alpha: 0.97),
      elevation: 6,
      shadowColor: Colors.black,
      clipBehavior: Clip.antiAlias,
      shape: StadiumBorder(side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.35))),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: LayoutBuilder(builder: (context, box) {
          final others = NotificationFilter.values.length - 1;
          // The name gets what the icons leave, and the icons close up on a
          // narrow phone before the name is cut.
          final slot = math.min(_slot, math.max(28.0, (box.maxWidth - 116) / others));
          return Row(mainAxisSize: MainAxisSize.min, children: [
            for (final f in NotificationFilter.values)
              if (f == selected)
                Flexible(child: _chosen(cs, f))
              else
                SizedBox(width: slot, child: _other(cs, f)),
          ]);
        }),
      ),
    );
  }

  Widget _chosen(ColorScheme cs, NotificationFilter f) => Semantics(
        button: true,
        selected: true,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(f.icon, size: 18, color: cs.onSecondaryContainer),
            const SizedBox(width: 6),
            Flexible(
              child: Text(f.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSecondaryContainer)),
            ),
          ]),
        ),
      );

  Widget _other(ColorScheme cs, NotificationFilter f) => Tooltip(
        message: f.label,
        child: Semantics(
          button: true,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => onPick(f),
            child: SizedBox(
              height: 40,
              child: Center(
                child: Badge(
                  isLabelVisible: unread.contains(f),
                  smallSize: 7,
                  backgroundColor: cs.primary,
                  child: Icon(f.icon, size: 19, color: cs.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
      );
}
