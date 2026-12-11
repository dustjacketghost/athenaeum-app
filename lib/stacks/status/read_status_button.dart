import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_player_service.dart';
import '../../services/progress_sync_service.dart';
import '../../services/wording.dart';
import '../rating/personal_rating.dart';
import '../rating/personal_rating_card.dart';
import '../../widgets/overlay_toast.dart';
import '../site_icons.dart';
import 'reading_status.dart';

/// The card button id for the player's Status button.
const readStatusButtonId = 'readstatus';

typedef ReadStatusButtonBuilder = Widget Function(
    BuildContext context, String? status, bool busy, VoidCallback onTap);

/// The player's Status button: shows the book's reading status in its own
/// color and opens the status list when tapped. [builder] draws the button,
/// so it matches the player's other buttons.
class ReadStatusCardButton extends StatefulWidget {
  final String itemId;
  final double duration;
  final String title;
  final ReadStatusButtonBuilder builder;

  const ReadStatusCardButton({
    super.key,
    required this.itemId,
    required this.duration,
    this.title = '',
    required this.builder,
  });

  @override
  State<ReadStatusCardButton> createState() => _ReadStatusCardButtonState();
}

class _ReadStatusCardButtonState extends State<ReadStatusCardButton> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ReadStatusMemory.known.addListener(_changed);
    unawaited(loadReadStatus(context, widget.itemId));
  }

  @override
  void didUpdateWidget(ReadStatusCardButton old) {
    super.didUpdateWidget(old);
    if (old.itemId != widget.itemId) unawaited(loadReadStatus(context, widget.itemId));
  }

  @override
  void dispose() {
    ReadStatusMemory.known.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _tap() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await changeReadStatus(context, itemId: widget.itemId, duration: widget.duration, title: widget.title);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, shownReadStatus(context, widget.itemId), _busy, _tap);
}

/// The status to show for [itemId], or null while it is still loading. A
/// book the app counts as finished shows as Finished whatever the server
/// last said, as book details does.
String? shownReadStatus(BuildContext context, String itemId) {
  final known = ReadStatusMemory.of(itemId);
  final finished = context.read<LibraryProvider>().isItemFinishedByKey(itemId);
  if (known == null) return finished ? 'read' : null;
  if (finished && !isFinishedStatus(known)) return 'read';
  return known;
}

/// Fetches the book's status from the server into [ReadStatusMemory], unless
/// it is already there: a status changed in the app, or seen fresh in book
/// details, is newer than the app's short-lived copy of the book.
Future<void> loadReadStatus(BuildContext context, String itemId) async {
  final api = context.read<AuthProvider>().apiService;
  if (api is! BookOrbitApiService || itemId.isEmpty) return;
  final account = ReadStatusMemory.accountKey();
  if (ReadStatusMemory.of(itemId, account: account) != null) return;
  final savesBefore = ReadStatusMemory.saves(itemId, account: account);
  try {
    final status = await api.stacksReadStatus(itemId);
    if (ReadStatusMemory.saves(itemId, account: account) == savesBefore) {
      ReadStatusMemory.remember(itemId, status, account: account, fetched: true);
    }
  } catch (e) {
    debugPrint('[Stacks] read status $itemId: $e');
  }
}

/// Opens the status list from the player and saves the pick. Finished goes
/// through the usual finish (progress to the end, off Now Playing), and
/// Abandoned also takes the book off Now Playing and deletes its download,
/// with an Undo on its toast.
Future<void> changeReadStatus(BuildContext context,
    {required String itemId, required double duration, String title = ''}) async {
  // From the More menu the button never showed, so the status may not be
  // loaded yet: an unknown status must not pass for Unread.
  if (shownReadStatus(context, itemId) == null) await loadReadStatus(context, itemId);
  if (!context.mounted) return;
  final current = shownReadStatus(context, itemId);
  final picked = await chooseReadStatus(
    context,
    current ?? '',
    markFinished: () => _finish(context, itemId, duration, title),
    markNotFinished: () => _unfinish(context, itemId, duration),
  );
  if (picked == null || !context.mounted) return;
  final l = AppLocalizations.of(context)!;
  final lib = context.read<LibraryProvider>();
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  final api = context.read<AuthProvider>().apiService;
  if (api == null) return;
  final abandon = picked == 'abandoned'
      ? AbandonCleanup(lib, navigator, api: api, previous: statusBeforeAbandon(current ?? ''))
      : null;
  final account = ReadStatusMemory.accountKey();
  final ok = await api.setReadStatus(itemId, picked);
  if (!ok) {
    showNavigatorOverlayToast(navigator, l.failedToUpdateCheckConnection, icon: SiteIcons.circleAlert);
    return;
  }
  ReadStatusMemory.remember(itemId, picked, account: account);
  await dropPendingFinish(itemId);
  await abandon?.run(itemId);
  unawaited(lib.refresh());
}

