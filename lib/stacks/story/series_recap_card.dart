import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/api_service.dart';
import '../listening/read_aloud.dart';
import 'series_recap.dart';
import 'story_client.dart';

/// Dawson's Stacks: "Previously in this series" on a book's page. Lists the
/// earlier books of each series the book is in, newest first, with the
/// recap of the book just before this one open.
class SeriesRecapCard extends StatefulWidget {
  final StoryClient client;
  final int bookId;

  /// A small cover for an earlier book.
  final Widget Function(int bookId)? cover;

  /// Opens an earlier book's page, where its story guide can be built.
  final void Function(int bookId)? onOpenBook;

  const SeriesRecapCard({super.key, required this.client, required this.bookId, this.cover, this.onOpenBook});

  @override
  State<SeriesRecapCard> createState() => _SeriesRecapCardState();
}

class _SeriesRecapCardState extends State<SeriesRecapCard> {
  SeriesRecap? _data;
  bool _failed = false;
  final Set<int> _expanded = {};
  int? _writing;
  final Map<int, String> _writeErrors = {};
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SeriesRecapCard old) {
    super.didUpdateWidget(old);
    if (old.bookId != widget.bookId) {
      setState(() {
        _data = null;
        _failed = false;
        _expanded.clear();
        _writeErrors.clear();
      });
      _load();
    }
  }

  Future<void> _load() async {
    final mine = ++_generation;
    try {
      final data = SeriesRecap.fromJson(await widget.client.seriesRecap(widget.bookId));
      if (!mounted || mine != _generation) return;
      setState(() {
        _data = data;
        _expanded
          ..clear()
          ..addAll(data.series.map((s) => s.earlier.last.bookId));
      });
    } on StacksApiException catch (e) {
      debugPrint('[Stacks] series recap failed for ${widget.bookId}: $e');
      // A server without the route, or a book that is gone: show nothing.
      if (mounted && mine == _generation && e.status != 404) setState(() => _failed = true);
    } catch (e) {
      debugPrint('[Stacks] series recap failed for ${widget.bookId}: $e');
      if (mounted && mine == _generation) setState(() => _failed = true);
    }
  }

  Future<void> _write(SeriesRecapBook book) async {
    if (_writing != null) return;
    setState(() {
      _writing = book.bookId;
      _writeErrors.remove(book.bookId);
    });
    try {
      final recap = StoryRecap.fromJson(await widget.client.writeRecap(book.bookId));
      if (!mounted) return;
      setState(() {
        for (final series in _data?.series ?? const <SeriesRecapSeries>[]) {
          for (final b in series.earlier) {
            if (b.bookId == book.bookId) b.recap = recap;
          }
        }
      });
    } catch (e) {
      final message = e is StacksApiException && (e.message?.isNotEmpty ?? false) ? e.message! : 'Could not write the recap.';
      if (mounted) setState(() => _writeErrors[book.bookId] = message);
    } finally {
      if (mounted) setState(() => _writing = null);
    }
  }

  void _toggle(int bookId) => setState(() => _expanded.contains(bookId) ? _expanded.remove(bookId) : _expanded.add(bookId));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final data = _data;
    if (_failed) {
      return Text('Could not load the series recap.', style: tt.bodySmall?.copyWith(color: cs.error));
    }
    if (data == null || data.series.isEmpty) return const SizedBox.shrink();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final series in data.series) ...[
        Row(children: [
          Icon(Icons.history_rounded, size: 18, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Previously in ${series.seriesName}',
                style: tt.titleSmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 8),
        for (final book in series.earlier.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _RecapBookTile(
              key: ValueKey('recap-${series.seriesId}-${book.bookId}'),
              client: widget.client,
              book: book,
              canWrite: data.canWrite,
              expanded: _expanded.contains(book.bookId),
              writing: _writing == book.bookId,
              busy: _writing != null,
              error: _writeErrors[book.bookId],
              cover: widget.cover,
              onToggle: () => _toggle(book.bookId),
              onWrite: () => _write(book),
              onOpenBook: widget.onOpenBook == null ? null : () => widget.onOpenBook!(book.bookId),
            ),
          ),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _RecapBookTile extends StatefulWidget {
  final StoryClient client;
  final SeriesRecapBook book;
  final bool canWrite;
  final bool expanded;
  final bool writing;
  final bool busy;
  final String? error;
  final Widget Function(int bookId)? cover;
  final VoidCallback onToggle;
  final VoidCallback onWrite;
  final VoidCallback? onOpenBook;

  const _RecapBookTile({
    super.key,
    required this.client,
    required this.book,
    required this.canWrite,
    required this.expanded,
    required this.writing,
    required this.busy,
    required this.error,
    required this.cover,
    required this.onToggle,
    required this.onWrite,
    required this.onOpenBook,
  });

  @override
  State<_RecapBookTile> createState() => _RecapBookTileState();
}

class _RecapBookTileState extends State<_RecapBookTile> {
  bool _chaptersOpen = false;
  bool _chaptersLoading = false;
  String? _chaptersError;
  List<ChapterSummary>? _chapters;

  Future<void> _toggleChapters() async {
    setState(() => _chaptersOpen = !_chaptersOpen);
    if (!_chaptersOpen || _chapters != null || _chaptersLoading) return;
    setState(() {
      _chaptersLoading = true;
      _chaptersError = null;
    });
    try {
      final chapters = chapterSummaries(await widget.client.guideContent(widget.book.bookId));
      if (mounted) setState(() => _chapters = chapters);
    } catch (e) {
      debugPrint('[Stacks] guide content failed for ${widget.book.bookId}: $e');
      if (mounted) setState(() => _chaptersError = 'Could not load the chapters.');
    } finally {
      if (mounted) setState(() => _chaptersLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final book = widget.book;
    final recap = book.recap;
    final parts = recap == null ? null : recapParts(recap.text);
    final number = book.numberLabel;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(children: [
              if (widget.cover != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(width: 36, height: 50, child: widget.cover!(book.bookId)),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (number != null)
                    Text(number.toUpperCase(),
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600)),
                  Text(book.displayTitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  if (!widget.expanded && parts != null && parts.paragraphs.isNotEmpty)
                    Text(parts.paragraphs.first,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              AnimatedRotation(
                turns: widget.expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: Icon(Icons.expand_more_rounded, color: cs.onSurfaceVariant),
              ),
            ]),
          ),
        ),
        if (widget.expanded)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.onSurface.withValues(alpha: 0.08)))),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (recap != null && parts != null) ..._recap(recap, parts, cs, tt)
              else if (book.hasGuide) ..._noRecap(cs, tt)
              else ..._noGuide(cs, tt),
              if (widget.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(widget.error!, style: tt.bodySmall?.copyWith(color: cs.error)),
                ),
              if (book.hasGuide) ..._chaptersBlock(cs, tt),
            ]),
          ),
      ]),
    );
  }

  List<Widget> _recap(StoryRecap recap, RecapParts parts, ColorScheme cs, TextTheme tt) {
    final body = tt.bodyMedium?.copyWith(height: 1.5);
    return [
      for (final (i, paragraph) in parts.paragraphs.indexed)
        Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 10), child: Text(paragraph, style: body)),
      if (parts.standing.isNotEmpty)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('WHERE THINGS STAND',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            for (final line in parts.standing)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('•  ', style: tt.bodyMedium),
                  Expanded(child: Text(line, style: tt.bodyMedium?.copyWith(height: 1.35))),
                ]),
              ),
          ]),
        ),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ReadAloudButton(text: spokenRecap(recap.text)),
        if (recap.writtenAt != null)
          Text('Written ${DateFormat.yMMMd().format(recap.writtenAt!.toLocal())}',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        if (recap.outdated)
          Text('The story guide was rebuilt after this recap was written.',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        if (widget.canWrite && recap.outdated)
          OutlinedButton.icon(
            onPressed: widget.busy ? null : widget.onWrite,
            icon: _writeIcon(Icons.refresh_rounded),
            label: Text(widget.writing ? 'Writing recap...' : 'Write again'),
          ),
      ]),
    ];
  }

  List<Widget> _noRecap(ColorScheme cs, TextTheme tt) => [
        Text(
          widget.canWrite ? 'No recap written yet.' : 'No recap written yet. Someone who can build story guides can write one.',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        if (widget.canWrite) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: widget.busy ? null : widget.onWrite,
            icon: _writeIcon(Icons.auto_awesome_rounded),
            label: Text(widget.writing ? 'Writing recap...' : 'Write recap'),
          ),
          const SizedBox(height: 4),
          Text('Uses your AI connection once, usually a cent or two.',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ];

  List<Widget> _noGuide(ColorScheme cs, TextTheme tt) => [
        Text('No story guide yet. Open the book and build one from its ebook to get a recap.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        if (widget.onOpenBook != null) ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: widget.onOpenBook, child: const Text('Open book')),
        ],
      ];

  List<Widget> _chaptersBlock(ColorScheme cs, TextTheme tt) {
    final chapters = _chapters;
    return [
      const SizedBox(height: 8),
      TextButton.icon(
        style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
        onPressed: _toggleChapters,
        icon: AnimatedRotation(
          turns: _chaptersOpen ? 0.5 : 0,
          duration: const Duration(milliseconds: 180),
          child: const Icon(Icons.expand_more_rounded, size: 18),
        ),
        label: Text(_chaptersOpen ? 'Hide chapters' : 'Chapter by chapter'),
      ),
      if (_chaptersOpen)
        if (_chaptersLoading)
          Row(children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text('Loading chapters...', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ])
        else if (_chaptersError != null)
          Text(_chaptersError!, style: tt.bodySmall?.copyWith(color: cs.error))
        else if (chapters != null && chapters.isEmpty)
          Text('This story guide has no chapter summaries.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant))
        else if (chapters != null)
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: cs.onSurface.withValues(alpha: 0.12)))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, chapter) in chapters.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(chapter.title ?? 'Part ${i + 1}',
                        style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(chapter.text, style: tt.bodyMedium?.copyWith(height: 1.4)),
                  ]),
                ),
            ]),
          ),
    ];
  }

  Widget _writeIcon(IconData icon) => widget.writing
      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
      : Icon(icon, size: 18);
}
