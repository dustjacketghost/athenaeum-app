import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/overlay_toast.dart';
import '../../widgets/book_detail_sheet.dart';
import '../account_prefs.dart';
import '../brand/title_font.dart';
import '../series/series_books.dart';
import '../series/series_books_sheet.dart';
import '../series/series_offer.dart';
import '../site_icons.dart';
import 'new_releases.dart';
import 'release_calendar.dart';
import 'release_store_badges.dart';

/// The fork's New Releases page: books not out yet from the authors and
/// series this user follows, plus the follow list itself.
class NewReleasesScreen extends StatefulWidget {
  final NewReleasesClient client;
  final DateTime? today;
  final StoreIcons? icons;

  /// Offers the earlier books of a requested book's series. Null offers nothing.
  final SeriesBooksClient? series;
  const NewReleasesScreen({super.key, required this.client, this.today, this.icons, this.series});

  static Future<void> open(BuildContext context, BookOrbitApiService api) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => NewReleasesScreen(
                client: BookOrbitNewReleasesClient(api),
                icons: StoreIcons(api.baseUrl, api.mediaHeaders),
                series: BookOrbitSeriesBooksClient(api))),
      );

  @override
  State<NewReleasesScreen> createState() => _NewReleasesScreenState();
}

class _NewReleasesScreenState extends State<NewReleasesScreen> {
  NewReleasesOverview? _overview;
  bool _loading = true;
  bool _failed = false;
  bool _showHidden = false;
  bool _calendar = false;
  String? _followingAll;
  String _amazonDomain = 'amazon.com';
  final Set<int> _busy = {};

  static const _viewKey = 'stacks.newReleases.view';

  @override
  void initState() {
    super.initState();
    _load();
    _readView();
    _loadAmazonDomain();
  }

  Future<void> _loadAmazonDomain() async {
    try {
      final domain = await widget.client.amazonDomain();
      if (mounted) setState(() => _amazonDomain = domain);
    } catch (e) {
      debugPrint('[Stacks] amazon domain: $e');
    }
  }

  Future<void> _readView() async {
    final saved = await AccountPrefs.getString(_viewKey);
    if (mounted && saved == 'calendar') setState(() => _calendar = true);
  }

