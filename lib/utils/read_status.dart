import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';

/// BookOrbit's reading statuses, in the server's order.
const bookOrbitReadStatuses = [
  'unread',
  'want_to_read',
  'reading',
  'on_hold',
  'rereading',
  'read',
  'skimmed',
  'abandoned',
  'not_interested',
];

String readStatusLabel(AppLocalizations l, String s) => switch (s) {
      'want_to_read' => l.readStatusWantToRead,
      'reading' => l.readStatusReading,
      'on_hold' => l.readStatusOnHold,
      'rereading' => l.readStatusRereading,
      'read' => l.readStatusRead,
      'skimmed' => l.readStatusSkimmed,
      'abandoned' => l.readStatusAbandoned,
      'not_interested' => l.readStatusNotInterested,
      _ => l.readStatusUnread,
    };

// The website's icons (Lucide), so a status looks the same in both.
IconData readStatusIcon(String s) => switch (s) {
      'want_to_read' => LucideIcons.bookMarked,
      'reading' => LucideIcons.bookOpen,
      'on_hold' => LucideIcons.pause,
      'rereading' => LucideIcons.rotateCcw,
      'read' => LucideIcons.bookCheck,
      'skimmed' => LucideIcons.scanLine,
      'abandoned' => LucideIcons.bookX,
      'not_interested' => LucideIcons.ban,
      _ => LucideIcons.book,
    };
