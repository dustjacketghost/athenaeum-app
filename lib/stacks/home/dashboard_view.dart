// Athenaeum: the website dashboard on the app's Home screen. A greeting, the
// Reading Streak as a banner, and the other widgets as tiles: small ones two
// to a row, wide and large ones across the whole row. Tapping a tile opens the
// website's full card in a sheet; pressing and holding one changes its size.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../services/api_service.dart';
import '../../widgets/book_detail_sheet.dart';
import '../../screens/book_requests_screen.dart';
import 'dashboard_prefs.dart';
import 'dashboard_tiles.dart';
import 'dashboard_widgets.dart';
import 'start_book.dart';

/// What the dashboard needs from the server, so it can be tried with made-up answers.
class DashboardSource {
  final Future<Map<String, dynamic>> Function(Iterable<String> widgetIds) load;
  final Future<({String? name, String? username})> Function()? names;
  final Future<void> Function(int books)? saveGoal;
  final String? Function(int bookId) coverUrl;
  final Map<String, String> headers;

  /// Names the server and account, so a cover kept on the phone is never shown for another one.
  final String? cacheScope;
  final void Function(BuildContext context, int bookId)? openBook;

  /// Pick for Me's Start: plays or opens the book's main file, or the
  /// format [prefer] names (Listen or Read).
  final void Function(BuildContext context, PickForMeBook book, {StartWay? prefer})? startBook;

  /// Whether a book has an audiobook and an ebook, for Pick for Me's Listen and Read.
  final Future<({bool audio, bool ebook})> Function(int bookId)? formatsOf;
  final void Function(BuildContext context)? openRequests;

  const DashboardSource({
    required this.load,
    required this.coverUrl,
    this.names,
    this.saveGoal,
    this.headers = const {},
    this.cacheScope,
    this.openBook,
    this.startBook,
    this.formatsOf,
    this.openRequests,
  });

  factory DashboardSource.of(BookOrbitApiService api, {String? cacheScope}) => DashboardSource(
        load: api.stacksDashboardWidgets,
        names: api.stacksGreetingNames,
        saveGoal: api.stacksSaveReadingGoal,
        coverUrl: (id) => api.getCoverUrl('$id', width: 300),
        headers: api.mediaHeaders,
        cacheScope: cacheScope,
        openBook: (context, id) => showBookDetailSheet(context, '$id'),
        startBook: (context, book, {prefer}) =>
            stacksStartBook(context, book.book.bookId, fileFormat: book.fileFormat, prefer: prefer),
        formatsOf: (id) async => stacksBookFormats(await api.getLibraryItem('$id')),
        openRequests: (context) => BookRequestsScreen.open(context, openList: true),
      );
}

String? stacksHomeScope(AuthProvider auth) {
  final server = auth.serverUrl;
  final user = auth.userId ?? auth.username;
  return server == null || user == null ? null : '$server|$user';
}

/// The Home title: "Good afternoon, Hads", as the website's dashboard greets.
class StacksHomeGreeting extends StatelessWidget {
  final String fallbackTitle;
  const StacksHomeGreeting({super.key, required this.fallbackTitle});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final api = auth.apiService;
    if (api is! BookOrbitApiService) {
      final tt = Theme.of(context).textTheme;
      return Text(fallbackTitle, style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5));
    }
    return StacksGreeting(key: ValueKey(stacksHomeScope(auth)), names: api.stacksGreetingNames, fallbackName: auth.username);
  }
}

class StacksGreeting extends StatefulWidget {
  final Future<({String? name, String? username})> Function()? names;
  final String? fallbackName;
  final DateTime Function() now;
  const StacksGreeting({super.key, this.names, this.fallbackName, this.now = DateTime.now});

  @override
  State<StacksGreeting> createState() => _StacksGreetingState();
}

class _StacksGreetingState extends State<StacksGreeting> {
  String? _name;

  @override
  void initState() {
    super.initState();
    _name = dashboardGreetingName(username: widget.fallbackName);
    _load();
  }