  void _pickView(Set<String> v) {
    final calendar = v.first == 'calendar';
    setState(() => _calendar = calendar);
    unawaited(AccountPrefs.setString(_viewKey, calendar ? 'calendar' : 'list'));
  }


  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final o = NewReleasesOverview.fromJson(await widget.client.overview(includeHidden: _showHidden));
      if (!mounted) return;
      setState(() {
        _overview = o;
        _failed = false;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Stacks] new releases: $e');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _toast(String text, {bool failed = false}) =>
      showOverlayToast(context, text, icon: failed ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded);

  void _replace(NewRelease item, NewRelease? next) {
    final o = _overview;
    if (o == null) return;
    setState(() {
      _overview = NewReleasesOverview(
        items: [
          for (final i in o.items)
            if (i.id != item.id) i else if (next != null) next,
        ],
        followedAuthors: o.followedAuthors,
        followedSeries: o.followedSeries,
        anySource: o.anySource,
        defaultFormat: o.defaultFormat,
        delivery: o.delivery,
        serverDelivery: o.serverDelivery,
        retentionDays: o.retentionDays,
        lastCheckedAt: o.lastCheckedAt,
        pendingChecks: o.pendingChecks,
      );
    });
  }

  Future<void> _request(NewRelease item, List<String> formats) async {
    setState(() => _busy.add(item.id));
    try {
      await widget.client.request(item.id, formats);
      if (!mounted) return;
      _replace(item, _showHidden ? item.withState('requested') : null);
      _toast(formats.length > 1 ? 'Requested ${item.title} in both formats' : 'Requested ${item.title}');
      _offerEarlierBooks(item);
    } catch (e) {
      if (mounted) _toast("Couldn't request ${item.title}", failed: true);
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  /// Later books of the series are listed here already, so only earlier ones are worth asking about.
  void _offerEarlierBooks(NewRelease item) {
    final client = widget.series;
    final target = seriesTargetOfRelease(item);
    if (client == null || target == null) return;
    unawaited(offerSeriesBooks(context,
        client: client,
        target: target,
        onlyEarlier: true,
        onOpenBook: (id) => showBookDetailSheet(context, '$id'),
        onRequested: () {
          if (mounted) _load();
        }));
  }

  Future<void> _setHidden(NewRelease item, bool hidden) async {
    final before = item;
    _replace(item, hidden && !_showHidden ? null : item.withState(hidden ? 'dismissed' : null));
    try {
      await widget.client.setHidden(item.id, hidden);
      if (!mounted || !hidden) return;
      showOffer(Navigator.of(context), 'Hid ${item.title}',
          action: 'Undo', icon: Icons.visibility_off_rounded, onTap: () => _undoHide(before));
    } catch (e) {
      if (!mounted) return;
      _toast(hidden ? "Couldn't hide ${item.title}" : "Couldn't show ${item.title} again", failed: true);
      unawaited(_load());
    }
  }

  Future<void> _undoHide(NewRelease item) async {
    try {
      await widget.client.setHidden(item.id, false);
    } catch (_) {}
    if (mounted) unawaited(_load());
  }

  Future<void> _unfollowFrom(NewRelease item, MatchedFollow follow) async {
    try {
      await widget.client.unfollow(follow.id);
      if (!mounted) return;
      _toast('Unfollowed ${follow.name}');
      unawaited(_load());
    } catch (e) {
      if (mounted) _toast("Couldn't unfollow ${follow.name}", failed: true);
    }
  }

  Future<void> _followAll(String kind) async {
    setState(() => _followingAll = kind);
    final noun = kind == 'author' ? 'author' : 'series';
    try {
      final res = await widget.client.followAll(kind);
      if (!mounted) return;
      final added = (res['added'] as num?)?.toInt() ?? 0;
      final skipped = (res['skipped'] as num?)?.toInt() ?? 0;
      final names = [for (final n in (res['skippedNames'] as List? ?? const [])) '$n'];
      _toast(added == 0
          ? 'You already follow every $noun in your libraries.'
          : 'Now following $added more $noun${kind == 'author' && added != 1 ? 's' : ''}.');
      if (skipped > 0 && await _askRefollow(kind, skipped, names) && mounted) {
        final again = await widget.client.followAll(kind, includeUnfollowed: true);
        if (mounted) _toast('Following ${(again['added'] as num?)?.toInt() ?? 0} more again.');
      }
      if (mounted) unawaited(_load());
    } catch (e) {
      if (mounted) _toast("Couldn't follow all ${noun == 'author' ? 'authors' : 'series'}", failed: true);
    } finally {
      if (mounted) setState(() => _followingAll = null);
    }
  }

  Future<bool> _askRefollow(String kind, int count, List<String> names) async {
    final shown = names.length < count ? '${names.join(', ')} and ${count - names.length} more' : names.join(', ');
    final what = kind == 'author' ? 'author${count == 1 ? '' : 's'}' : 'series';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Follow these again?'),
        content: Text('You unfollowed $count of these $what before, so '
            '${count == 1 ? 'it was' : 'they were'} skipped: $shown.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep unfollowed')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Follow again')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openSettings() async {
    final o = _overview;
    if (o == null) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ReleaseSettingsSheet(
        client: widget.client,
        overview: o,
        onSaved: (_) => unawaited(_load()),
      ),
    );
  }

  void _toggleHidden(bool v) {
    setState(() => _showHidden = v);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('New Releases'),
          actions: [
            IconButton(
              tooltip: 'New Releases settings',
              icon: const Icon(SiteIcons.slidersHorizontal),
              onPressed: _overview == null ? null : _openSettings,
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Upcoming'), Tab(text: 'Following')]),
        ),
        body: TabBarView(children: [
          _upcoming(context),
          _FollowingTab(
              client: widget.client, allSeries: _overview?.requestsAllSeries ?? false, onChanged: _load),
        ]),
      ),
    );
  }

  Widget _upcoming(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final o = _overview;
    if (o == null) {
      return Center(
        child: _loading
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text("Couldn't load New Releases", style: tt.bodyMedium?.copyWith(color: cs.error)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _load, child: const Text('Try again')),
              ]),
      );
    }
    final groups = groupByMonth(o.items);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (_failed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text("Couldn't refresh. Pull down to try again.", style: tt.bodySmall?.copyWith(color: cs.error)),
            ),
          if (!o.anySource) _NoSources(),
          _SummaryCard(
            overview: o,
            followingAll: _followingAll,
            onFollowAll: _followAll,
            today: widget.today,
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'list', label: Text('List')),
                  ButtonSegment(value: 'calendar', label: Text('Calendar')),
                ],
                selected: {_calendar ? 'calendar' : 'list'},
                onSelectionChanged: _pickView,
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Show hidden', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                Switch(value: _showHidden, onChanged: _loading ? null : _toggleHidden),
              ]),
            ],
          ),
          const SizedBox(height: 4),
          if (groups.isEmpty)
            _Empty(noFollows: o.followTotal == 0)
          else if (_calendar)
            ReleaseCalendar(
              items: o.items,
              defaultFormat: o.defaultFormat,
              busy: _busy,
              today: widget.today,
              amazonDomain: _amazonDomain,
              icons: widget.icons,
              onRequest: _request,
              onHide: _setHidden,
              onUnfollow: _unfollowFrom,
            )
          else
          for (final g in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(monthLabel(g.date).toUpperCase(),
                  style: tt.labelMedium
                      ?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
            ),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < g.items.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
                  NewReleaseRow(
                    item: g.items[i],
                    defaultFormat: o.defaultFormat,
                    busy: _busy.contains(g.items[i].id),
                    today: widget.today,
                    amazonDomain: _amazonDomain,
                    icons: widget.icons,
                    onRequest: _request,
                    onHide: _setHidden,
                    onUnfollow: _unfollowFrom,
                  ),
                ],
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoSources extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.tertiary.withValues(alpha: 0.4)),
      ),
      child: const Text('No book sites are turned on for New Releases. An admin can turn on Hardcover, '
          'Audible or Google Books in Settings > Metadata on the website.'),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final NewReleasesOverview overview;
  final String? followingAll;
  final ValueChanged<String> onFollowAll;
  final DateTime? today;
  const _SummaryCard({required this.overview, required this.followingAll, required this.onFollowAll, this.today});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final checked = overview.lastCheckedAt;
    Widget follow(String kind, IconData icon, String label) => OutlinedButton.icon(
          onPressed: followingAll == null ? () => onFollowAll(kind) : null,
          icon: followingAll == kind
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(icon, size: 18),
          label: Text(label),
        );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(overview.followSummary, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          if (overview.pendingChecks > 0)
            Row(children: [
              const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    'Looking up ${overview.pendingChecks} followed name${overview.pendingChecks == 1 ? '' : 's'}. '
                    'New books appear as they are found.',
                    style: muted),
              ),
            ])
          else if (checked != null)
            Text(lastCheckedLabel(checked.toLocal(), today), style: muted),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            follow('author', SiteIcons.userRound, 'Follow all authors'),
            follow('series', SiteIcons.library, 'Follow all series'),
          ]),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool noFollows;
  const _Empty({required this.noFollows});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(children: [
        Icon(SiteIcons.calendarClock, size: 28, color: cs.onSurfaceVariant),
        const SizedBox(height: 8),
        Text(noFollows ? "You're not following anyone yet" : 'Nothing coming up yet',
            style: tt.titleSmall, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(
          noFollows
              ? 'Follow everything in your library with the buttons above, or follow an author or series on the website.'
              : 'Books with a confirmed release date show up here once a book site lists them. Checks run in the '
                  'background every week.',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }
}

class NewReleaseRow extends StatelessWidget {
  final NewRelease item;
  final String defaultFormat;
  final bool busy;
  final DateTime? today;
  final String amazonDomain;
  final StoreIcons? icons;
  final void Function(NewRelease, List<String>) onRequest;
  final void Function(NewRelease, bool) onHide;
  final void Function(NewRelease, MatchedFollow) onUnfollow;

  const NewReleaseRow({
    super.key,
    required this.item,
    required this.defaultFormat,
    required this.onRequest,
    required this.onHide,
    required this.onUnfollow,
    this.busy = false,
    this.today,
    this.amazonDomain = 'amazon.com',
    this.icons,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final out = item.isOut(today);
    final series = item.seriesLine;
    final links = item.storeLinks(amazonDomain: amazonDomain);
    Widget date(IconData icon, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: cs.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(text, style: tt.bodySmall),
        ]);
    Widget followed(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 12, color: cs.onSurfaceVariant)),
            const SizedBox(width: 4),
            Expanded(child: Text(text, style: muted)),
          ]),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Cover(url: item.coverUrl),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            if (item.requested || item.hidden || out)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(spacing: 6, runSpacing: 4, children: [
                  if (item.requested) _Badge('Requested', cs.primary, dot: true),
                  if (item.hidden) _Badge('Hidden', cs.onSurfaceVariant, outline: true),
                  if (out) _Badge('Out now', cs.onSurfaceVariant),
                ]),
              ),
            const SizedBox(height: 4),
            if (item.authors.isNotEmpty) Text(item.authors.join(', '), style: muted),
            if (series != null) Text(series, style: muted),
            const SizedBox(height: 4),
            Wrap(spacing: 14, runSpacing: 2, children: [
              if (item.ebookDate != null) date(SiteIcons.bookOpen, 'Ebook ${dayLabel(item.ebookDate!)}'),
              if (item.audiobookDate != null)
                date(SiteIcons.headphones, 'Audiobook ${dayLabel(item.audiobookDate!)}'),
            ]),
            if (links.isNotEmpty) ...[
              const SizedBox(height: 6),
              ReleaseStoreBadges(links: links, icons: icons),
            ],
            if (item.followedAuthorsLine case final line?) followed(SiteIcons.userRound, line),
            if (item.followedSeriesLine case final line?) followed(SiteIcons.library, line),
            const SizedBox(height: 6),
            Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (!item.requested && !out)
                _RequestButton(item: item, defaultFormat: defaultFormat, busy: busy, onRequest: onRequest),
              for (final f in item.matchedFollows)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: cs.onSurfaceVariant,
                    textStyle: tt.labelMedium,
                  ),
                  onPressed: () => onUnfollow(item, f),
                  icon: const Icon(SiteIcons.x, size: 14),
                  label: Text(f.unfollowLabel),
                ),
            ]),
          ]),
        ),
        IconButton(
          tooltip: item.hidden ? 'Show again' : 'Hide',
          visualDensity: VisualDensity.compact,
          icon: Icon(item.hidden ? SiteIcons.eye : SiteIcons.eyeOff,
              size: 20, color: cs.onSurfaceVariant),
          onPressed: () => onHide(item, !item.hidden),
        ),
      ]),
    );
  }
}

