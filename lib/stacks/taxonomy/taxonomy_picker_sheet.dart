import 'package:flutter/material.dart';

import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import 'genre_icons.dart';
import 'taxonomy_lists.dart';
import 'taxonomy_widgets.dart';

/// Adds a word to a list (`genre` or `tag`) and answers its saved spelling,
/// or null when the server refused.
typedef AddListWord = Future<String?> Function(String name, String kind);

/// Opens the genre and tag picker, the app's copy of the website's pop-out
/// panel: every genre on the lists with its icon, then the tags under their
/// group headings. Each tap goes straight into the editor through [onChanged].
Future<void> showTaxonomyPicker(
  BuildContext context, {
  required GenreTagLists lists,
  required List<String> genres,
  required List<String> tags,
  required void Function(List<String> genres, List<String> tags) onChanged,
  AddListWord? addWord,
  bool startAtTags = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => TaxonomyPickerSheet(
      lists: lists,
      genres: genres,
      tags: tags,
      onChanged: onChanged,
      addWord: addWord,
      startAtTags: startAtTags,
    ),
  );
}

class TaxonomyPickerSheet extends StatefulWidget {
  const TaxonomyPickerSheet({
    super.key,
    required this.lists,
    required this.genres,
    required this.tags,
    required this.onChanged,
    this.addWord,
    this.startAtTags = false,
  });

  final GenreTagLists lists;
  final List<String> genres;
  final List<String> tags;
  final void Function(List<String> genres, List<String> tags) onChanged;

  /// Null when this account can't change the lists.
  final AddListWord? addWord;
  final bool startAtTags;

  @override
  State<TaxonomyPickerSheet> createState() => _TaxonomyPickerSheetState();
}

