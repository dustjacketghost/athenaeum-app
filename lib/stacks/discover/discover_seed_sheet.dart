import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../site_icons.dart';
import 'discover.dart';
import 'discover_client.dart';
import 'discover_env.dart' show DiscoverSheetTitle;
import 'discover_tabs.dart' show DiscoverFailed;

/// What For you starts from: the reader's own reading, one of their
/// collections or Smart Scopes, or books they pick.
Future<DiscoverSeed?> showDiscoverSeedSheet(BuildContext context, DiscoverClient client, DiscoverSeed now) async {
  final choice = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      maxChildSize: 0.95,
      builder: (_, scroll) => _SeedList(client: client, now: now, scroll: scroll),
    ),
  );
  if (choice is DiscoverSeed) return choice;
  if (choice == null || !context.mounted) return null;
  return showModalBottomSheet<DiscoverSeed>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _BookPicker(client: client),
  );
}

class _SeedList extends StatefulWidget {
  final DiscoverClient client;
  final DiscoverSeed now;
  final ScrollController scroll;
  const _SeedList({required this.client, required this.now, required this.scroll});

  @override
  State<_SeedList> createState() => _SeedListState();
}

class _SeedListState extends State<_SeedList> {
  List<DiscoverSeed>? _collections;
  List<DiscoverSeed> _scopes = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    List<DiscoverSeed> named(List<dynamic> rows, DiscoverSeed Function(int, String) make) => [
          for (final r in rows)
            if (r is Map && r['id'] is num) make((r['id'] as num).toInt(), '${r['name'] ?? ''}'),
        ];
    try {
      final found = await widget.client.seeds();
      if (!mounted) return;
      setState(() {
        _collections = named(found.collections, DiscoverSeed.collection);
        _scopes = named(found.scopes, DiscoverSeed.scope);
      });
    } catch (e) {
      debugPrint('[Stacks] discover seeds: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget row(IconData icon, DiscoverSeed seed) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: Icon(icon, size: 21, color: cs.primary),
          title: Text(seed.label, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: seed.key == widget.now.key
              ? Icon(SiteIcons.check, size: 18, color: cs.primary, semanticLabel: 'Chosen')
              : null,
          onTap: () => Navigator.pop(context, seed),
        );
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
        );
    final collections = _collections;
    return ListView(controller: widget.scroll, children: [
      const DiscoverSheetTitle('Based on'),
      row(LucideIcons.bookOpen, DiscoverSeed.reading),
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: Icon(SiteIcons.search, size: 21, color: cs.primary),
        title: const Text('Choose books'),
        onTap: () => Navigator.pop(context, true),
      ),
      if (_failed)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text("Couldn't load your collections"),
          trailing: TextButton(onPressed: _load, child: const Text('Try again')),
        )
      else if (collections == null)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
        )
      else ...[
        if (collections.isNotEmpty) heading('Collections'),
        for (final c in collections) row(SiteIcons.library, c),
        if (_scopes.isNotEmpty) heading('Smart Scopes'),
        for (final s in _scopes) row(SiteIcons.slidersHorizontal, s),
      ],
      const SizedBox(height: 16),
    ]);
  }
}

typedef _Found = ({int id, String title, String library});

class _BookPicker extends StatefulWidget {
  final DiscoverClient client;
  const _BookPicker({required this.client});

  @override
  State<_BookPicker> createState() => _BookPickerState();
}

class _BookPickerState extends State<_BookPicker> {
  final _picked = <int, _Found>{};
  List<_Found> _found = const [];
  String _searchedFor = '';

  /// The search that did not come through.
  String? _failed;
  Timer? _debounce;
  int _turn = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text.trim()));
  }

  Future<void> _search(String q) async {
    final turn = ++_turn;
    if (q.length < 2) {
      return setState(() {
        _found = const [];
        _searchedFor = '';
        _failed = null;
      });
    }
    try {
      final rows = await widget.client.searchBooks(q);
      if (!mounted || turn != _turn) return;
      setState(() {
        _searchedFor = q;
        _failed = null;
        _found = [
          for (final r in rows)
            if (r is Map && r['id'] is num)
              (id: (r['id'] as num).toInt(), title: '${r['title'] ?? 'Untitled'}', library: '${r['libraryName'] ?? ''}'),
        ];
      });
    } catch (e) {
      debugPrint('[Stacks] discover book search: $e');
      if (!mounted || turn != _turn) return;
      setState(() {
        _found = const [];
        _failed = q;
      });
    }
  }

  void _toggle(_Found b) => setState(() {
        if (_picked.remove(b.id) == null && _picked.length < DiscoverSeed.maxPicked) _picked[b.id] = b;
      });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final n = _picked.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(SiteIcons.search, size: 19),
              hintText: 'Search your library',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
            ),
            onChanged: _onSearch,
          ),
          if (n > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(spacing: 6, children: [
                  for (final b in _picked.values)
                    InputChip(
                      label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      deleteButtonTooltipMessage: 'Remove ${b.title}',
                      onDeleted: () => _toggle(b),
                    ),
                ]),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: _failed != null
                ? DiscoverFailed(text: "Couldn't search your library", onRetry: () => _search(_failed!))
                : _found.isEmpty && _searchedFor.isNotEmpty
                ? Center(child: Text('No books found', style: TextStyle(color: cs.onSurfaceVariant)))
                : ListView(children: [
                    for (final b in _found)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: _picked.containsKey(b.id),
                        onChanged: n >= DiscoverSeed.maxPicked && !_picked.containsKey(b.id) ? null : (_) => _toggle(b),
                        title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: b.library.isEmpty ? null : Text(b.library),
                      ),
                  ]),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: n == 0 ? null : () => Navigator.pop(context, DiscoverSeed.books(_picked.keys.toList())),
            child: Text(n == 0 ? 'Use books' : 'Use $n book${n == 1 ? '' : 's'}'),
          ),
        ]),
      ),
    );
  }
}
