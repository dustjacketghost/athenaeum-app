import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/library_provider.dart';
import '../../services/book_dock.dart';
import '../../services/player_settings.dart';
import '../../widgets/absorbing_shared.dart' show BlurPaddedCover, softCover;
import '../../widgets/book_detail_sheet.dart' show showBookDetailSheet;
import '../explicit/explicit_title.dart';

/// What a Book Dock file is waiting for, in the website's words and colors.
typedef BookDockState = ({IconData icon, String text, Color color});

BookDockState bookDockStateOf(
  Map<String, dynamic> item, {
  required ColorScheme cs,
  required AppLocalizations l,
  String? Function(String libraryId)? libraryName,
}) {
  final dark = cs.brightness == Brightness.dark;
  final amber = dark ? Colors.amber.shade300 : Colors.amber.shade900;
  final red = cs.error;
  final violet = dark ? Colors.deepPurple.shade200 : Colors.deepPurple.shade700;
  final sky = dark ? Colors.lightBlue.shade300 : Colors.lightBlue.shade900;
  final grey = cs.onSurfaceVariant;

  final dock = BookDockInfo.of(item)!;
  if (dock.status == 'error') {
    final message = dock.errorMessage ?? '';
    return (icon: Icons.error_outline_rounded, text: message.isEmpty ? l.bookDockBadgeError : message, color: red);
  }
  if (dock.isWorking) {
    final text = switch (dock.status) {
      'extracting' => l.bookDockBadgeExtracting,
      'fetching' => l.bookDockBadgeFetching,
      _ => l.bookDockBadgePending,
    };
    return (icon: Icons.sync_rounded, text: text, color: cs.primary);
  }

  final raw = item['bookDock'] as Map;
  final detail = raw['holdDetail'] is Map ? raw['holdDetail'] as Map : const {};
  final library = detail['libraryName'] as String?;
  switch (raw['holdReason']) {
    case 'low_confidence':
      final match = (detail['confidence'] as num?)?.round() ?? dock.confidence;
      return (
        icon: Icons.warning_amber_rounded,
        text: match == null ? 'Low match' : l.bookDockMatch(match),
        color: amber,
      );
    case 'duplicate' when detail['suspect'] == true:
      return (icon: Icons.copy_rounded, text: 'Possible match in ${library ?? 'your library'}', color: amber);
    case 'duplicate':
      return (icon: Icons.copy_rounded, text: 'Already in ${library ?? 'your library'}', color: red);
    case 'destination_conflict':
      return (icon: Icons.warning_amber_rounded, text: 'Path taken', color: red);
    case 'not_allowed_in_library' || 'unsupported_layout':
      return (icon: Icons.block_rounded, text: "Doesn't fit ${library ?? 'that library'}", color: violet);
    case 'no_destination':
      return (icon: Icons.error_outline_rounded, text: 'No destination', color: sky);
    case 'no_folder':
      return (icon: Icons.error_outline_rounded, text: 'Folder removed', color: sky);
    case 'waiting_for_manager':
      return (icon: Icons.lock_outline_rounded, text: 'Waiting for a manager', color: grey);
    case String():
      return (icon: Icons.error_outline_rounded, text: 'Waiting for review', color: grey);
  }
  if (!dock.hasDestination) return (icon: Icons.error_outline_rounded, text: 'No destination', color: sky);
  return (
    icon: Icons.arrow_forward_rounded,
    text: libraryName?.call(dock.targetLibraryId!) ?? l.libraryFallback,
    color: grey,
  );
}

/// "EPUB · 6.1 MB". An entry of several files counts them all, and files
/// merged to be one book name each format.
String bookDockFileLine(Map<String, dynamic> item) {
  final dock = BookDockInfo.of(item)!;
  final merged = ((item['bookDock'] as Map)['mergedFormats'] as List? ?? const []).whereType<String>();
  final formats = {
    for (final f in [dock.format ?? '', ...merged])
      if (f.isNotEmpty) f.toUpperCase(),
  };
  final unit = dock.unitFiles.fold<int>(0, (sum, f) => sum + (f.fileSize ?? 0));
  final bytes = dock.unitFiles.length > 1 && unit > 0 ? unit : dock.fileSize ?? 0;
  return [formats.join(' + '), if (bytes > 0) _size(bytes)].where((s) => s.isNotEmpty).join(' \u00b7 ');
}

String _size(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit < 2 || value >= 100 ? 0 : 1)} ${units[unit]}';
}

/// One Book Dock file: cover, title, author, what it waits for, and the file.
class BookDockRow extends StatelessWidget {
  final Map<String, dynamic> item;
  const BookDockRow({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context)!;
    final lib = context.read<LibraryProvider>();
    final metadata = (item['media'] as Map)['metadata'] as Map;
    final author = metadata['authorName'] as String? ?? '';
    final state = bookDockStateOf(
      item,
      cs: cs,
      l: l,
      libraryName: (id) {
        for (final library in lib.libraries) {
          if (library is Map && library['id'] == id) return library['name'] as String?;
        }
        return null;
      },
    );

    return InkWell(
      onTap: () {
        FocusManager.instance.primaryFocus?.unfocus();
        showBookDetailSheet(context, item['id'] as String, item: item);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: Row(
          children: [
            _Cover(url: lib.getCoverUrl(item['id'] as String, width: 200), headers: lib.mediaHeaders),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    explicitTitleSpan(
                      metadata['title'] as String? ?? l.unknown,
                      explicit: PlayerSettings.showExplicitBadge && metadata['explicit'] == true,
                      label: l.librarySearchResultsExplicitBadge,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    author.isEmpty ? l.bookDockNoAuthor : author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(state.icon, size: 14, color: state.color),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          state.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.labelMedium?.copyWith(color: state.color, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(bookDockFileLine(item), style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  final String? url;
  final Map<String, String> headers;
  const _Cover({required this.url, required this.headers});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = this.url;
    final blank = ColoredBox(
      color: cs.surfaceContainerHighest,
      child: Icon(Icons.menu_book_rounded, size: 20, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 46,
        height: 69,
        child: url == null
            ? blank
            : BlurPaddedCover(
                blurChild: softCover(url, headers: headers),
                child: CachedNetworkImage(
                  imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                  imageUrl: url,
                  httpHeaders: headers,
                  fit: BoxFit.contain,
                  placeholder: (_, _) => blank,
                  errorWidget: (_, _, _) => blank,
                ),
              ),
      ),
    );
  }
}
