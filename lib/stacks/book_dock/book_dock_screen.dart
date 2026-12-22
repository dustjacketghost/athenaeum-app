import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/socket_service.dart';
import '../../widgets/absorb_page_header.dart';
import '../../widgets/expressive.dart';
import 'book_dock_counts.dart';
import 'book_dock_row.dart';
import 'book_dock_waiting.dart';

/// Athenaeum: Book Dock on a page of its own, as on the website, rather than
/// as one more library.
class BookDockScreen extends StatefulWidget {
  /// Searched for straight away.
  final String query;
  const BookDockScreen({super.key, this.query = ''});

  static Future<void> open(BuildContext context, {String query = ''}) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => BookDockScreen(query: query)));

  @override
  State<BookDockScreen> createState() => _BookDockScreenState();
}

class _BookDockScreenState extends State<BookDockScreen> {
  static const _pageSize = 50;

  late final _text = TextEditingController(text: widget.query);
  final _scroll = ScrollController();
  Timer? _typing;

  BookDockView _view = BookDockView.all;
  BookDockCounts? _counts;
  List<Map<String, dynamic>> _items = [];
  int _total = 0;
  bool _loading = true;
  bool _failed = false;
  bool _loadingMore = false;

  /// The last try for more brought nothing: a button asks again instead.
  bool _stalled = false;
  int _loads = 0;

  BookOrbitApiService? get _api {
    final api = context.read<AuthProvider>().apiService;
    return api is BookOrbitApiService ? api : null;
  }

  String get _query => _text.text.trim();

  @override
  void initState() {
    super.initState();
    SocketService()
      ..addItemUpdatedListener(_onUpdated)
      ..addItemRemovedListener(_onRemoved);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    SocketService()
      ..removeItemUpdatedListener(_onUpdated)
      ..removeItemRemovedListener(_onRemoved);
    _typing?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    unawaited(_loadCounts());
    await _loadFiles();
  }

  Future<void> _loadCounts() async {
    final api = _api;
    if (api == null) return;
    final counts = await api.stacksBookDockCounts();
    if (!mounted || counts == null) return;
    BookDockWaiting.seen(api, counts.total);
    setState(() => _counts = counts);
  }