class _TaxonomyPickerSheetState extends State<TaxonomyPickerSheet> {
  final _search = TextEditingController();
  final _tagsHeading = GlobalKey();
  late GenreTagLists _lists = widget.lists;
  late List<String> _genres = [...widget.genres];
  late List<String> _tags = [...widget.tags];
  String _query = '';
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    if (widget.startAtTags) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final heading = _tagsHeading.currentContext;
        if (heading != null) Scrollable.ensureVisible(heading);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String word, String kind) {
    setState(() {
      if (kind == 'genre') {
        _genres = toggleWord(_genres, word);
      } else {
        _tags = toggleWord(_tags, word);
      }
    });
    widget.onChanged(_genres, _tags);
  }

  /// The typed search when no list word has that exact name.
  String? get _newWord {
    final name = _query.trim().replaceAll(RegExp(r'\s+'), ' ');
    return name.isEmpty || _lists.holds(name) ? null : name;
  }

  Future<void> _add(String kind) async {
    final name = _newWord;
    final addWord = widget.addWord;
    if (name == null || addWord == null || _adding) return;
    setState(() => _adding = true);
    final saved = await addWord(name, kind);
    if (!mounted) return;
    setState(() {
      _adding = false;
      if (saved == null) return;
      _lists = _lists.withWord(saved, kind);
      if (kind == 'genre' && !hasWord(_genres, saved)) _genres = [..._genres, saved];
      if (kind == 'tag' && !hasWord(_tags, saved)) _tags = [..._tags, saved];
      _search.clear();
      _query = '';
    });
    if (saved == null) {
      showOverlayToast(context, 'Could not save that change to your lists.', icon: Icons.error_outline_rounded);
      return;
    }
    widget.onChanged(_genres, _tags);
  }

  void _removeOffList(String word, String field) {
    setState(() {
      final key = pickerKey(word);
      if (field == 'genre') {
        _genres = [for (final w in _genres) if (pickerKey(w) != key) w];
      } else {
        _tags = [for (final w in _tags) if (pickerKey(w) != key) w];
      }
    });
    widget.onChanged(_genres, _tags);
  }

  int _countOn(Iterable<String> words, List<String> chosen) => words.where((w) => hasWord(chosen, w)).length;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final shownGenres = _lists.genres.where((w) => matchesQuery(w, _query)).toList();
    final shownTags = _lists.tags.where((w) => matchesQuery(w, _query)).toList();
    final groups = groupTags(shownTags, _lists.tagGroups);
    final offList = [
      for (final w in _genres) if (!hasWord(_lists.genres, w)) (word: w, field: 'genre'),
      for (final w in _tags) if (!hasWord(_lists.tags, w)) (word: w, field: 'tag'),
    ];
    final newWord = _newWord;
    final genreCount = _countOn(_lists.genres, _genres);
    final tagCount = _countOn(_lists.tags, _tags);

    Widget heading(String text, {String? hint, int count = 0}) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Row(children: [
            Text(text.toUpperCase(),
                style: tt.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700, letterSpacing: 1.2, color: cs.onSurfaceVariant)),
            if (hint != null) ...[
              const SizedBox(width: 6),
              Text(hint, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
            ],
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('$count', style: tt.labelSmall?.copyWith(color: cs.primary)),
              ),
            ],
          ]),
        );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Genres & tags', style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                '${genreCount == 1 ? '1 genre' : '$genreCount genres'} and '
                '${tagCount == 1 ? '1 tag' : '$tagCount tags'} chosen. Tap any that apply.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('taxonomyPickerSearch'),
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search genres and tags',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                        ),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              children: [
                if (newWord != null) _NewWordRow(
                  word: newWord,
                  canAdd: widget.addWord != null,
                  busy: _adding,
                  onAddGenre: () => _add('genre'),
                  onAddTag: () => _add('tag'),
                ),
                if (offList.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 6),
                    child: Text('On this book, not on your lists:',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final off in offList)
                      InputChip(
                        key: ValueKey('off-${off.field}-${off.word}'),
                        label: Text(off.word),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(color: cs.outline, style: BorderStyle.solid),
                        deleteButtonTooltipMessage: 'Remove ${off.word}',
                        onDeleted: () => _removeOffList(off.word, off.field),
                      ),
                  ]),
                ],
                if (shownGenres.isNotEmpty) ...[
                  heading('Genres', hint: 'usually 1 to 3'),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final word in shownGenres)
                      _WordPill(
                        word: word,
                        on: hasWord(_genres, word),
                        icon: genreIconFor(word),
                        onTap: () => _toggle(word, 'genre'),
                      ),
                  ]),
                ],
                Padding(
                  key: _tagsHeading,
                  padding: const EdgeInsets.only(top: 18),
                  child: Row(children: [
                    Icon(Icons.sell_outlined, size: 16, color: cs.onSurface),
                    const SizedBox(width: 6),
                    Text('Tags', style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
                  ]),
                ),
                for (final group in groups) ...[
                  heading(group.name ?? 'Other tags', count: _countOn(group.tags, _tags)),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final word in group.tags)
                      _WordPill(word: word, on: hasWord(_tags, word), onTap: () => _toggle(word, 'tag')),
                  ]),
                ],
                if (shownTags.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('No tags match.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Row(children: [
                Expanded(
                  child: Text('Changes go straight into the editor.',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
                FilledButton(
                  key: const Key('taxonomyPickerDone'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// One list word: filled with a tick when on this book, outlined when not.
class _WordPill extends StatelessWidget {
  const _WordPill({required this.word, required this.on, required this.onTap, this.icon});

  final String word;
  final bool on;
  final String? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = on ? cs.onPrimary : cs.onSurface;
    return Semantics(
      button: true,
      selected: on,
      label: word,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        key: ValueKey('picker-word-$word'),
        color: on ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.4),
        shape: StadiumBorder(side: on ? BorderSide.none : BorderSide(color: cs.outlineVariant)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (on) ...[Icon(Icons.check_rounded, size: 14, color: fg), const SizedBox(width: 4)],
              if (icon != null) ...[TaxonomyIcon(icon: icon, size: 14, color: fg), const SizedBox(width: 5)],
              Text(word, style: TextStyle(fontSize: 13, color: fg, fontWeight: on ? FontWeight.w600 : null)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Shown while the search names a word the lists don't have.
class _NewWordRow extends StatelessWidget {
  const _NewWordRow({
    required this.word,
    required this.canAdd,
    required this.busy,
    required this.onAddGenre,
    required this.onAddTag,
  });

  final String word;
  final bool canAdd;
  final bool busy;
  final VoidCallback onAddGenre;
  final VoidCallback onAddTag;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text('"$word" isn\'t on your lists.', style: tt.bodyMedium),
          if (canAdd) ...[
            OutlinedButton.icon(
              key: const Key('taxonomyPickerAddGenre'),
              onPressed: busy ? null : onAddGenre,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add genre'),
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
            OutlinedButton.icon(
              key: const Key('taxonomyPickerAddTag'),
              onPressed: busy ? null : onAddTag,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add tag'),
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ],
        ],
      ),
    );
  }
}
