import 'dart:io';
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
import '../site_icons.dart';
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
    showOverlayToast(context, 'Listening help needs an Athenaeum server.', icon: SiteIcons.messageCircleQuestionMark);
    return;
  }
  if (ebookFile == null) {
    showOverlayToast(context, l.findInEbookNoEbook, icon: SiteIcons.bookOpen);
    return;
  }
  final fileId = int.tryParse('${ebookFile['ino']}');
  if (ebookExt(ebookFile) != 'epub' || fileId == null) {
    showOverlayToast(context, l.findInEbookNeedsEpub, icon: SiteIcons.bookOpen);
    return;
  }
  await showListeningHelpSheet(
    context,
    client: BookOrbitListeningHelpClient(api),
    fileId: fileId,
    title: title,
    autoAsk: autoAsk,
    prepare: (ask, term, budget, onStep) =>
        prepareHeard(HearingSource.phone(api, itemId, title, ebookFile), ask, term, budget, onStep),
  );
}

/// What finding the listener's spot needs from the phone, so it can be tried
/// without one.
class HearingSource {
  /// Seconds heard so far and the audiobook's length.
  final Future<({double position, double duration})> Function() progress;

  /// The EPUB on the phone, downloaded if need be.
  final Future<String> Function() epubPath;

  /// The words in [window] seconds from [from], or null when the phone
  /// can't transcribe this book.
  final Future<String?> Function(double from, double window) transcribe;

  const HearingSource({required this.progress, required this.epubPath, required this.transcribe});

  /// The real thing: the player or saved progress, the reader's EPUB cache
  /// and on-device Whisper.
  factory HearingSource.phone(ApiService api, String itemId, String title, Map<String, dynamic> ebookFile) =>
      HearingSource(
        progress: () async {
          final player = AudioPlayerService();
          if (player.currentItemId == itemId && player.currentEpisodeId == null) {
            return (position: player.position.inMilliseconds / 1000.0, duration: player.totalDuration);
          }
          return (
            position: await ProgressSyncService().getSavedPosition(itemId),
            duration: (await resolveAudioChapters(itemId, api)).duration,
          );
        },
        epubPath: () async => (await NarrationService.instance.readerFile(api, itemId, ebookFile, title)).path,
        transcribe: (from, window) async {
          if (!await _canTranscribe(itemId)) return null;
          final segs = await TranscriptionService.instance.transcribeWindowSegments(
            itemId: itemId,
            startSeconds: from,
            windowSeconds: window,
            preferAccuracy: false,
          );
          return segs.map((s) => s.text).join(' ');
        },
      );
}

typedef Heard = ({String path, String? transcript, double near});

/// What the listener has heard: the EPUB's path, the last few seconds as
/// words when they could be transcribed, and how far through the audiobook
/// they are. Null when too little has been heard.
Future<Heard?> hearing(HearingSource source, void Function(String step) onStep) async {
  final (:position, :duration) = await source.progress();
  if (position < 30 || duration <= 0) return null;
  onStep('Getting the ebook...');
  final path = await source.epubPath();
  onStep('Listening to the last few seconds...');
  String? transcript;
  try {
    final from = max(0.0, position - 15);
    final text = (await source.transcribe(from, position - from))?.trim();
    if (text != null && text.split(RegExp(r'\s+')).length >= 5) transcript = text;
  } catch (e) {
    debugPrint('[ListeningHelp] could not transcribe the last few seconds: $e');
  }
  onStep('Finding your spot in the ebook...');
  return (path: path, transcript: transcript, near: (position / duration).clamp(0.0, 1.0));
}

/// The passages for [ask] from what [source] says was heard.
Future<PreparedAsk> prepareHeard(
  HearingSource source,
  ListeningAsk ask,
  String? term,
  int budget,
  void Function(String step) onStep,
) async {
  final heard = await hearing(source, onStep);
  if (heard == null) return const PreparedAsk(problem: PrepareProblem.tooEarly);
  final (:path, :transcript, :near) = heard;
  return Isolate.run(() => prepareInBook(path, transcript, near, ask, term, budget));
}

/// Dawson's Stacks: the section of the EPUB the listener of [itemId] is in,
/// for Constellations to follow.
Future<ListeningSection> findListeningSection(BookOrbitApiService api, String itemId, int guideFileId) async =>
    sectionForItem(await api.getLibraryItem(itemId), guideFileId,
        (ebook, title) => HearingSource.phone(api, itemId, title, ebook));

/// The section being heard of [item]'s EPUB. [guideFileId] is the file the
/// story guide was built from: its sections only line up with that file's.
Future<ListeningSection> sectionForItem(
  Map<String, dynamic>? item,
  int guideFileId,
  HearingSource Function(Map<String, dynamic> ebook, String title) sourceFor,
) async {
  final ebook = resolveEbookFile(item);
  if (ebook == null || ebookExt(ebook) != 'epub') {
    return (section: null, problem: 'This book has no EPUB to match your listening against.');
  }
  if (int.tryParse('${ebook['ino']}') != guideFileId) {
    return (section: null, problem: "The story guide was built from a different copy of the book, so its chapters don't line up.");
  }
  final title = ((item?['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
  final heard = await hearing(sourceFor(ebook, title), (_) {});
  if (heard == null) return (section: null, problem: "You haven't listened to enough of this audiobook yet.");
  final (:path, :transcript, :near) = heard;
  final section = await Isolate.run(() => sectionInBook(path, transcript, near));
  return section == null
      ? (section: null, problem: "Couldn't read the ebook for this book.")
      : (section: section, problem: null);
}

/// The section of the EPUB at [path] holding [transcript], else the one
/// [near] (less [estimateMargin]) of the way through. Null when unreadable.
int? sectionInBook(String path, String? transcript, double near) {
  final book = openEpub(path);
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

/// The passages for [ask] from the EPUB at [path], up to the spot heard.
PreparedAsk prepareInBook(String path, String? transcript, double near, ListeningAsk ask, String? term, int budget) {
  final book = openEpub(path);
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

/// The EPUB at [path], or null when it is missing or isn't one.
EpubBookText? openEpub(String path) => File(path).existsSync() ? EpubBookText.open(path) : null;
