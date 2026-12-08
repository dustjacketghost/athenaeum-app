import 'dart:isolate';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_player_service.dart';
import '../../services/ebook_cache.dart';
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
import '../story/constellations_follow.dart';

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

/// What the listener has heard of [itemId]: the EPUB's path, the last few
/// seconds as words when they could be transcribed, and how far through the
/// audiobook they are. Null when too little has been heard.
Future<({String path, String? transcript, double near})?> _hearing(
  ApiService api,
  String itemId,
  String title,
  Map<String, dynamic> ebookFile,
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
  if (position < 30 || duration <= 0) return null;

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
  return (path: epub.path, transcript: transcript, near: (position / duration).clamp(0.0, 1.0));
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
  final heard = await _hearing(api, itemId, title, ebookFile, onStep);
  if (heard == null) return const PreparedAsk(problem: PrepareProblem.tooEarly);
  final (:path, :transcript, :near) = heard;
  return Isolate.run(() => _prepareInBook(path, transcript, near, ask, term, budget));
}

/// Dawson's Stacks: the section of the EPUB the listener of [itemId] is in,
/// for Constellations to follow. [guideFileId] is the file the story guide
/// was built from: its sections only line up with that file's.
Future<ListeningSection> findListeningSection(BookOrbitApiService api, String itemId, int guideFileId) async {
  final item = await api.getLibraryItem(itemId);
  final ebook = resolveEbookFile(item);
  if (ebook == null || ebookExt(ebook) != 'epub') {
    return (section: null, problem: 'This book has no EPUB to match your listening against.');
  }
  if (int.tryParse('${ebook['ino']}') != guideFileId) {
    return (section: null, problem: "The story guide was built from a different copy of the book, so its chapters don't line up.");
  }
  final title = ((item?['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
  final heard = await _hearing(api, itemId, title, ebook, (_) {});
  if (heard == null) return (section: null, problem: "You haven't listened to enough of this audiobook yet.");
  final (:path, :transcript, :near) = heard;
  final section = await Isolate.run(() => _sectionInBook(path, transcript, near));
  return section == null
      ? (section: null, problem: "Couldn't read the ebook for this book.")
      : (section: section, problem: null);
}

int? _sectionInBook(String path, String? transcript, double near) {
  final book = EpubBookText.open(path);
  if (book == null) return null;
  try {
    final hit = transcript == null ? null : book.findPassage(transcript, near: near);
    if (hit != null) return hit.si;
    final lengths = [for (var i = 0; i < book.spine.length; i++) book.sectionLength(i)];
    return lengths.isEmpty ? null : spotAtFraction(lengths, near - estimateMargin).si;
  } finally {
    book.close();
  }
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
