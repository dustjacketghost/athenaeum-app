import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/epub_book_text.dart';
import '../../services/narration_service.dart';
import '../../widgets/ebook_router.dart';
import 'listening_help.dart';
import 'listening_help_sheet.dart';
import 'listening_passages.dart';

/// Dawson's Stacks: whether the reader can offer reading help for this book:
/// an EPUB on a BookOrbit server.
bool readingHelpOffered(BuildContext context, Map<String, dynamic> ebookFile) =>
    context.read<AuthProvider>().apiService is BookOrbitApiService &&
    ebookExt(ebookFile) == 'epub' &&
    int.tryParse('${ebookFile['ino']}') != null;

/// Opens reading help for the words selected in the reader at [cfi].
Future<void> launchSelectionHelp(
  BuildContext context, {
  required String itemId,
  required String title,
  required Map<String, dynamic> ebookFile,
  required String selection,
  required String cfi,
}) async {
  final api = context.read<AuthProvider>().apiService;
  final fileId = int.tryParse('${ebookFile['ino']}');
  if (api is! BookOrbitApiService || fileId == null) return;
  await showListeningHelpSheet(
    context,
    client: BookOrbitListeningHelpClient(api),
    fileId: fileId,
    title: title,
    selection: selection,
    prepare: (ask, term, budget, onStep) async {
      final epub = await NarrationService.instance.readerFile(api, itemId, ebookFile, title);
      final path = epub.path;
      final length = selection.length;
      return Isolate.run(() => _prepareAtSelection(path, cfi, length, ask, term, budget));
    },
  );
}

PreparedAsk _prepareAtSelection(String path, String cfi, int length, ListeningAsk ask, String? term, int budget) {
  final book = EpubBookText.open(path);
  if (book == null) return const PreparedAsk(problem: PrepareProblem.unreadable);
  try {
    final at = book.locate(cfi);
    if (at == null) return const PreparedAsk(problem: PrepareProblem.unreadable);
    return preparePassages(
      sectionText: book.sectionText,
      sectionLengths: [for (var i = 0; i < book.spine.length; i++) book.sectionLength(i)],
      hit: (si: at.si, e: at.offset + length),
      near: 0,
      ask: ask,
      term: term,
      budget: budget,
      selectionLength: length,
    );
  } finally {
    book.close();
  }
}
