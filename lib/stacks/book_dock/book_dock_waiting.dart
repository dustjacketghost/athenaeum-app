import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';

/// Athenaeum: whether the account has Book Dock and how many files wait in it,
/// for the places that lead there. Call [refresh] where one comes on screen;
/// the Book Dock page keeps the count right while it is open.
abstract final class BookDockWaiting {
  static final ValueNotifier<({bool available, int? count})> state = ValueNotifier((available: false, count: null));

  static int _latest = 0;
  static ApiService? _api;

  /// Only the newest call may answer: after an account switch the old
  /// account's answer can come last.
  static Future<void> refresh(ApiService? api) async {
    final call = ++_latest;
    if (!identical(api, _api)) {
      _api = api;
      state.value = (available: false, count: null);
    }
    if (api is! BookOrbitApiService) return;
    final available = await api.stacksBookDockAvailable();
    if (call != _latest) return;
    state.value = (available: available, count: available ? state.value.count : null);
    if (!available) return;
    final counts = await api.stacksBookDockCounts();
    if (call == _latest && counts != null) state.value = (available: true, count: counts.total);
  }

  /// A count the Book Dock page just read.
  static void seen(ApiService api, int count) {
    _latest++;
    _api = api;
    state.value = (available: true, count: count);
  }
}
