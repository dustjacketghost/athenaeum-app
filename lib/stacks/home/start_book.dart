// Athenaeum: Pick for Me's Start, as the website's: the book's main file opens,
// so an audiobook plays and an ebook opens in the reader. Anything else, or a
// book that cannot be fetched, opens the book's page instead.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../screens/app_shell.dart';
import '../../services/audio_player_service.dart';
import '../../services/ebook_cache.dart';
import '../../widgets/book_detail_sheet.dart';
import '../../widgets/card_buttons.dart' show showErrorToast;
import '../../widgets/ebook_router.dart';
import 'dashboard_widgets.dart';

/// How Start opens a book whose main file is [fileFormat]. With no format
/// known, an audiobook plays before an ebook opens. [prefer] is the Listen or
/// Read button, offered when the book has both.
StartWay stacksStartWay({required String? fileFormat, required bool hasAudio, required bool canRead, StartWay? prefer}) {
  if (prefer == StartWay.listen && hasAudio) return StartWay.listen;
  if (prefer == StartWay.read && canRead) return StartWay.read;
  final format = fileFormat?.toLowerCase();
  if (format != null && pickForMeAudioFormats.contains(format) && hasAudio) return StartWay.listen;
  if (format != null && !pickForMeAudioFormats.contains(format) && canRead) return StartWay.read;
  if (hasAudio) return StartWay.listen;
  if (canRead) return StartWay.read;
  return StartWay.details;
}

/// Whether a library item has an audiobook to play and an ebook the app can read.
({bool audio, bool ebook}) stacksBookFormats(Map<String, dynamic>? item) {
  final media = item?['media'] as Map<String, dynamic>? ?? const {};
  return (audio: ((media['duration'] as num?) ?? 0) > 0, ebook: canReadEbook(resolveEbookFile(item)));
}

Future<void> stacksStartBook(BuildContext context, int bookId, {String? fileFormat, StartWay? prefer}) async {
  HapticFeedback.selectionClick();
  final id = '$bookId';
  final api = context.read<AuthProvider>().apiService;
  final lib = context.read<LibraryProvider>();
  final item = api == null ? null : await api.getLibraryItem(id);
  if (!context.mounted) return;
  if (api == null || item == null) {
    showBookDetailSheet(context, id);
    return;
  }
  final media = item['media'] as Map<String, dynamic>? ?? const {};
  final meta = media['metadata'] as Map<String, dynamic>? ?? const {};
  final duration = (media['duration'] as num?)?.toDouble() ?? 0;
  final ebook = resolveEbookFile(item);
  final formats = stacksBookFormats(item);
  final way = stacksStartWay(fileFormat: fileFormat, hasAudio: formats.audio, canRead: formats.ebook, prefer: prefer);
  final title = meta['title'] as String? ?? '';

  switch (way) {
    case StartWay.details:
      showBookDetailSheet(context, id);
    case StartWay.read:
      await openEbookReader(context, itemId: id, title: title, ebookFile: ebook!);
    case StartWay.listen:
      final player = AudioPlayerService();
      Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
      if (player.currentItemId == id) {
        if (!player.isPlaying) await player.play(fromUi: true);
        Future.delayed(const Duration(milliseconds: 100), AppShell.goToAbsorbingGlobal);
        return;
      }
      AppShell.goToAbsorbingGlobal();
      final error = await player.playItem(
        api: api,
        itemId: id,
        title: title,
        author: meta['authorName'] as String? ?? '',
        coverUrl: lib.getCoverUrl(id),
        totalDuration: duration,
        chapters: (media['chapters'] as List<dynamic>?) ?? const [],
        libraryId: item['libraryId'] as String?,
        fromUi: true,
      );
      if (error != null) {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx != null && ctx.mounted) showErrorToast(ctx, error);
      }
      lib.refreshLocalProgress();
  }
}
