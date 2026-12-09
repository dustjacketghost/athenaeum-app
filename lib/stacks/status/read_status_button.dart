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
import '../../widgets/overlay_toast.dart';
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
  final ReadStatusButtonBuilder builder;

  const ReadStatusCardButton({
    super.key,
    required this.itemId,
    required this.duration,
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
      await changeReadStatus(context, itemId: widget.itemId, duration: widget.duration);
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
  if (known == null) return null;
  final finished = context.read<LibraryProvider>().isItemFinishedByKey(itemId);
  if (finished && !isFinishedStatus(known)) return 'read';
  return known;
}

/// Fetches the book's status from the server into [ReadStatusMemory], unless
/// it is already there: a status changed in the app, or seen fresh in book
/// details, is newer than the app's short-lived copy of the book.
Future<void> loadReadStatus(BuildContext context, String itemId) async {
  final api = context.read<AuthProvider>().apiService;
  if (api is! BookOrbitApiService || itemId.isEmpty) return;
  if (ReadStatusMemory.of(itemId) != null) return;
  try {
    final status = await api.stacksReadStatus(itemId);
    if (ReadStatusMemory.of(itemId) == null) ReadStatusMemory.remember(itemId, status);
  } catch (e) {
    debugPrint('[Stacks] read status $itemId: $e');
  }
}

/// Opens the status list from the player and saves the pick. Finished goes
/// through the usual finish (progress to the end, off Now Playing), and
/// Abandoned also takes the book off Now Playing and deletes its download.
Future<void> changeReadStatus(BuildContext context,
    {required String itemId, required double duration}) async {
  final current = shownReadStatus(context, itemId) ?? 'unread';
  final picked = await showReadStatusPicker(context, current);
  if (picked == null || picked == current || !context.mounted) return;
  if (picked == 'read') {
    await _finish(context, itemId, duration);
    return;
  }
  final l = AppLocalizations.of(context)!;
  final lib = context.read<LibraryProvider>();
  final api = context.read<AuthProvider>().apiService;
  if (api == null) return;
  final ok = await api.setReadStatus(itemId, picked);
  if (!context.mounted) return;
  if (!ok) {
    showOverlayToast(context, l.failedToUpdateCheckConnection, icon: Icons.error_outline_rounded);
    return;
  }
  ReadStatusMemory.remember(itemId, picked);
  if (picked == 'abandoned') await clearAbandonedBook(context, itemId);
  unawaited(lib.refresh());
}

/// Book details' Mark Finished, from the player.
Future<void> _finish(BuildContext context, String itemId, double duration) async {
  final l = AppLocalizations.of(context)!;
  final w = Wording.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(w.markAsFullyAbsorbedQuestion),
      content: Text(l.markAsFullyAbsorbedContent),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(w.fullyAbsorbAction)),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final api = context.read<AuthProvider>().apiService;
  if (api == null) return;
  final lib = context.read<LibraryProvider>();
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  final player = AudioPlayerService();
  lib.markFinishedLocally(itemId, skipRefresh: true, skipAutoAdvance: true);
  ReadStatusMemory.remember(itemId, 'read');
  if (player.currentItemId == itemId) await player.stopWithoutSaving();
  try {
    await api.markFinished(itemId, duration);
    await ProgressSyncService().deleteLocal(itemId);
    await lib.refresh();
    await lib.removeFromAbsorbing(itemId);
    showNavigatorOverlayToast(navigator, l.markedAsFinishedNiceWork, icon: Icons.check_circle_rounded);
  } catch (_) {
    await ProgressSyncService().saveFinishedOffline(itemId, duration);
    showNavigatorOverlayToast(navigator, l.markedFinishedWillSync, icon: Icons.cloud_off_rounded);
  }
}
