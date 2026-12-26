import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/api_service.dart';
import '../../widgets/adaptive_modal.dart';
import '../../widgets/overlay_toast.dart';
import 'unavailable_books.dart';

/// Athenaeum: the books a "Book unavailable" notification is about, whether
/// each is still missing, and a way to remove those that are.
class UnavailableBooksSheet extends StatefulWidget {
  final BookOrbitApiService api;
  final List<UnavailableBookRef> books;
  final ValueChanged<int> onOpenBook;

  const UnavailableBooksSheet({super.key, required this.api, required this.books, required this.onOpenBook});

  static Future<void> show(
    BuildContext context, {
    required BookOrbitApiService api,
    required List<UnavailableBookRef> books,
    required ValueChanged<int> onOpenBook,
  }) => showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    builder: (_) => UnavailableBooksSheet(api: api, books: books, onOpenBook: onOpenBook),
  );

  @override
  State<UnavailableBooksSheet> createState() => _UnavailableBooksSheetState();
}

class _UnavailableBooksSheetState extends State<UnavailableBooksSheet> {
  Map<int, UnavailableBook>? _found;
  bool _failed = false;
  bool _removing = false;

  /// Asked to go, until a lookup says which of them went.
  final _asked = <int>{};

  List<int> get _ids => [for (final b in widget.books) b.id];

  List<int> get _removable => [
    for (final id in _ids)
      if (_found?[id]?.canRemove == true) id,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    final found = await widget.api.stacksUnavailableBooks(_ids);
    if (found != null && _asked.isNotEmpty) {
      widget.api.stacksForgetBooks(_asked.difference({for (final b in found) b.id}));
      _asked.clear();
    }
    if (!mounted) return;
    setState(() {
      _failed = found == null;
      if (found != null) _found = {for (final b in found) b.id: b};
    });
  }

  String _titleOf(int id) => _found?[id]?.title ?? widget.books.firstWhere((b) => b.id == id).title;

  Future<void> _remove(List<int> ids) async {
    final one = ids.length == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l = AppLocalizations.of(ctx)!;
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text(one ? 'Remove ${_titleOf(ids.single)}?' : 'Remove ${ids.length} books?'),
          content: Text(
            '${one ? 'Its details, reading progress and cover' : 'Their details, reading progress and covers'} '
            'are removed too. This cannot be undone.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.remove),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    setState(() => _removing = true);
    final result = await widget.api.stacksRemoveUnavailableBooks(ids);
    if (result != null) {
      _asked.addAll(ids);
      await _load();
    }
    if (!mounted) return;
    setState(() => _removing = false);
    String books(int n) => n == 1 ? '1 book' : '$n books';
    if (result == null) {
      showOverlayToast(context, 'Could not remove. Try again.', icon: Icons.error_outline_rounded);
    } else if (result.stillOnDisk > 0) {
      showOverlayToast(
        context,
        '${books(result.stillOnDisk)} found on disk again, so kept.',
        icon: Icons.info_outline_rounded,
      );
    } else if (result.removed > 0) {
      showOverlayToast(context, 'Removed ${books(result.removed)}.', icon: Icons.check_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final removable = _failed ? const <int>[] : _removable;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 20, end: 12, bottom: 4),
          child: SizedBox(
            height: 40,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.books.length == 1 ? 'Book unavailable' : 'Books unavailable',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (removable.length > 1)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: cs.error),
                    onPressed: _removing ? null : () => _remove(removable),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text('Remove all ${removable.length}'),
                  ),
              ],
            ),
          ),
        ),
        Flexible(child: _body(cs, tt)),
        SizedBox(height: 12 + MediaQuery.viewPaddingOf(context).bottom),
      ],
    );
  }

  Widget _body(ColorScheme cs, TextTheme tt) {
    if (_failed) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('These books did not load.', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: Text(AppLocalizations.of(context)!.retry)),
          ],
        ),
      );
    }
    final found = _found;
    if (found == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(heightFactor: 1, child: CircularProgressIndicator()),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: widget.books.length,
      separatorBuilder: (_, _) => Divider(height: 1, indent: 76, color: cs.outlineVariant.withValues(alpha: 0.35)),
      itemBuilder: (context, i) => _row(cs, tt, widget.books[i].id, found[widget.books[i].id]),
    );
  }

  Widget _row(ColorScheme cs, TextTheme tt, int id, UnavailableBook? book) {
    final (status, color) = switch (book?.missing) {
      true => ('Missing from disk', Colors.amber.shade700),
      false => ('Back in your library', cs.primary),
      null => ('No longer in your library', cs.onSurfaceVariant),
    };
    return InkWell(
      onTap: book == null
          ? null
          : () {
              Navigator.pop(context);
              widget.onOpenBook(id);
            },
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 20, end: 8, top: 10, bottom: 10),
        child: Row(
          children: [
            _Cover(
              url: book == null ? null : widget.api.getCoverUrl('$id', width: 200),
              headers: widget.api.mediaHeaders,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Opacity(
                opacity: book == null ? 0.6 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _titleOf(id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (book != null && book.details.isNotEmpty)
                      Text(
                        book.details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    Text(status, style: tt.bodySmall?.copyWith(color: color)),
                  ],
                ),
              ),
            ),
            if (book?.canRemove == true)
              IconButton(
                tooltip: 'Remove from library',
                color: cs.onSurfaceVariant,
                onPressed: _removing ? null : () => _remove([id]),
                icon: const Icon(Icons.delete_outline_rounded),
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
      child: Icon(Icons.menu_book_rounded, size: 18, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        width: 40,
        height: 58,
        child: url == null
            ? blank
            : CachedNetworkImage(
                imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                imageUrl: url,
                httpHeaders: headers,
                fit: BoxFit.cover,
                placeholder: (_, _) => blank,
                errorWidget: (_, _, _) => blank,
              ),
      ),
    );
  }
}
