import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_player_service.dart';
import '../../services/ebook_cache.dart';
import '../../services/progress_sync_service.dart';
import '../../services/scoped_prefs.dart';
import '../../widgets/overlay_toast.dart';
import '../site_icons.dart';
import 'listening_help.dart';
import 'listening_spot.dart';

/// How long away from a book before "Where was I?" is offered.
const Duration whereWasIGap = Duration(days: 3);

/// Whether to offer "Where was I?" for a book last heard at [lastHeardMs]
/// and now [position] seconds in: only after a real break, and not at the
/// very start.
bool shouldOfferWhereWasI({required int? lastHeardMs, required DateTime now, required double position}) {
  if (lastHeardMs == null || lastHeardMs <= 0 || position < 120) return false;
  return now.difference(DateTime.fromMillisecondsSinceEpoch(lastHeardMs)) >= whereWasIGap;
}

/// The book's title and EPUB, when [item] has one to recap from.
({String title, Map<String, dynamic> ebook})? whereWasIBook(Map<String, dynamic>? item) {
  final ebook = resolveEbookFile(item);
  if (ebook == null || ebookExtFromFile(ebook) != '.epub') return null;
  final title = ((item?['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
  return (title: title, ebook: ebook);
}

String _heardKey(String itemId) => 'stacks_last_heard_$itemId';

/// When [itemId] was last heard on this phone, else when its progress was
/// last saved.
Future<int?> lastHeardAt(String itemId) async =>
    await ScopedPrefs.getInt(_heardKey(itemId)) ?? await ProgressSyncService().getSavedTimestamp(itemId);

Future<void> saveHeardAt(String itemId, int atMs) => ScopedPrefs.setInt(_heardKey(itemId), atMs);

/// Keeps when each audiobook was last heard and notices one starting again
/// after a break. Told about the player by [onPlayer].
class WhereWasITracker {
  final Future<int?> Function(String itemId) lastHeard;
  final Future<void> Function(String itemId, int atMs) saveHeard;
  final Future<void> Function(String itemId, DateTime lastHeard) offer;

  WhereWasITracker({required this.lastHeard, required this.saveHeard, required this.offer});

  String? _item;
  bool _wasPlaying = false;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  /// The player now holds [itemId] (null for none or a podcast), [playing]
  /// or not, at [position] seconds. Returns the check started when playing
  /// began, for tests to wait on.
  Future<void>? onPlayer(String? itemId, bool playing, double position, DateTime now) {
    if (itemId != _item) {
      _item = itemId;
      _wasPlaying = false;
    }
    if (itemId == null) return null;
    Future<void>? started;
    if (playing && !_wasPlaying) {
      _lastSave = now;
      started = _startedPlaying(itemId, position, now);
    } else if ((playing && now.difference(_lastSave) > const Duration(minutes: 1)) || (!playing && _wasPlaying)) {
      _lastSave = now;
      saveHeard(itemId, now.millisecondsSinceEpoch);
    }
    _wasPlaying = playing;
    return started;
  }

  Future<void> _startedPlaying(String itemId, double position, DateTime now) async {
    final last = await lastHeard(itemId);
    await saveHeard(itemId, now.millisecondsSinceEpoch);
    if (!shouldOfferWhereWasI(lastHeardMs: last, now: now, position: position)) return;
    try {
      await offer(itemId, DateTime.fromMillisecondsSinceEpoch(last!));
    } catch (e) {
      debugPrint('[WhereWasI] $itemId: could not offer a recap: $e');
    }
  }
}

/// Dawson's Stacks: when an audiobook starts again after a few days away, a
/// toast offers "Where was I?", which opens Listening help on a recap of
/// where the listener stopped.
class WhereWasI {
  WhereWasI._();
  static final WhereWasI instance = WhereWasI._();

  bool _started = false;
  final _tracker = WhereWasITracker(lastHeard: lastHeardAt, saveHeard: saveHeardAt, offer: _offer);

  void start() {
    if (_started) return;
    _started = true;
    AudioPlayerService().addListener(_onPlayer);
  }

  void _onPlayer() {
    final p = AudioPlayerService();
    final id = p.hasBook && p.currentEpisodeId == null ? p.currentItemId : null;
    _tracker.onPlayer(id, p.isPlaying, p.position.inMilliseconds / 1000.0, DateTime.now());
  }

  static Future<void> _offer(String itemId, DateTime lastHeard) async {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final api = ctx.read<AuthProvider>().apiService;
    if (api is! BookOrbitApiService) return;
    await offerWhereWasI(
      itemId: itemId,
      lastHeard: lastHeard,
      now: DateTime.now(),
      item: () => api.getLibraryItem(itemId),
      info: () => BookOrbitListeningHelpClient(api).info(),
      context: () => rootNavigatorKey.currentContext,
      open: launchListeningHelp,
    );
  }
}

/// Shows the "Where was I?" toast for [itemId] when listening help can answer
/// for it; tapping it opens [open] on a recap of where the listener stopped.
Future<void> offerWhereWasI({
  required String itemId,
  required DateTime lastHeard,
  required DateTime now,
  required Future<Map<String, dynamic>?> Function() item,
  required Future<ListeningHelpInfo?> Function() info,
  required BuildContext? Function() context,
  required Future<void> Function(BuildContext context,
          {required String itemId, required String title, required Map<String, dynamic>? ebookFile, ListeningAsk? autoAsk})
      open,
}) async {
  final book = whereWasIBook(await item());
  if (book == null) return;
  final help = await info();
  if (help == null || !help.enabled) return;
  final shown = context();
  if (shown == null || !shown.mounted) return;
  final days = now.difference(lastHeard).inDays;
  showOverlayToast(shown, "It's been $days days. Tap for where you left off.", icon: SiteIcons.scrollText,
      onTap: () {
    final ctx = context();
    if (ctx == null) return;
    open(ctx, itemId: itemId, title: book.title, ebookFile: book.ebook, autoAsk: ListeningAsk.whatHappened);
  });
}