Future<bool> _confirm(BuildContext context, String title, String content, String action) async {
  final l = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return confirmed == true;
}

/// Book details' Mark Finished, from the player.
Future<void> _finish(BuildContext context, String itemId, double duration, String title) async {
  final l = AppLocalizations.of(context)!;
  final w = Wording.of(context);
  final confirmed = await _confirm(context, w.markAsFullyAbsorbedQuestion, l.markAsFullyAbsorbedContent, w.fullyAbsorbAction);
  if (!confirmed || !context.mounted) return;
  final api = context.read<AuthProvider>().apiService;
  if (api == null) return;
  final lib = context.read<LibraryProvider>();
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  final player = AudioPlayerService();
  lib.markFinishedLocally(itemId, skipRefresh: true, skipAutoAdvance: true);
  final account = ReadStatusMemory.accountKey();
  ReadStatusMemory.remember(itemId, 'read', account: account);
  if (player.currentItemId == itemId) await player.stopWithoutSaving();
  try {
    // markFinished drops a refused save; this keeps it to fall back on.
    final saved = await api.updateProgress(itemId, currentTime: duration, duration: duration, isFinished: true);
    if (!saved) throw StateError('finish not saved');
    await ProgressSyncService().deleteLocal(itemId);
    await lib.refresh();
    await lib.removeFromAbsorbing(itemId);
    showNavigatorOverlayToast(navigator, l.markedAsFinishedNiceWork, icon: SiteIcons.circleCheck);
  } catch (_) {
    // A status picked while this was saving wins over the failed finish.
    if (ReadStatusMemory.of(itemId, account: account) != 'read') return;
    await ProgressSyncService().saveFinishedOffline(itemId, duration);
    showNavigatorOverlayToast(navigator, l.markedFinishedWillSync, icon: SiteIcons.cloudOff);
    return;
  }
  unawaited(_offerRating(api, navigator, itemId, title, lib));
}

/// The same "How was it?" prompt as book details' Mark Finished, shown on
/// the root navigator so it still appears if the player closed.
Future<void> _offerRating(
    ApiService api, NavigatorState? navigator, String itemId, String title, LibraryProvider lib) async {
  final id = int.tryParse(itemId);
  if (api is! BookOrbitApiService || id == null || navigator == null || lib.isOffline) return;
  try {
    final rating = PersonalRatingController(client: BookOrbitRatingClient(api), bookId: id);
    await rating.ready;
    if (!navigator.mounted) return;
    await askForRatingAfterFinish(navigator.context, rating, title);
  } catch (e) {
    debugPrint('[Stacks] rating prompt: $e');
  }
}

/// Book details' Mark Not Finished, from the player.
Future<bool> _unfinish(BuildContext context, String itemId, double duration) async {
  final l = AppLocalizations.of(context)!;
  final confirmed = await _confirm(context, l.markAsNotFinishedQuestion, l.markAsNotFinishedContent, l.unmark);
  if (!confirmed || !context.mounted) return false;
  final api = context.read<AuthProvider>().apiService;
  if (api == null) return false;
  final lib = context.read<LibraryProvider>();
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  final account = ReadStatusMemory.accountKey();
  final currentTime = (lib.getProgressData(itemId)?['currentTime'] as num?)?.toDouble() ?? 0;
  try {
    // markNotFinished drops a refused save; this one has to stop on it.
    final saved = await api.updateProgress(itemId, currentTime: currentTime, duration: duration, isFinished: false);
    if (!saved) throw StateError('unfinish not saved');
  } catch (_) {
    showNavigatorOverlayToast(navigator, l.failedToUpdateCheckConnection, icon: SiteIcons.circleAlert);
    return false;
  }
  ReadStatusMemory.unfinished(itemId, account: account);
  await dropPendingFinish(itemId);
  await lib.markNotFinishedLocally(itemId);
  lib.unblockFromAbsorbing(itemId);
  unawaited(lib.refresh());
  showNavigatorOverlayToast(navigator, l.markedAsNotFinishedBackAtIt, icon: SiteIcons.rotateCcw);
  return true;
}
