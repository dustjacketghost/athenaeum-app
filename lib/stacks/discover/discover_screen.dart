import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/library_provider.dart';
import '../../services/api_service.dart';
import '../../services/player_settings.dart';
import '../account_prefs.dart';
import '../brand/title_font.dart';
import '../layout/header_pill.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../releases/new_releases.dart';
import '../releases/release_calendar.dart';
import '../releases/release_store_badges.dart' show StoreIcons;
import '../series/series_books.dart';
import '../site_icons.dart';
import 'discover.dart';
import 'discover_client.dart';
import 'discover_covers.dart';
import 'discover_env.dart';
import 'discover_filter_sheet.dart';
import 'discover_rows.dart';
import 'discover_seed_sheet.dart';
import 'discover_settings_screen.dart';
import 'discover_store.dart';
import 'discover_tabs.dart';

enum DiscoverTab {
  forYou('For you'),
  soon('Coming soon'),
  saved('Saved');

  final String label;
  const DiscoverTab(this.label);
}

/// How Coming soon is laid out. The covers are saved as `list`, their name
/// from the New Releases page.
enum DiscoverView {
  covers('Covers', Icons.grid_view_rounded, 'list'),
  list('List', Icons.view_list_rounded, 'rows'),
  calendar('Calendar', LucideIcons.calendarDays, 'calendar');

  final String label;
  final IconData icon;
  final String saved;
  const DiscoverView(this.label, this.icon, this.saved);
}

/// The website's Discover: suggestions from outside the library, books on the
/// way from followed authors and series, and what was saved from either.
class DiscoverScreen extends StatefulWidget {
  final DiscoverClient client;
  final StoreIcons? icons;
  final SeriesBooksClient? series;

  /// The tab to open on. Without one it is the first the account has.
  final DiscoverTab? tab;

  /// The library whose cover shape the covers take.
  final String? libraryId;
  final DateTime? today;
  const DiscoverScreen({super.key, required this.client, this.icons, this.series, this.tab, this.libraryId, this.today});

