import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/bookorbit_mapper.dart';

/// One edition of a book, as the website's book page lists it
/// (`LinkedBookSummary` in the fork's shared types).
class Edition {
  final int bookId;
  final String libraryName;
  final List<String> formats;
  final bool isLead;
  final String status;
  final String? editionName;
  final String? publisher;
  final int? publishedYear;
  final List<String> narrators;
  final double? percent;
  final bool finished;
  final DateTime? lastReadAt;

  const Edition({
    required this.bookId,
    required this.libraryName,
    required this.formats,
    this.isLead = false,
    this.status = 'present',
    this.editionName,
    this.publisher,
    this.publishedYear,
    this.narrators = const [],
    this.percent,
    this.finished = false,
    this.lastReadAt,
  });

  factory Edition.fromSummary(Map<String, dynamic> s) {
    final progress = s['progress'];
    return Edition(
      bookId: (s['bookId'] as num).toInt(),
      libraryName: s['libraryName'] as String? ?? '',
      formats: [for (final f in (s['formats'] as List? ?? const [])) '$f'.toLowerCase()],
      isLead: s['isLead'] == true,
      status: s['status'] as String? ?? 'present',
      editionName: s['editionName'] as String?,
      publisher: s['publisher'] as String?,
      publishedYear: (s['publishedYear'] as num?)?.toInt(),
      narrators: [for (final n in (s['narrators'] as List? ?? const [])) '$n'],
      percent: progress is Map ? (progress['percentage'] as num?)?.toDouble() : null,
      finished: progress is Map && progress['finished'] == true,
      lastReadAt: DateTime.tryParse(s['lastReadAt'] as String? ?? ''),
    );
  }

  /// The book itself, from its detail, when the server sends no `linkSelf`.
  factory Edition.fromDetail(Map<String, dynamic> d) {
    final self = d['linkSelf'];
    if (self is Map<String, dynamic>) return Edition.fromSummary(self);
    final formats = <String>{
      for (final f in (d['files'] as List? ?? const []).whereType<Map>())
        if ((f['role'] == 'content' || f['role'] == 'primary') && f['format'] is String) (f['format'] as String).toLowerCase(),
    }.toList();
    final narrators = (d['audioMetadata'] as Map?)?['narrators'];
    return Edition(
      bookId: (d['id'] as num).toInt(),
      libraryName: d['libraryName'] as String? ?? '',
      formats: formats,
      isLead: d['linkIsLead'] == true,
      status: d['status'] as String? ?? 'present',
      editionName: d['editionName'] as String?,
      publisher: d['publisher'] as String?,
      publishedYear: (d['publishedYear'] as num?)?.toInt(),
      narrators: [
        for (final n in (narrators as List? ?? const []))
          if (n is Map && n['name'] is String) n['name'] as String else if (n is String) n,
      ],
    );
  }

  bool get audioOnly => formats.isNotEmpty && formats.every(BookOrbitMapper.isAudioFormat);
  bool get missing => status == 'missing';
}

const editionLabelSeparator = ' · ';

String _baseLabel(Edition e) {
  final name = e.editionName?.trim() ?? '';
  if (name.isNotEmpty) return name;
  final narrator = e.narrators.map((n) => n.trim()).firstWhere((n) => n.isNotEmpty, orElse: () => '');
  if (narrator.isNotEmpty && e.audioOnly) return narrator;
  final publisher = e.publisher?.trim() ?? '';
  final year = e.publishedYear;
  if (publisher.isNotEmpty && year != null) return '$publisher$editionLabelSeparator$year';
  if (publisher.isNotEmpty) return publisher;
  if (year != null) return '$year';
  return e.libraryName;
}

/// The website's edition names: edition name, else an audiobook's narrator,
/// else publisher and year, else the library; namesakes get their library.
Map<int, String> editionLabels(List<Edition> editions) {
  final bases = [for (final e in editions) _baseLabel(e)];
  final counts = <String, int>{};
  for (final b in bases) {
    counts.update(b.toLowerCase(), (c) => c + 1, ifAbsent: () => 1);
  }
  return {
    for (var i = 0; i < editions.length; i++)
      editions[i].bookId: (counts[bases[i].toLowerCase()]! > 1 && bases[i] != editions[i].libraryName)
          ? '${bases[i]}$editionLabelSeparator${editions[i].libraryName}'
          : bases[i],
  };
}

/// The website's edition order: the main edition, then ones read (latest
/// first), then ones finished without reading, then ebooks before
/// audiobooks, newest first.
List<Edition> sortEditions(List<Edition> editions) {
  int readRank(Edition e) => e.lastReadAt != null ? 0 : (e.finished ? 1 : 2);
  int audioRank(Edition e) => e.audioOnly ? 1 : 0;
  return [...editions]..sort((a, b) {
      if (a.isLead != b.isLead) return a.isLead ? -1 : 1;
      if (readRank(a) != readRank(b)) return readRank(a) - readRank(b);
      if (a.lastReadAt != null && b.lastReadAt != null && a.lastReadAt != b.lastReadAt) {
        return b.lastReadAt!.compareTo(a.lastReadAt!);
      }
      if (audioRank(a) != audioRank(b)) return audioRank(a) - audioRank(b);
      if (a.publishedYear != b.publishedYear) {
        if (a.publishedYear == null) return 1;
        if (b.publishedYear == null) return -1;
        return b.publishedYear! - a.publishedYear!;
      }
      return a.bookId - b.bookId;
    });
}

