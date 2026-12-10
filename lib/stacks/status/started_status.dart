import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';
import 'cover_status_badge.dart';
import 'reading_status.dart';

/// BookOrbit moves a book to Reading by itself once a little of it has been
/// listened to, but the app only learns a book's status when it loads it.
/// After each saved listening position, a book the app has as not started
/// (or hasn't loaded) is asked about again, at most once per [gap], so the
/// Status button, covers and book details catch up while it plays.
class StartedStatusCheck {
  StartedStatusCheck._();

  static const gap = Duration(seconds: 30);
  static const _notStarted = {'unread', 'want_to_read', 'not_interested', 'abandoned'};

  static final Map<String, DateTime> _lastAsked = {};

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// [account] is the one the position was saved for, taken before the
  /// save, since the active account can change while it runs.
  static Future<void> afterListening(BookOrbitApiService api, String bookId, {String? account}) async {
    final active = ReadStatusMemory.accountKey();
    account ??= active;
    // The app's copy of a book's details is not kept per account, so a look
    // after a switch could hand this account's status to the next one.
    if (account != active) return;
    final known = ReadStatusMemory.of(bookId, account: account);
    if (known != null && !_notStarted.contains(known)) return;
    final key = '$account|$bookId';
    final now = clock();
    final last = _lastAsked[key];
    if (last != null && now.difference(last) < gap) return;
    _lastAsked[key] = now;
    final savesBefore = ReadStatusMemory.saves(bookId, account: account);
    try {
      final status = await api.stacksReadStatus(bookId, fresh: true);
      if (ReadStatusMemory.saves(bookId, account: account) != savesBefore || status == known) return;
      // A status picked on this phone wins on covers over a fetched one, so
      // the server's newer status has to replace it the same way.
      final phoneSaved = PhoneSavedStatus.of(bookId, account: account);
      final replacesPhonePick = phoneSaved != null && phoneSaved != status;
      ReadStatusMemory.remember(bookId, status, account: account, fetched: !replacesPhonePick, fresh: true);
    } catch (e) {
      debugPrint('[Stacks] started status $bookId: $e');
    }
  }

  @visibleForTesting
  static void clear() {
    _lastAsked.clear();
    clock = DateTime.now;
  }
}