  Future<void> _loadFiles() async {
    final load = ++_loads;
    setState(() => _loading = true);
    final page = await _api?.stacksBookDockFiles(view: _view, search: _query, limit: _pageSize);
    if (!mounted || load != _loads) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      _stalled = false;
      _failed = page == null;
      _items = page?.items ?? [];
      _total = page?.total ?? 0;
    });
  }

  Future<void> _loadMore() async {
    if (!mounted || _loading || _loadingMore) return;
    final load = _loads;
    setState(() {
      _loadingMore = true;
      _stalled = false;
    });
    // Counted from what is on screen, so files that left the list since don't
    // make the next page skip any.
    final page = await _api?.stacksBookDockFiles(
      view: _view,
      search: _query,
      page: _items.length ~/ _pageSize + 1,
      limit: _pageSize,
    );
    if (!mounted || load != _loads) return;
    final seen = {for (final i in _items) i['id']};
    final fresh = [
      for (final i in page?.items ?? const <Map<String, dynamic>>[])
        if (!seen.contains(i['id'])) i,
    ];
    setState(() {
      _loadingMore = false;
      _stalled = fresh.isEmpty;
      _items = [..._items, ...fresh];
      if (page != null) _total = page.total;
    });
  }

  void _onUpdated(Map<String, dynamic> item) {
    final index = _items.indexWhere((i) => i['id'] == item['id']);
    if (!mounted || index < 0) return;
    setState(() => _items = [..._items]..[index] = item);
    unawaited(_loadCounts());
  }

  void _onRemoved(Map<String, dynamic> data) {
    if (!mounted || data['libraryId'] != ApiService.bookDockLibraryId) return;
    final left = [
      for (final i in _items)
        if (i['id'] != data['id']) i,
    ];
    setState(() {
      if (left.length < _items.length && _total > 0) _total--;
      _items = left;
    });
    unawaited(_loadCounts());
  }

  void _pick(BookDockView view) {
    if (view == _view) return;
    _view = view;
    _restart();
  }

  void _onTyped(String _) {
    // Shows or hides the clear button and the chips' counts.
    setState(() {});
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), _restart);
  }

  void _clearSearch() {
    _typing?.cancel();
    _text.clear();
    _restart();
  }

  void _restart() {
    if (!mounted) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _loadFiles();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasMore = _items.length < _total;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(cs),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SearchBar(
                controller: _text,
                hintText: 'Search Book Dock',
                leading: const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.search_rounded)),
                trailing: [
                  if (_text.text.isNotEmpty)
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: _clearSearch,
                    ),
                ],
                textInputAction: TextInputAction.search,
                padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
                side: WidgetStatePropertyAll(BorderSide(color: cs.onSurface.withValues(alpha: 0.08))),
                onChanged: _onTyped,
              ),
            ),
            _chips(cs),
            SizedBox(height: 2, child: _loading ? const LinearProgressIndicator(minHeight: 2) : null),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: _items.isEmpty && !_loading
                    ? _empty(cs)
                    : ListView.separated(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                        itemCount: _items.length + (hasMore ? 1 : 0),
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, indent: 80, color: cs.outlineVariant.withValues(alpha: 0.35)),
                        itemBuilder: (_, i) =>
                            i < _items.length ? BookDockRow(key: ValueKey(_items[i]['id']), item: _items[i]) : _more(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(ColorScheme cs) {
    final total = _counts?.total ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: AbsorbPageHeader(
              title: 'Book Dock',
              padding: EdgeInsets.zero,
              trailing: total <= 0
                  ? null
                  : Semantics(
                      label: '$total waiting',
                      excludeSemantics: true,
                      child: Container(
                        margin: const EdgeInsetsDirectional.only(start: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(12)),
                        child: Text(
                          '$total',
                          style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ),
            ),
          ),
          IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            visualDensity: VisualDensity.compact,
            iconSize: 22,
            color: cs.onSurfaceVariant,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
        ],
      ),
    );
  }

  Widget _chips(ColorScheme cs) {
    final counts = _counts;
    if (counts == null || counts.total == 0) return const SizedBox(height: 10);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
        child: Row(
          children: [
            for (final view in BookDockView.values)
              if (view == BookDockView.all || view == _view || counts.of(view) > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _ViewChip(
                    view: view,
                    // The server counts everything waiting, not what a search finds.
                    count: _query.isEmpty ? counts.of(view) : null,
                    on: view == _view,
                    onTap: () => _pick(view),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _more() {
    if (_stalled) {
      return Center(
        child: TextButton(onPressed: _loadMore, child: const Text('Load more')),
      );
    }
    if (!_loadingMore) WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Center(child: SizedBox(width: 20, height: 20, child: AdaptiveSpinner(strokeWidth: 2))),
    );
  }

  Widget _empty(ColorScheme cs) {
    final (icon, text) = _failed
        ? (Icons.cloud_off_rounded, "Couldn't load Book Dock")
        : _query.isNotEmpty
        ? (
            Icons.search_off_rounded,
            _view == BookDockView.all ? 'Nothing in Book Dock matches' : 'Nothing under ${_view.label} matches',
          )
        : _view != BookDockView.all
        ? (LucideIcons.packageOpen, 'Nothing here')
        : (LucideIcons.packageOpen, 'Nothing waiting in Book Dock');
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 100),
        Icon(icon, size: 40, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
        const SizedBox(height: 12),
        Center(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        ),
      ],
    );
  }
}

class _ViewChip extends StatelessWidget {
  final BookDockView view;
  final int? count;
  final bool on;
  final VoidCallback onTap;
  const _ViewChip({required this.view, required this.count, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final tone = switch (view) {
      BookDockView.onHold => dark ? Colors.amber.shade300 : Colors.amber.shade900,
      BookDockView.error => cs.error,
      _ => null,
    };
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? cs.primary : cs.surfaceContainerHigh,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: view.label),
                  if (count != null)
                    TextSpan(
                      text: '  $count',
                      style: TextStyle(fontWeight: FontWeight.w800, color: on ? cs.onPrimary : tone),
                    ),
                ],
              ),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: on ? cs.onPrimary : cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
