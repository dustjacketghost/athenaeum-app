import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// Where a book request stands, in words and in colour. Shared by Book
/// Requests and Discover's Requested books.
String requestStatusLabel(AppLocalizations l, String status) => switch (status) {
      'pending' => l.breqStatusPending,
      'approved' => l.breqStatusApproved,
      'rejected' => l.breqStatusRejected,
      'cancelled' => l.breqStatusCancelled,
      'searching' => l.breqStatusSearching,
      'grabbed' => l.breqStatusGrabbed,
      'downloading' => l.breqStatusDownloading,
      'importing' => l.breqStatusImporting,
      'needs_review' => l.breqStatusNeedsReview,
      'available' => l.breqStatusAvailable,
      'failed' => l.breqStatusFailed,
      _ => status,
    };

Color requestStatusColor(ColorScheme cs, String status) => switch (status) {
      'pending' || 'needs_review' => Colors.orange,
      'available' => Colors.green,
      'rejected' || 'failed' => cs.error,
      'cancelled' => cs.onSurfaceVariant,
      _ => cs.primary,
    };