  static Future<void> open(BuildContext context, BookOrbitApiService api, {DiscoverTab? tab}) {
    final libraryId = context.read<LibraryProvider?>()?.selectedLibraryId;
    return Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DiscoverScreen(
          client: BookOrbitDiscoverClient(api),
          icons: StoreIcons(api.baseUrl, api.mediaHeaders),
          series: BookOrbitSeriesBooksClient(api),
          tab: tab,
          libraryId: libraryId,
        ),
      ),
    );
  }

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  static const _viewKey = 'stacks.newReleases.view';
  static const _dayViewKey = 'stacks.newReleases.dayView';

  late final _store = DiscoverStore(widget.client);
  late final _env = DiscoverEnv(
      store: _store, onSeed: _pickSeed, icons: widget.icons, series: widget.series, today: widget.today);
  late DiscoverTab? _tab = widget.tab;
  DiscoverSeed _seed = DiscoverSeed.reading;
  DiscoverView _view = DiscoverView.covers;

  /// How the calendar shows the chosen day's books.
  DiscoverView _dayView = DiscoverView.covers;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
    unawaited(_readView());
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _store.start();
    if (!mounted || _store.access == null) return;
    _opened();
    if (_store.access!.releases) {
      final domain = await widget.client.releases.amazonDomain();
      if (mounted) _env.amazonDomain = domain;
    }
  }

  Future<void> _readView() async {
    final saved = await AccountPrefs.getString(_viewKey);
    final day = await AccountPrefs.getString(_dayViewKey);
    final tall = await PlayerSettings.getRectangleCoversFor(widget.libraryId);
    if (!mounted) return;
    setState(() {
      _env.squareCovers = !tall;
      _dayView = day == DiscoverView.list.saved ? DiscoverView.list : DiscoverView.covers;
      _view = DiscoverView.values.firstWhere((v) => v.saved == saved, orElse: () => DiscoverView.covers);
    });
  }

  List<DiscoverTab> get _tabs {
    final a = _store.access;
    if (a == null) return const [];
    return [
      if (a.suggestions) DiscoverTab.forYou,
      if (a.soon) DiscoverTab.soon,
      if (a.suggestions) DiscoverTab.saved,
    ];
  }

  DiscoverTab? get _current => _tabs.contains(_tab) ? _tab : _tabs.firstOrNull;

  /// Reads what the open tab shows, once it is on screen.
  void _opened() {
    switch (_current) {
      case DiscoverTab.forYou:
        _openList(_store.listOf(_seed));
      case DiscoverTab.soon:
        if (!_store.access!.releases) {
          _openList(_store.releaseList);
        } else if (_store.overview == null && !_store.overviewLoading) {
          unawaited(_store.loadOverview());
        }
      case DiscoverTab.saved:
        if (_store.acknowledged) unawaited(_store.loadSavedCount());
      case null:
    }
  }

  void _openList(DiscoverList list) {
    list.open();
    if (list.asked && list.waiting && !_store.acknowledged) unawaited(_show(list));
  }

  void _select(int i) {
    setState(() => _tab = _tabs[i]);
    _opened();
  }

  void _pickSeed(DiscoverSeed seed) {
    setState(() {
      _seed = seed;
      _tab = DiscoverTab.forYou;
    });
    _opened();
  }

  /// Looks suggestions up, after saying once what that sends to the sites.
  Future<void> _show(DiscoverList list) async {
    if (!_store.acknowledged) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Find books on other sites?'),
          content: Text('To find suggestions, the server sends ${_siteNames()} the title and author of the books '
              'it starts from. Your ratings and reading history stay on the server.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Show suggestions')),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await _store.acknowledge();
      } catch (e) {
        debugPrint('[Stacks] discover notice: $e');
      }
    }
    await list.load();
  }

  String _siteNames() => _store.sources.map(discoverSourceName).join(' and ');

  /// The calendar is drawn from followed books, so only New Releases has it.
  List<DiscoverView> get _views => [
        for (final v in DiscoverView.values)
          if (v != DiscoverView.calendar || _store.access!.releases) v,
      ];

  DiscoverView get _shownView => _views.contains(_view) ? _view : DiscoverView.covers;

  void _setView(DiscoverView view) {
    setState(() => _view = view);
    unawaited(AccountPrefs.setString(_viewKey, view.saved));
  }

  void _setDayView(DiscoverView view) {
    setState(() => _dayView = view);
    unawaited(AccountPrefs.setString(_dayViewKey, view.saved));
  }

  Future<void> _openSettings([DiscoverSection? section]) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DiscoverSettingsScreen(env: _env, section: section)));

  Future<void> _chooseSeed() async {
    final seed = await showDiscoverSeedSheet(context, widget.client, _seed);
    if (seed != null && mounted) _pickSeed(seed);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([_store, RatingMemory.scale]),
            builder: (context, _) {
              final tabs = _tabs;
              final current = _current;
              return Column(children: [
                DiscoverHeader(title: 'Discover', actions: [
                  if (current == DiscoverTab.soon) _ViewButton(views: _views, view: _shownView, onPick: _setView),
                  if (current != null)
                    HeaderPill(
                      tooltip: 'Discover settings',
                      onTap: _openSettings,
                      child: const Icon(Icons.settings_outlined),
                    ),
                ]),
                if (tabs.length > 1)
                  LineTabs(
                    labels: [for (final t in tabs) t.label],
                    selected: tabs.indexOf(current!),
                    onSelect: _select,
                    counts: {tabs.indexOf(DiscoverTab.saved): _store.savedCount ?? 0},
                  ),
                Expanded(child: _body(context, current)),
              ]);
            },
          ),
        ),
      );

  Widget _body(BuildContext context, DiscoverTab? current) {
    if (_store.access == null) {
      return _store.accessFailed
          ? DiscoverFailed(text: "Couldn't load Discover", onRetry: () => unawaited(_start()))
          : const Center(child: CircularProgressIndicator());
    }
    return switch (current) {
      null => const SingleChildScrollView(child: DiscoverEmpty(icon: LucideIcons.compass, text: 'Discover is turned off')),
      DiscoverTab.forYou => _forYou(context),
      DiscoverTab.soon => _store.access!.releases ? _soon(context) : _releaseList(context),
      DiscoverTab.saved => _SavedTab(env: _env),
    };
  }

  // For you.

  Widget _forYou(BuildContext context) {
    final list = _store.listOf(_seed);
    final filters = _store.filters;
    final sources = _store.sources;
    final all = list.books.where(_store.isShown).toList();
    final books = [for (final b in all) if (filters.passes(b, sources)) b];
    return _SuggestionPage(
      key: ValueKey(_seed.key),
      list: list,
      siteNames: _siteNames(),
      noMatch: 'No matching books found on ${_siteNames()}',
      showWords: 'Show suggestions',
      moreWords: 'More suggestions',
      onShow: () => _show(list),
      any: all.isNotEmpty,
      header: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(spacing: 8, children: [
          _FilterChip(lead: 'Based on', label: _seed.label, menu: true, onTap: _chooseSeed),
          if (sources.length > 1)
            _FilterChip(
              label: discoverFormats[filters.format]!,
              on: filters.format != 'all',
              menu: true,
              onTap: () => showDiscoverFormatSheet(context, _env),
            ),
          if (sources.isNotEmpty)
            _FilterChip(
              label: ratingFilterLabel(filters, sources),
              on: filters.cutoffs(sources).isNotEmpty,
              menu: true,
              onTap: () => showDiscoverRatingSheet(context, _env),
            ),
          _FilterChip(
            label: 'Skip later books in a series',
            on: filters.skipSequels,
            onTap: () => _store.setFilters(filters.copyWith(skipSequels: !filters.skipSequels)),
          ),
        ]),
      ),
      slivers: [
        if (all.isNotEmpty && books.isEmpty)
          SliverToBoxAdapter(
            child: DiscoverEmpty(
              icon: SiteIcons.slidersHorizontal,
              text: 'Nothing matches these filters',
              action: 'Clear filters',
              onAction: () => _store.setFilters(const DiscoverFilters()),
            ),
          ),
        SliverCoverGrid(env: _env, books: books),
      ],
    );
  }

  // Coming soon for an account without New Releases: Discover's own list, from Audible.

  Widget _releaseList(BuildContext context) {
    final list = _store.releaseList;
    final today = dayKey(_env.today);
    final books = [for (final b in list.books) if (_store.isShown(b) && b.releaseDay != null) b];
    final ahead = [for (final b in books) if (b.releaseDate!.compareTo(today) > 0) b]
      ..sort((a, b) => a.releaseDate!.compareTo(b.releaseDate!));
    final recent = [for (final b in books) if (b.releaseDate!.compareTo(today) <= 0) b]
      ..sort((a, b) => b.releaseDate!.compareTo(a.releaseDate!));
    return _SuggestionPage(
      list: list,
      siteNames: 'Audible',
      noMatch: 'Rate a book highly or finish one to see new books from its author',
      showWords: 'Check for new books',
      moreWords: 'Check more authors',
      onShow: () => _show(list),
      any: books.isNotEmpty,
      slivers: [
        if (ahead.isNotEmpty) ..._days(ahead),
        if (recent.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: _shownView == DiscoverView.list && ahead.isNotEmpty ? 22 : 0, bottom: 10),
              child: Text('Just out', style: Theme.of(context).textTheme.sectionTitle?.copyWith(fontSize: 19)),
            ),
          ),
          if (_shownView == DiscoverView.list)
            SliverBookRows(env: _env, books: recent)
          else
            SliverCoverGrid(env: _env, books: recent, showDates: true),
        ],
      ],
    );
  }

  List<Widget> _days(List<DiscoverBook> books) => _shownView == DiscoverView.list
      ? [SliverBookRows(env: _env, books: books)]
      : [
          for (final (:day, books: group) in byReleaseDay(books)) ...[
            SliverToBoxAdapter(child: ReleaseDayHeading(day: day, today: _env.today)),
            SliverCoverGrid(key: ValueKey('day-$day'), env: _env, books: group, day: day),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
          ],
        ];

  // Coming soon from followed authors and series.

  Widget _soon(BuildContext context) {
    final o = _store.overview;
    final cs = Theme.of(context).colorScheme;
    if (o == null) {
      return _store.overviewFailed
          ? DiscoverFailed(text: "Couldn't load Coming soon", onRetry: () => unawaited(_store.loadOverview()))
          : const Center(child: CircularProgressIndicator());
    }
    final books = _store.comingSoon;
    final calendar = _shownView == DiscoverView.calendar;
    return RefreshIndicator(
      onRefresh: _store.loadOverview,
      child: CustomScrollView(
        key: const PageStorageKey('discover-soon'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverList.list(children: [
              if (_store.overviewFailed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text("Couldn't refresh. Pull down to try again.", style: TextStyle(color: cs.error)),
                ),
              if (!o.anySource) const _NoSources(),
              if (o.pendingChecks > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(spacing: 8, children: [
                    const SizedBox.square(dimension: 13, child: CircularProgressIndicator(strokeWidth: 1.5)),
                    Expanded(
                      child: Text('Looking up ${o.pendingChecks} followed name${o.pendingChecks == 1 ? '' : 's'}',
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    ),
                  ]),
                ),
              if (books.isEmpty && !calendar)
                o.followTotal == 0
                    ? DiscoverEmpty(
                        icon: SiteIcons.calendarClock,
                        text: "You're not following anyone yet",
                        action: 'Choose who to follow',
                        onAction: () => _openSettings(DiscoverSection.following),
                      )
                    : const DiscoverEmpty(icon: SiteIcons.calendarClock, text: 'Nothing coming up yet'),
            ]),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: calendar
                ? ReleaseCalendar(
                    items: [for (final b in books) b.release!],
                    today: _env.today,
                    dayAction: _DaySwitch(view: _dayView, onPick: _setDayView),
                    dayBuilder: (day, items) {
                      final ids = {for (final i in items) i.id};
                      final shown = [for (final b in books) if (ids.contains(b.release!.id)) b];
                      return _dayView == DiscoverView.list
                          ? SliverBookRows(env: _env, books: shown)
                          : SliverCoverGrid(env: _env, books: shown, day: day);
                    },
                  )
                : SliverMainAxisGroup(slivers: books.isEmpty ? const [] : _days(books)),
          ),
        ],
      ),
    );
  }
}