/// Every edition of the book [detail] describes, itself included, in order.
/// Empty when it is not linked to any other.
List<Edition> bookEditions(Map<String, dynamic> detail) {
  final others = [
    for (final s in (detail['linkedBooks'] as List? ?? const []).whereType<Map<String, dynamic>>())
      if (s['bookId'] is num) Edition.fromSummary(s),
  ];
  if (others.isEmpty || detail['id'] is! num) return const [];
  return sortEditions([Edition.fromDetail(detail), ...others]);
}

/// How many editions a library card stands for, or 0 when it stands for one.
int cardEditionCount(Map<String, dynamic> item) {
  final count = (item['bookOrbit'] as Map?)?['editionCount'];
  return count is int && count > 1 ? count : 0;
}

/// The website's format chip colors.
const _formatColors = <String, Color>{
  'epub': Color(0xFF16A34A),
  'kepub': Color(0xFF0D9488),
  'mobi': Color(0xFF6366F1),
  'azw3': Color(0xFF14B8A6),
  'azw': Color(0xFF0EA5E9),
  'fb2': Color(0xFFEC4899),
  'djvu': Color(0xFF64748B),
  'txt': Color(0xFF78716C),
  'pdf': Color(0xFFDC2626),
  'cbz': Color(0xFF3B82F6),
  'cbr': Color(0xFFF97316),
  'cb7': Color(0xFF8B5CF6),
  'cbx': Color(0xFFC026D3),
  'm4b': Color(0xFFF59E0B),
  'm4a': Color(0xFFEAB308),
  'mp3': Color(0xFF22C55E),
  'opus': Color(0xFF06B6D4),
  'ogg': Color(0xFF84CC16),
  'flac': Color(0xFF10B981),
};

Color formatColor(String format) => _formatColors[format.toLowerCase()] ?? const Color(0xFF6B7280);

/// "Editions" on a book page: a pill per edition with its formats, name and
/// your progress, the open one highlighted. Tapping another opens it. Draws
/// nothing for a book with no linked editions.
class EditionsRow extends StatefulWidget {
  final int bookId;
  final Future<Map<String, dynamic>> Function(int bookId) loadBook;
  final ValueChanged<int> onOpen;

  /// Changes when the open book was fetched again; the row then reloads.
  final int revision;

  const EditionsRow({
    super.key,
    required this.bookId,
    required this.loadBook,
    required this.onOpen,
    this.revision = 0,
  });

  @override
  State<EditionsRow> createState() => _EditionsRowState();
}

class _EditionsRowState extends State<EditionsRow> {
  List<Edition> _editions = const [];
  Map<int, String> _labels = const {};
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(EditionsRow old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final editions = bookEditions(await widget.loadBook(widget.bookId));
      if (!mounted || request != _request) return;
      setState(() {
        _editions = editions;
        _labels = editionLabels(editions);
      });
    } catch (e) {
      debugPrint('[Stacks] editions for ${widget.bookId}: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_editions.length < 2) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SingleChildScrollView(
        key: const ValueKey('editions-row'),
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          Text('Editions', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(width: 8),
          for (final e in _editions) ...[
            _EditionPill(
              edition: e,
              label: _labels[e.bookId] ?? e.libraryName,
              current: e.bookId == widget.bookId,
              onTap: e.bookId == widget.bookId ? null : () => widget.onOpen(e.bookId),
            ),
            const SizedBox(width: 6),
          ],
        ]),
      ),
    );
  }
}

class _EditionPill extends StatelessWidget {
  final Edition edition;
  final String label;
  final bool current;
  final VoidCallback? onTap;

  const _EditionPill({required this.edition, required this.label, required this.current, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = current ? cs.primary : cs.onSurface;
    final percent = edition.percent;
    return Semantics(
      button: onTap != null,
      selected: current,
      label: '$label, ${edition.formats.map((f) => f.toUpperCase()).join(', ')}, in ${edition.libraryName}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: current ? cs.primary.withValues(alpha: 0.14) : cs.surface,
        shape: StadiumBorder(side: BorderSide(color: current ? cs.primary.withValues(alpha: 0.6) : cs.outlineVariant)),
        child: InkWell(
          key: ValueKey('edition-${edition.bookId}'),
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final f in edition.formats) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: formatColor(f).withValues(alpha: 0.15),
                    border: Border.all(color: formatColor(f).withValues(alpha: 0.4)),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(f.toUpperCase(),
                      style: TextStyle(
                          fontSize: 9, height: 1.4, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: formatColor(f))),
                ),
                const SizedBox(width: 4),
              ],
              const SizedBox(width: 2),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg)),
              if (edition.missing) ...[
                const SizedBox(width: 4),
                Icon(LucideIcons.triangleAlert, size: 12, color: cs.onSurfaceVariant),
              ] else if (edition.finished) ...[
                const SizedBox(width: 4),
                Icon(LucideIcons.check, size: 14, color: fg),
              ] else if (percent != null) ...[
                const SizedBox(width: 6),
                Text('${percent.round()}%',
                    style: TextStyle(
                        fontSize: 11,
                        color: current ? cs.primary : cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// The website's card pill for a book standing for several editions.
class CoverEditionsPill extends StatelessWidget {
  final Map<String, dynamic> item;
  const CoverEditionsPill({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final count = cardEditionCount(item);
    if (count == 0) return const SizedBox.shrink();
    return Semantics(
      label: '$count editions',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('cover-editions-pill'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.layers, size: 9, color: Colors.white),
          const SizedBox(width: 3),
          Text('$count', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700, height: 1.3)),
        ]),
      ),
    );
  }
}
