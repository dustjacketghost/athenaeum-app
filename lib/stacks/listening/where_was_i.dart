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

/// Dawson's Stacks: when an audiobook starts again after a few days away, a
/// toast offers "Where was I?", which opens Listening help on a recap of
/// where the listener stopped.
class WhereWasI {
  WhereWasI._();
  static final WhereWasI instance = WhereWasI._();

  bool _started = false;
  String? _item;
  bool _wasPlaying = false;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  static String _key(String itemId) => 'stacks_last_heard_$itemId';

  void start() {
    if (_started) return;
    _started = true;
    AudioPlayerService().addListener(_onPlayer);
  }

  void _onPlayer() {
    final p = AudioPlayerService();
    final id = p.hasBook && p.currentEpisodeId == null ? p.currentItemId : null;
    if (id != _item) {
      _item = id;
      _wasPlaying = false;
    }
    if (id == null) return;
    final playing = p.isPlaying;
    final now = DateTime.now();
    if (playing && !_wasPlaying) {
      _lastSave = now;
      _startedPlaying(id, p.position.inMilliseconds / 1000.0, now);
    } else if ((playing && now.difference(_lastSave) > const Duration(minutes: 1)) || (!playing && _wasPlaying)) {
      _lastSave = now;
      ScopedPrefs.setInt(_key(id), now.millisecondsSinceEpoch);
    }
    _wasPlaying = playing;
  }

  Future<void> _startedPlaying(String itemId, double position, DateTime now) async {
    var last = await ScopedPrefs.getInt(_key(itemId));
    last ??= await ProgressSyncService().getSavedTimestamp(itemId);
    await ScopedPrefs.setInt(_key(itemId), now.millisecondsSinceEpoch);
    if (!shouldOfferWhereWasI(lastHeardMs: last, now: now, position: position)) return;
    try {
      await _offer(itemId, DateTime.fromMillisecondsSinceEpoch(last));
    } catch (e) {
      debugPrint('[WhereWasI] $itemId: could not offer a recap: $e');
    }
  }

  Future<void> _offer(String itemId, DateTime lastHeard) async {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final api = ctx.read<AuthProvider>().apiService;
    if (api is! BookOrbitApiService) return;
    final item = await api.getLibraryItem(itemId);
    final ebook = resolveEbookFile(item);
    if (ebook == null || ebookExtFromFile(ebook) != '.epub') return;
    final info = await BookOrbitListeningHelpClient(api).info();
    if (info == null || !info.enabled) return;
    final title = ((item?['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
    final days = DateTime.now().difference(lastHeard).inDays;
    final shown = rootNavigatorKey.currentContext;
    if (shown == null || !shown.mounted) return;
    showOverlayToast(shown, "It's been $days days. Tap for where you left off.", icon: Icons.history_edu_rounded,
        onTap: () {
      final open = rootNavigatorKey.currentContext;
      if (open == null) return;
      launchListeningHelp(open, itemId: itemId, title: title, ebookFile: ebook, autoAsk: ListeningAsk.whatHappened);
    });
  }
}
