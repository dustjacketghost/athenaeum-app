import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../services/api_service.dart';
import '../../services/scoped_prefs.dart';
import 'personal_rating.dart';
import 'personal_rating_card.dart';

/// Books that finished by playing to the end and still wait for their
/// "How was it?" question, kept per account so a finish heard with the
/// screen off is asked about the next time the app is open.
abstract class FinishedRatingStore {
  Future<List<String>> read();
  Future<void> write(List<String> entries);
}

class PrefsFinishedRatingStore implements FinishedRatingStore {
  static const _key = 'stacks_rating_asks';
  const PrefsFinishedRatingStore();

  @override
  Future<List<String>> read() => ScopedPrefs.getStringList(_key);
  @override
  Future<void> write(List<String> entries) => ScopedPrefs.setStringList(_key, entries);
}

/// Asks "Finished! How was <title>?" for a book that played to its end, the
/// same question Mark Finished asks. Only BookOrbit books are asked about,
/// only once each, and only while the app is on screen.
class FinishedRatingAsker {
  /// A finish older than this is no longer asked about.
  static const keepFor = Duration(days: 7);
  static const _maxWaiting = 5;

  final FinishedRatingStore store;
  final bool Function() onScreen;
  final BuildContext? Function() context;

  /// Null while ratings can't be reached (not BookOrbit, or offline).
  final RatingClient? Function() client;
  final Future<String> Function(String bookId) title;

  /// Lets the player close its full screen view before the sheet opens.
  final Duration settle;
  final DateTime Function() clock;
  final Future<void> Function(BuildContext context, PersonalRatingController controller, String title) ask;

  FinishedRatingAsker({
    required this.store,
    required this.onScreen,
    required this.context,
    required this.client,
    required this.title,
    this.settle = const Duration(seconds: 2),
    DateTime Function()? clock,
    this.ask = askForRatingAfterFinish,
  }) : clock = clock ?? DateTime.now;

  Future<void>? _running;

  /// [key] is the player's finished item: a book id, or a podcast episode's
  /// "item-episode" key, which has nothing to rate.
  Future<void> finished(String key) async {
    if (int.tryParse(key) == null) return;
    final waiting = (await _waiting()).where((e) => e.id != key).toList()
      ..add((id: key, at: clock()));
    await _save(waiting.length > _maxWaiting ? waiting.sublist(waiting.length - _maxWaiting) : waiting);
    await askWaiting();
  }

  /// Asks about each waiting book in turn. One run at a time; a call while
  /// one runs joins it.
  Future<void> askWaiting() => _running ??= _askWaiting().whenComplete(() => _running = null);

  Future<void> _askWaiting() async {
    await Future<void>.delayed(settle);
    final asked = <String>{};
    while (onScreen()) {
      final waiting = (await _waiting()).where((e) => !asked.contains(e.id));
      if (waiting.isEmpty) return;
      final bookId = waiting.first.id;
      final ratings = client();
      if (ratings == null) return;
      final rating = PersonalRatingController(client: ratings, bookId: int.parse(bookId));
      await rating.ready;
      // Unreachable for now: kept for the next time the app comes back.
      if (rating.failed) return;
      final name = rating.shown == null ? await title(bookId) : '';
      if (!(context()?.mounted ?? false) || !onScreen()) return;
      asked.add(bookId);
      await _save((await _waiting()).where((e) => e.id != bookId).toList());
      if (rating.shown != null) continue;
      final shown = context();
      if (shown == null || !shown.mounted) return;
      try {
        await ask(shown, rating, name);
      } catch (e) {
        debugPrint('[Stacks] finished rating ask: $e');
      }
    }
  }

  Future<List<({String id, DateTime at})>> _waiting() async {
    final now = clock();
    final out = <({String id, DateTime at})>[];
    for (final entry in await store.read()) {
      final parts = entry.split('|');
      final at = parts.length == 2 ? int.tryParse(parts[1]) : null;
      if (at == null) continue;
      final when = DateTime.fromMillisecondsSinceEpoch(at);
      if (now.difference(when) <= keepFor) out.add((id: parts[0], at: when));
    }
    return out;
  }

  Future<void> _save(List<({String id, DateTime at})> waiting) =>
      store.write([for (final e in waiting) '${e.id}|${e.at.millisecondsSinceEpoch}']);
}

/// Dawson's Stacks: the app-wide [FinishedRatingAsker], told by the player
/// when a book plays to its end and by the app when it comes back on screen.
class FinishedRatingOffer with WidgetsBindingObserver {
  FinishedRatingOffer._();
  static final FinishedRatingOffer instance = FinishedRatingOffer._();

  bool _started = false;

  final asker = FinishedRatingAsker(
    store: const PrefsFinishedRatingStore(),
    onScreen: () => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    context: () => rootNavigatorKey.currentContext,
    client: _client,
    title: _title,
  );

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
  }

  void finished(String key) => unawaited(asker.finished(key).catchError((Object e) {
        debugPrint('[Stacks] finished rating: $e');
      }));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(asker.askWaiting().catchError((Object e) {
      debugPrint('[Stacks] finished rating: $e');
    }));
  }

  static BookOrbitApiService? _api() {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final api = ctx.read<AuthProvider>().apiService;
    if (api is! BookOrbitApiService || ctx.read<LibraryProvider>().isOffline) return null;
    return api;
  }

  static RatingClient? _client() {
    final api = _api();
    return api == null ? null : BookOrbitRatingClient(api);
  }

  static Future<String> _title(String bookId) async {
    try {
      final item = await _api()?.getLibraryItem(bookId);
      final title = ((item?['media'] as Map?)?['metadata'] as Map?)?['title'];
      return title is String ? title : '';
    } catch (_) {
      return '';
    }
  }
}
