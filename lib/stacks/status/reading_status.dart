import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/library_provider.dart';
import '../../services/audio_player_service.dart';
import '../../services/download_service.dart';
import '../../utils/read_status.dart';
import '../../widgets/adaptive_modal.dart';
import '../../widgets/overlay_toast.dart';

/// Each status's own color, so they can be told apart at a glance. Kept
/// light enough to sit on a cover with dark text, and the player's buttons
/// darken them on a light theme.
Color readStatusColor(String status) => switch (status) {
      'want_to_read' => const Color(0xFF8FB4FF),
      'reading' || 'rereading' => const Color(0xFF7FD6C4),
      'on_hold' => const Color(0xFFF2C062),
      'read' || 'skimmed' => const Color(0xFF8FDC96),
      'abandoned' => const Color(0xFFE89A8F),
      _ => const Color(0xFFB4AEAC),
    };

bool isFinishedStatus(String status) => status == 'read' || status == 'skimmed';

/// Statuses set or seen in this run of the app, by book id, so book details
/// and the player's Status button agree without reloading the book.
class ReadStatusMemory {
  ReadStatusMemory._();

  static final ValueNotifier<Map<String, String>> known = ValueNotifier(const {});

  static String? of(String itemId) => known.value[itemId];

  static void remember(String itemId, String status) {
    if (known.value[itemId] == status) return;
    known.value = {...known.value, itemId: status};
  }

  @visibleForTesting
  static void clear() => known.value = const {};
}

/// The list of every status, with a check by [current]. Returns the one
/// picked, or null when dismissed.
Future<String?> showReadStatusPicker(BuildContext context, String current) {
  final l = AppLocalizations.of(context)!;
  return showAdaptiveActionMenu<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      final tt = Theme.of(ctx).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(24, ModalSurface.isDesktopOf(ctx) ? 20 : 0, 24, 4),
              child: Text(l.readStatusTitle, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(l.readStatusHint, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
            for (final s in bookOrbitReadStatuses)
              ListTile(
                key: ValueKey('read-status-option-$s'),
                leading: Icon(readStatusIcon(s), color: s == current ? readStatusInk(ctx, s) : null),
                title: Text(readStatusLabel(l, s)),
                trailing: s == current ? Icon(Icons.check_rounded, color: cs.primary) : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
          ]),
        ),
      );
    },
  );
}

/// Book details' status pick. Finished goes through [markFinished], which
/// also moves the spot to the end; leaving Finished goes through
/// [markNotFinished] first, which leaves the book Reading. Returns the status
/// still to save, or null when there is nothing left to do.
Future<String?> chooseReadStatus(
  BuildContext context,
  String current, {
  required Future<void> Function() markFinished,
  required Future<bool> Function() markNotFinished,
}) async {
  final picked = await showReadStatusPicker(context, current);
  if (picked == null || picked == current) return null;
  if (picked == 'read' && !isFinishedStatus(current)) {
    await markFinished();
    return null;
  }
  if (current == 'read' && !isFinishedStatus(picked)) {
    if (!await markNotFinished()) return null;
    if (picked == 'reading') return null;
  }
  return picked;
}

/// The status color as text or an icon on the theme's own background: as is
/// on a dark theme, darkened on a light one so it stays readable.
Color readStatusInk(BuildContext context, String status) {
  final c = readStatusColor(status);
  if (Theme.of(context).brightness == Brightness.dark) return c;
  return Color.lerp(c, Colors.black, 0.45)!;
}

/// A colored tag for the corner of a book's cover, like a library sticker.
class ReadStatusCoverTag extends StatelessWidget {
  final String status;
  final bool busy;
  final VoidCallback? onTap;

  const ReadStatusCoverTag({super.key, required this.status, this.busy = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final fill = readStatusColor(status);
    const ink = Color(0xFF1B1514);
    return Semantics(
      button: true,
      label: '${l.readStatusTitle}: ${readStatusLabel(l, status)}',
      excludeSemantics: true,
      child: Material(
        color: fill.withValues(alpha: 0.94),
        shape: const StadiumBorder(),
        elevation: 2,
        shadowColor: Colors.black54,
        child: InkWell(
          key: const ValueKey('read-status-cover-tag'),
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (busy)
                const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2, color: ink))
              else
                Icon(readStatusIcon(status), size: 14, color: ink),
              const SizedBox(width: 5),
              Text(readStatusLabel(l, status),
                  style: const TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// What abandoning a book on the phone does besides the status: the book
/// leaves Now Playing (stopping it if it is playing) and its download is
/// deleted. Says what it did in a toast.
Future<void> clearAbandonedBook(BuildContext context, String itemId) async {
  final lib = context.read<LibraryProvider>();
  // The player card this may be called from goes away with the book.
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  final player = AudioPlayerService();
  final downloads = DownloadService();
  final wasListed = lib.isOnAbsorbingList(itemId);
  final hadDownload = downloads.isDownloaded(itemId) || downloads.isDownloading(itemId);
  debugPrint('[Stacks] abandoned $itemId: nowPlaying=$wasListed download=$hadDownload');

  if (player.currentItemId == itemId) {
    await player.pause();
    await player.stop();
  }
  if (wasListed) await lib.removeFromAbsorbing(itemId);
  if (hadDownload) await downloads.deleteDownload(itemId, byUser: true);

  final message = abandonedToastText(removed: wasListed, deleted: hadDownload);
  if (message != null) {
    showNavigatorOverlayToast(navigator, message, icon: Icons.do_not_disturb_on_outlined);
  }
}

@visibleForTesting
String? abandonedToastText({required bool removed, required bool deleted}) {
  if (removed && deleted) return 'Abandoned: removed from Now Playing and deleted the download';
  if (removed) return 'Abandoned: removed from Now Playing';
  if (deleted) return 'Abandoned: deleted the download';
  return null;
}