/// Covers or a list for the calendar's chosen day.
class _DaySwitch extends StatelessWidget {
  final DiscoverView view;
  final ValueChanged<DiscoverView> onPick;
  const _DaySwitch({required this.view, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.onSurface.withValues(alpha: 0.05),
      shape: StadiumBorder(side: BorderSide(color: cs.onSurface.withValues(alpha: 0.12))),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final v in const [DiscoverView.covers, DiscoverView.list])
          Tooltip(
            message: v.label,
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              selected: v == view,
              label: v.label,
              child: InkWell(
                onTap: () => onPick(v),
                child: Container(
                  width: 46,
                  height: 36,
                  color: v == view ? cs.primary.withValues(alpha: 0.18) : null,
                  child: Icon(v.icon, size: 18, color: v == view ? cs.primary : cs.onSurfaceVariant),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ViewButton extends StatelessWidget {
  final List<DiscoverView> views;
  final DiscoverView view;
  final ValueChanged<DiscoverView> onPick;
  const _ViewButton({required this.views, required this.view, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MenuAnchor(
      alignmentOffset: const Offset(-64, 6),
      style: MenuStyle(
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
      menuChildren: [
        for (final v in views)
          Semantics(
            selected: v == view,
            child: MenuItemButton(
              leadingIcon: Icon(v.icon, size: 19, color: v == view ? cs.primary : cs.onSurfaceVariant),
              onPressed: () => onPick(v),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Text(v.label, style: TextStyle(color: v == view ? cs.primary : cs.onSurface)),
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => HeaderPill(
        tooltip: 'View: ${view.label}',
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
        child: Icon(view.icon),
      ),
    );
  }
}

/// A list of suggestions with its state: not asked yet, looking, nothing
/// found, or the covers and a way to get more.
class _SuggestionPage extends StatelessWidget {
  final DiscoverList list;
  final String siteNames;
  final String noMatch;
  final String showWords;
  final String moreWords;
  final VoidCallback onShow;

  /// Whether any loaded book is still to be shown, filters aside.
  final bool any;
  final Widget? header;
  final List<Widget> slivers;
  const _SuggestionPage({
    super.key,
    required this.list,
    required this.siteNames,
    required this.noMatch,
    required this.showWords,
    required this.moreWords,
    required this.onShow,
    required this.any,
    required this.slivers,
    this.header,
  });

  String? get _message {
    if (list.loading) return null;
    if (list.cooling) return 'Lookups are paused for a moment. Try again shortly.';
    if (any) return list.partial ? "Some suggestions couldn't be loaded" : null;
    return switch (list.outcome) {
      null => null,
      'unavailable' => 'Suggestions are unavailable right now',
      'noMatch' => noMatch,
      'allOwned' => 'Every suggested book is already in your library',
      'empty' => 'No related books found',
      _ => list.hasMore ? null : 'No more suggestions to show',
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final message = _message;
    final retry = list.partial || list.outcome == 'unavailable';
    final idle = !list.loading && !list.cooling;
    return CustomScrollView(slivers: [
      if (header != null)
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(top: 14), child: header)),
      const SliverToBoxAdapter(child: SizedBox(height: 14)),
      if (list.waiting)
        SliverToBoxAdapter(
          child: DiscoverEmpty(
            icon: LucideIcons.compass,
            text: 'Suggestions come from $siteNames',
            action: showWords,
            onAction: onShow,
          ),
        ),
      if (list.loading && !any)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 72),
            child: Center(child: CircularProgressIndicator(semanticsLabel: 'Looking for related books')),
          ),
        ),
      if (message != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, any ? 0 : 40, 16, 14),
            child: Semantics(
              liveRegion: true,
              child: Text(message,
                  textAlign: any ? TextAlign.start : TextAlign.center,
                  style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant)),
            ),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverMainAxisGroup(slivers: slivers),
      ),
      if (any || retry || (list.hasMore && !list.loading))
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
            child: Center(
              child: list.loading && any
                  ? const SizedBox.square(dimension: 26, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : retry
                      ? OutlinedButton(
                          onPressed: idle ? (list.hasMore ? _more : onShow) : null, child: const Text('Try again'))
                      : list.hasMore
                          ? OutlinedButton.icon(
                              onPressed: idle ? _more : null,
                              icon: const Icon(SiteIcons.plus, size: 18),
                              label: Text(moreWords))
                          : null,
            ),
          ),
        ),
    ]);
  }

  void _more() => unawaited(list.load(more: true));
}

class _FilterChip extends StatelessWidget {
  final String? lead;
  final String label;
  final bool on;
  final bool menu;
  final VoidCallback onTap;
  const _FilterChip({this.lead, required this.label, this.on = false, this.menu = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = on ? cs.primary : cs.onSurface;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? cs.primary.withValues(alpha: 0.16) : cs.onSurface.withValues(alpha: 0.05),
        shape: StadiumBorder(side: BorderSide(color: on ? cs.primary : cs.onSurface.withValues(alpha: 0.12))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (lead != null) Text('$lead ', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
              ),
              if (menu) ...[
                const SizedBox(width: 5),
                Icon(SiteIcons.chevronDown, size: 15, color: on ? cs.primary : cs.onSurfaceVariant),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _NoSources extends StatelessWidget {
  const _NoSources();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.tertiary.withValues(alpha: 0.4)),
      ),
      child: const Text('No book sites are turned on for Coming soon. An admin can turn on Hardcover, '
          'Audible or Google Books in Settings > Metadata on the website.'),
    );
  }
}

/// Books saved from a suggestion, a page at a time.
class _SavedTab extends StatefulWidget {
  final DiscoverEnv env;
  const _SavedTab({required this.env});

  @override
  State<_SavedTab> createState() => _SavedTabState();
}

class _SavedTabState extends State<_SavedTab> {
  List<DiscoverBook> _books = const [];
  late int? _next = widget.env.store.acknowledged ? 0 : null;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_next != null) _load();
  }

  Future<void> _load({bool more = false}) async {
    if (!widget.env.store.acknowledged || _loading || (more && _next == null)) return;
    setState(() => _loading = true);
    try {
      final j = await widget.env.store.client.saved(more ? _next! : 0);
      if (!mounted) return;
      final page = [
        for (final w in (j['works'] as List? ?? const []))
          if (w is Map) DiscoverBook.fromJson(Map<String, dynamic>.from(w), saved: true),
      ];
      setState(() {
        _books = mergePages(more ? _books : const [], page);
        _next = (j['nextOffset'] as num?)?.toInt();
        _failed = false;
      });
      unawaited(widget.env.store.checkRequests(_books));
    } catch (e) {
      debugPrint('[Stacks] discover saved: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.env.store;
    final books = [for (final b in _books) if (store.isSaved(b) && store.isShown(b)) b];
    if (_loading && _books.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_failed && books.isEmpty) return DiscoverFailed(text: "Couldn't load your saved books", onRetry: _load);
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        if (books.isEmpty && _next == null)
          const SliverToBoxAdapter(child: DiscoverEmpty(icon: SiteIcons.bookmark, text: 'No saved books')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          sliver: SliverCoverGrid(env: widget.env, books: books),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
            child: _next == null
                ? null
                : Center(
                    child: OutlinedButton(
                        onPressed: _loading ? null : () => _load(more: true), child: const Text('Load more'))),
          ),
        ),
      ]),
    );
  }
}