  Future<void> _load() async {
    final names = widget.names;
    if (names == null) return;
    try {
      final n = await names();
      final name = dashboardGreetingName(name: n.name, username: n.username ?? widget.fallbackName);
      if (mounted && name != null) setState(() => _name = name);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final greeting = switch (dashboardGreeting(widget.now())) {
      DashboardGreeting.night => 'Good night,',
      DashboardGreeting.morning => 'Good morning,',
      DashboardGreeting.afternoon => 'Good afternoon,',
      DashboardGreeting.evening => 'Good evening,',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
            ),
            child: Icon(LucideIcons.sparkles, size: 18, color: cs.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('DASHBOARD',
                    style: TextStyle(fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                Text.rich(
                  TextSpan(text: '$greeting ', children: [
                    TextSpan(text: _name ?? 'there', style: TextStyle(color: cs.primary)),
                  ]),
                  key: const Key('dashboard-greeting'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 20, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: cs.onSurface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The dashboard for the signed-in account. Reloads when the library refreshes.
class StacksHomeDashboard extends StatelessWidget {
  const StacksHomeDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final api = auth.apiService;
    final scope = stacksHomeScope(auth);
    if (api is! BookOrbitApiService || scope == null) return const SizedBox.shrink();
    final refreshSignal = context.select<LibraryProvider, Object>((lib) => _SameList(lib.personalizedSections));
    return StacksDashboard(
      key: ValueKey(scope),
      source: DashboardSource.of(api, cacheScope: scope),
      scope: scope,
      refreshSignal: refreshSignal,
    );
  }
}

/// `select` compares lists item by item, so a refresh that brings back the
/// same shelves would go unseen. This compares the list itself.
class _SameList {
  final List<dynamic> list;
  const _SameList(this.list);

  @override
  bool operator ==(Object other) => other is _SameList && identical(other.list, list);

  @override
  int get hashCode => identityHashCode(list);
}

class StacksDashboard extends StatefulWidget {
  final DashboardSource source;
  final String scope;

  /// A new value here means the library was refreshed, so the widgets reload too.
  final Object? refreshSignal;
  final DashboardPrefs? prefs;
  const StacksDashboard({super.key, required this.source, required this.scope, this.refreshSignal, this.prefs});

  @override
  State<StacksDashboard> createState() => _StacksDashboardState();
}

class _StacksDashboardState extends State<StacksDashboard> {
  static const _minReloadGap = Duration(seconds: 20);

  late final DashboardPrefs _prefs = widget.prefs ?? DashboardPrefs.instance;
  Map<DashboardWidgetType, DashboardWidgetResult> _results = const {};
  bool _failed = false;
  DateTime? _askedAt;
  int _call = 0;

  @override
  void initState() {
    super.initState();
    _prefs.addListener(_onPrefs);
    // Reading the choices can already start the first load, through [_onPrefs].
    unawaited(_prefs.load(widget.scope).then((_) {
      if (mounted && _call == 0) _load();
    }));
  }

  @override
  void didUpdateWidget(StacksDashboard old) {
    super.didUpdateWidget(old);
    if (old.refreshSignal == widget.refreshSignal) return;
    final at = _askedAt;
    if (_failed || at == null || DateTime.now().difference(at) > _minReloadGap) _load();
  }

  @override
  void dispose() {
    _prefs.removeListener(_onPrefs);
    super.dispose();
  }

  void _onPrefs() {
    if (!mounted) return;
    setState(() {});
    if (_prefs.visible.any((t) => !_results.containsKey(t))) _load();
  }

  Future<void> _load() async {
    final visible = _prefs.visible;
    if (visible.isEmpty) return;
    final call = ++_call;
    _askedAt = DateTime.now();
    try {
      final results = parseDashboardWidgets(await widget.source.load([for (final t in visible) t.id]));
      if (!mounted || call != _call) return;
      setState(() {
        // Earlier answers stay for widgets still on show: one switched back on
        // while this was on its way was not asked for again. A hidden widget's
        // answer is dropped, so it loads afresh when shown.
        final shown = _prefs.visible.toSet();
        _results = {
          for (final e in _results.entries)
            if (shown.contains(e.key)) e.key: e.value,
          ...results,
        };
        _failed = false;
      });
    } catch (e) {
      debugPrint('[Stacks] dashboard widgets: $e');
      if (!mounted || call != _call) return;
      setState(() => _failed = true);
    }
  }

  bool _shown(DashboardWidgetType type) {
    // No book request access: the server answers null, and the website hides the card.
    if (type != DashboardWidgetType.upcomingReleases) return true;
    final r = _results[type];
    return r == null || r.failed || r.data != null;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _prefs.visible.where(_shown).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    Widget tile(DashboardWidgetType type) => DashboardTile(
          key: Key('dashboard-tile-${type.id}'),
          type: type,
          result: _results[type],
          loadFailed: _failed,
          source: widget.source,
          onChanged: _load,
          size: _prefs.sizeOf(type),
          onSize: dashboardWidgetResizable(type) ? (size) => _prefs.setSize(type, size) : null,
          onHide: () => _prefs.hide(type),
        );

    final rows = <Widget>[];
    DashboardWidgetType? waiting;
    void flush() {
      if (waiting != null) rows.add(tile(waiting!));
      waiting = null;
    }

    for (final type in visible) {
      if (!dashboardWidgetResizable(type) || _prefs.sizeOf(type) != DashboardWidgetSize.small) {
        flush();
        rows.add(tile(type));
      } else if (waiting == null) {
        waiting = type;
      } else {
        rows.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: tile(waiting!)),
            const SizedBox(width: 10),
            Expanded(child: tile(type)),
          ]),
        ));
        waiting = null;
      }
    }
    flush();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: rows,
      ),
    );
  }
}