class _RequestButton extends StatelessWidget {
  final NewRelease item;
  final String defaultFormat;
  final bool busy;
  final void Function(NewRelease, List<String>) onRequest;
  const _RequestButton(
      {required this.item, required this.defaultFormat, required this.busy, required this.onRequest});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 32,
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        InkWell(
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
          onTap: busy ? null : () => onRequest(item, formatsFor(defaultFormat)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
            child: Row(children: [
              busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(SiteIcons.bookPlus, size: 16, color: cs.onSecondaryContainer),
              const SizedBox(width: 6),
              Text(requestLabel(defaultFormat),
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: cs.onSecondaryContainer, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        Container(width: 1, height: 18, color: cs.onSecondaryContainer.withValues(alpha: 0.25)),
        PopupMenuButton<String>(
          enabled: !busy,
          tooltip: 'Other formats for ${item.title}',
          padding: EdgeInsets.zero,
          onSelected: (f) => onRequest(item, formatsFor(f)),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'ebook', child: Text('Ebook')),
            PopupMenuItem(value: 'audiobook', child: Text('Audiobook')),
            PopupMenuItem(value: 'both', child: Text('Ebook and audiobook')),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(SiteIcons.chevronDown, size: 18, color: cs.onSecondaryContainer),
          ),
        ),
      ]),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final bool dot;
  final bool outline;
  const _Badge(this.label, this.color, {this.dot = false, this.outline = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: outline ? Colors.transparent : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
        ],
        Text(label,
            style:
                Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600, height: 1)),
      ]),
    );
  }
}

