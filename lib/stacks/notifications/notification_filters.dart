import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../screens/server_notifications_screen.dart' show notificationCategoryIcon;
import '../../services/server_notifications.dart';
import '../site_icons.dart';

/// Notifications that wait for someone to decide or fix something, read or
/// not: opening one doesn't settle it.
const _needsYouTypes = {
  'explicit_needs_review',
  'book_dock_finalized_with_errors',
  'book_dock_digest_needs_review',
  'book_request_submitted',
  'book_request_needs_review',
  'book_request_needs_release',
  'read_aloud_needs_review',
  'read_aloud_review_expiring',
  'story_guides_imported_needs_review',
};

/// The filters of the notification page's floating pill. Every notification
/// belongs to exactly one of the kinds after [needsYou]; one of a category
/// this app doesn't know yet counts as [library].
enum NotificationFilter {
  all('All', Icons.inbox_rounded),
  unread('Unread', Icons.notifications_active_rounded),
  needsYou('Needs you', Icons.error_outline_rounded),
  library('Library', Icons.library_books_rounded),
  bookDock('Book Dock', LucideIcons.packageOpen),
  requests('Requests', SiteIcons.bookPlus),
  guides('Guides', Icons.auto_stories_rounded),
  awards('Awards', Icons.emoji_events_rounded);

  final String label;
  final IconData icon;
  const NotificationFilter(this.label, this.icon);

  bool matches(ServerNotification n) => switch (this) {
        all => true,
        unread => !n.read,
        needsYou => _needsYouTypes.contains(n.type),
        _ => kindOf(n) == this,
      };

  static NotificationFilter kindOf(ServerNotification n) => switch (n.category) {
        'bookDock' => bookDock,
        'bookRequests' => requests,
        'storyGuides' || 'readAloud' || 'aiAllowance' => guides,
        'achievements' => awards,
        _ => library,
      };
}

IconData notificationIcon(ServerNotification n) => switch (n.category) {
      'explicitContent' => SiteIcons.flame,
      'aiAllowance' => Icons.auto_awesome_rounded,
      final category => notificationCategoryIcon(category),
    };
