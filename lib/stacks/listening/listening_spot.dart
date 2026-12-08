import 'dart:isolate';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_player_service.dart';
import '../../services/epub_book_text.dart';
import '../../services/find_in_ebook.dart';
import '../../services/narration_service.dart';
import '../../services/progress_sync_service.dart';
import '../../services/transcription_service.dart';
import '../../widgets/ebook_router.dart';
import '../../widgets/overlay_toast.dart';
import 'listening_help.dart';
import 'listening_help_sheet.dart';
import 'listening_passages.dart';

/// Dawson's Stacks: opens Listening help for an audiobook with a companion
/// EPUB on a BookOrbit server.
Future<void> launchListeningHelp(
  BuildContext context, {
  required String itemId,
  required String title,
  required Map<String, dynamic>? ebookFile,
  ListeningAsk? autoAsk,
}) async {
  final l = AppLocalizations.of(context)!;
  final api = context.read<AuthProvider>().apiService;
  if (api is! BookOrbitApiService) {
    showOverlayToast(context, 'Listening help needs a BookOrbit server.', icon: Icons.psychology_alt_rounded);
    return;
  }
  if (ebookFile == null) {
    showOverlayToast(context, l.findInEbookNoEbook, icon: Icons.menu_book_outlined);
    return;
  }
  final fileId = int.tryParse('${ebookFile['ino']}');
  if (ebookExt(ebookFile) != 'epub' || fileId == null) {
    showOverlayToast(context, l.findInEbookNeedsEpub, icon: Icons.menu_book_outlined);
    return;
  }
  await showListeningHelpSheet(
    context,
    client: BookOrbitListeningHelpClient(api),
    fileId: fileId,
    title: title,
    autoAsk: autoAsk,
    prepare: (ask, term, budget, onStep) => _prepare(api, itemId, title, ebookFile, ask, term, budget, onStep),
  );
}

Future<PreparedAsk> _prepare(
  ApiService api,
  String itemId,
  String title,
  Map<String, dynamic> ebookFile,
  ListeningAsk ask,
  String? term,
  int budget,
  void Function(String step) onStep,
) async {
  final player = AudioPlayerService();
  final double position;
  final double duration;
  if (player.currentItemId == itemId && player.currentEpisodeId == null) {
    position = player.position.inMilliseconds / 1000.0;
    duration = player.totalDuration;
  } else {
    position = await ProgressSyncService().getSavedPosition(itemId);
    duration = (await resolveAudioChapters(itemId, api)).duration;
  }
  if (position < 30 || duration <= 0) return const PreparedAsk(problem: PrepareProblem.tooEarly);

  onStep('Getting the ebook...');
  final epub = await NarrationService.instance.readerFile(api, itemId, ebookFile, title);
  String? transcript;
  if (await _canTranscribe(itemId)) {
    onStep('Listening to the last few seconds...');
    try {
      final from = max(0.0, position - 15);
      final segs = await TranscriptionService.instance.transcribeWindowSegments(
        itemId: itemId,
        startSeconds: from,
        windowSeconds: position - from,
        preferAccuracy: false,
      );
      final text = segs.map((s) => s.text).join(' ').trim();
      if (text.split(RegExp(r'\s+')).length >= 5) transcript = text;
    } catch (e) {
      debugPrint('[ListeningHelp] $itemId: could not transcribe the last few seconds: $e');
    }
  }
  onStep('Finding your spot in the ebook...');
  final near = (position / duration).clamp(0.0, 1.0);
  final path = epub.path;
  return Isolate.run(() => _prepareInBook(path, transcript, near, ask, term, budget));
}

Future<bool> _canTranscribe(String itemId) async {
  if (!await PlayerSettings.getTranscriptionEnabled()) return false;
  final t = TranscriptionService.instance;
  if (!t.canTranscribeBook(itemId)) return false;
  for (final size in TranscriptionModelSize.values) {
    if (await t.isModelDownloaded(size)) return true;
  }
  return false;
}

PreparedAsk _prepareInBook(String path, String? transcript, double near, ListeningAsk ask, String? term, int budget) {
  final book = EpubBookText.open(path);
  if (book == null) return const PreparedAsk(problem: PrepareProblem.unreadable);
  try {
    final hit = transcript == null ? null : book.findPassage(transcript, near: near);
    return preparePassages(
      sectionText: book.sectionText,
      sectionLengths: [for (var i = 0; i < book.spine.length; i++) book.sectionLength(i)],
      hit: hit == null ? null : (si: hit.si, e: hit.e),
      near: near,
      ask: ask,
      term: term,
      budget: budget,
    );
  } finally {
    book.close();
  }
}