class _Cover extends StatelessWidget {
  final String? url;
  const _Cover({this.url});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final blank = Container(
      width: 48,
      height: 72,
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(SiteIcons.bookOpen, size: 18, color: cs.onSurfaceVariant),
    );
    final u = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: u == null || u.isEmpty
          ? blank
          : CachedNetworkImage(
              imageUrl: u,
              width: 48,
              height: 72,
              fit: BoxFit.cover,
              placeholder: (_, __) => blank,
              errorWidget: (_, __, ___) => blank,
            ),
    );
  }
}

class _ReleaseSettingsSheet extends StatefulWidget {
  final NewReleasesClient client;
  final NewReleasesOverview overview;
  final ValueChanged<Map<String, dynamic>> onSaved;
  const _ReleaseSettingsSheet({required this.client, required this.overview, required this.onSaved});

  @override
  State<_ReleaseSettingsSheet> createState() => _ReleaseSettingsSheetState();
}

class _ReleaseSettingsSheetState extends State<_ReleaseSettingsSheet> {
  late int _days = widget.overview.retentionDays;
  late String _delivery = widget.overview.delivery ?? 'default';
  bool _saving = false;

  Future<void> _save(Map<String, dynamic> change) async {
    setState(() => _saving = true);
    try {
      final res = await widget.client.saveSettings(change);
      widget.onSaved(res);
    } catch (e) {
      if (mounted) {
        showOverlayToast(context, "Couldn't save that setting", icon: Icons.error_outline_rounded);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _pickDays(int d) {
    setState(() => _days = d);
    _save({'retentionDays': d});
  }

  void _pickDelivery(String? v) {
    if (v == null) return;
    setState(() => _delivery = v);
    _save({'delivery': v == 'default' ? null : v});
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final serverChoice = releaseDeliveries[widget.overview.serverDelivery] ?? widget.overview.serverDelivery;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('New Releases settings', style: tt.sectionTitle)),
            if (_saving) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          const SizedBox(height: 16),
          Text('Keep released books listed for', style: tt.labelLarge),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final d in releaseRetentionDays)
              ChoiceChip(label: Text('$d days'), selected: _days == d, onSelected: (_) => _pickDays(d)),
          ]),
          const SizedBox(height: 20),
          Text('When a new book is found', style: tt.labelLarge),
          RadioGroup<String>(
            groupValue: _delivery,
            onChanged: _pickDelivery,
            child: Column(children: [
              RadioListTile<String>(
                  contentPadding: EdgeInsets.zero, value: 'default', title: Text('Server default: $serverChoice')),
              for (final e in releaseDeliveries.entries)
                RadioListTile<String>(contentPadding: EdgeInsets.zero, value: e.key, title: Text(e.value)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _FollowingTab extends StatefulWidget {
  final NewReleasesClient client;
  final bool allSeries;
  final Future<void> Function() onChanged;
  const _FollowingTab({required this.client, required this.allSeries, required this.onChanged});

  @override
  State<_FollowingTab> createState() => _FollowingTabState();
}

class _FollowingTabState extends State<_FollowingTab> with AutomaticKeepAliveClientMixin {
  static const _page = 50;
  final List<ReleaseFollow> _items = [];
  int _total = 0;
  String _kind = 'all';
  String _search = '';
  bool _loading = false;
  bool _failed = false;
  Timer? _debounce;
  int _generation = 0;
  bool _autoBusy = false;

  /// Follows saved while a page was loading, which that page may still show as they were before.
  final Map<int, ReleaseFollow> _savedSinceLoad = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final gen = reset ? ++_generation : _generation;
    if (reset) _savedSinceLoad.clear();
    setState(() => _loading = true);
    try {
      final res = await widget.client.follows(
        kind: _kind == 'all' ? null : _kind,
        search: _search.trim(),
        offset: reset ? 0 : _items.length,
        limit: _page,
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll([
          for (final f in (res['items'] as List? ?? const []))
            if (f is Map && f['id'] is num)
              _savedSinceLoad[(f['id'] as num).toInt()] ?? ReleaseFollow.fromJson(Map<String, dynamic>.from(f)),
        ]);
        _total = (res['total'] as num?)?.toInt() ?? _items.length;
        _failed = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _onSearch(String v) {
    _search = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _load(reset: true));
  }

  void _onKind(Set<String> v) {
    setState(() => _kind = v.first);
    _load(reset: true);
  }

  Future<void> _setAutoRequest(ReleaseFollow f, bool on) async {
    if (_autoBusy) return;
    setState(() => _autoBusy = true);
    try {
      final saved = ReleaseFollow.fromJson(await widget.client.setAutoRequest(f.id, on));
      _savedSinceLoad[saved.id] = saved;
      if (!mounted) return;
      setState(() {
        final at = _items.indexWhere((i) => i.id == f.id);
        if (at >= 0) _items[at] = saved;
      });
      showOverlayToast(
          context,
          on
              ? 'New books in ${f.name} will be requested for you'
              : 'New books in ${f.name} will no longer be requested for you',
          icon: Icons.check_circle_outline_rounded);
    } catch (e) {
      if (mounted) {
        showOverlayToast(context, "Couldn't change auto-request for ${f.name}", icon: Icons.error_outline_rounded);
      }
    } finally {
      if (mounted) setState(() => _autoBusy = false);
    }
  }

  Future<void> _unfollow(ReleaseFollow f) async {
    try {
      await widget.client.unfollow(f.id);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((i) => i.id == f.id);
        _total = _total > 0 ? _total - 1 : 0;
      });
      showOverlayToast(context, 'Unfollowed ${f.name}', icon: Icons.check_circle_outline_rounded);
      unawaited(widget.onChanged());
    } catch (e) {
      if (mounted) {
        showOverlayToast(context, "Couldn't unfollow ${f.name}", icon: Icons.error_outline_rounded);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(SiteIcons.search),
            hintText: 'Search followed names',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: _onSearch,
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'all', label: Text('All')),
            ButtonSegment(value: 'author', label: Text('Authors')),
            ButtonSegment(value: 'series', label: Text('Series')),
          ],
          selected: {_kind},
          onSelectionChanged: _onKind,
        ),
        const SizedBox(height: 12),
        if (_failed)
          Text("Couldn't load what you follow.", style: tt.bodyMedium?.copyWith(color: cs.error))
        else if (!_loading && _items.isEmpty)
          Text('Nothing followed matches.', style: muted),
        if (_items.isNotEmpty)
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
                ListTile(
                  dense: true,
                  leading: Icon(
                      _items[i].isAuthor ? SiteIcons.userRound : SiteIcons.library,
                      color: cs.onSurfaceVariant),
                  title: Text(_items[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: !_items[i].isAuthor && _items[i].authorHint != null
                      ? Text('by ${_items[i].authorHint}', maxLines: 1, overflow: TextOverflow.ellipsis)
                      : null,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!_items[i].isAuthor)
                      AutoRequestSwitch(
                        key: ValueKey('auto-request-${_items[i].id}'),
                        value: _items[i].autoRequest,
                        allSeries: widget.allSeries,
                        onChanged: _autoBusy ? null : (on) => _setAutoRequest(_items[i], on),
                      ),
                    IconButton(
                      tooltip: 'Unfollow ${_items[i].name}',
                      onPressed: () => _unfollow(_items[i]),
                      icon: Icon(SiteIcons.x, size: 18, color: cs.onSurfaceVariant),
                    ),
                  ]),
                ),
              ],
            ]),
          ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text('Showing ${_items.length} of $_total', style: muted)),
          if (_loading)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else if (_items.length < _total)
            TextButton(onPressed: _load, child: const Text('Load more')),
        ]),
      ],
    );
  }
}
