import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/overlay_toast.dart';
import '../releases/new_releases.dart';
import '../series/series_books_sheet.dart' show AutoRequestSwitch;
import '../site_icons.dart';
import 'discover_settings_screen.dart';
import 'discover_store.dart';

/// Every author and series the reader follows for Coming soon.
class FollowingSettings extends StatefulWidget {
  final DiscoverStore store;
  const FollowingSettings({super.key, required this.store});

  @override
  State<FollowingSettings> createState() => _FollowingSettingsState();
}

class _FollowingSettingsState extends State<FollowingSettings> {
  static const _page = 50;
  NewReleasesClient get _client => widget.store.client.releases;
  final List<ReleaseFollow> _items = [];
  int _total = 0;
  String _kind = 'all';
  String _search = '';
  bool _loading = false;
  bool _failed = false;
  Timer? _debounce;
  int _generation = 0;
  bool _autoBusy = false;
  String? _followingAll;

  /// Follows saved while a page was loading, which that page may still show as they were before.
  final Map<int, ReleaseFollow> _savedSinceLoad = {};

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
      final res = await _client.follows(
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
      final saved = ReleaseFollow.fromJson(await _client.setAutoRequest(f.id, on));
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
      await _client.unfollow(f.id);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((i) => i.id == f.id);
        _total = _total > 0 ? _total - 1 : 0;
      });
      showOverlayToast(context, 'Unfollowed ${f.name}', icon: Icons.check_circle_outline_rounded);
      unawaited(widget.store.loadOverview());
    } catch (e) {
      if (mounted) {
        showOverlayToast(context, "Couldn't unfollow ${f.name}", icon: Icons.error_outline_rounded);
      }
    }
  }

  Future<void> _followAll(String kind) async {
    setState(() => _followingAll = kind);
    final noun = kind == 'author' ? 'author' : 'series';
    try {
      final res = await _client.followAll(kind);
      if (!mounted) return;
      final added = (res['added'] as num?)?.toInt() ?? 0;
      final skipped = (res['skipped'] as num?)?.toInt() ?? 0;
      final names = [for (final n in (res['skippedNames'] as List? ?? const [])) '$n'];
      _toast(added == 0
          ? 'You already follow every $noun in your libraries.'
          : 'Now following $added more $noun${kind == 'author' && added != 1 ? 's' : ''}.');
      if (skipped > 0 && await _askRefollow(kind, skipped, names) && mounted) {
        final again = await _client.followAll(kind, includeUnfollowed: true);
        if (mounted) _toast('Following ${(again['added'] as num?)?.toInt() ?? 0} more again.');
      }
      if (mounted) unawaited(_afterFollowAll());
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

  Future<void> _afterFollowAll() async {
    unawaited(widget.store.loadOverview());
    await _load(reset: true);
  }

  void _toast(String text, {bool failed = false}) =>
      showOverlayToast(context, text, icon: failed ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(spacing: 8, children: [
          for (final (kind, icon, label) in const [
            ('author', SiteIcons.userRound, 'Follow all authors'),
            ('series', SiteIcons.library, 'Follow all series'),
          ])
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                onPressed: _followingAll == null ? () => _followAll(kind) : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                    if (_followingAll == kind)
                      const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    else
                      Icon(icon, size: 16),
                    Text(label),
                  ]),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(SiteIcons.search, size: 19),
            hintText: 'Search followed names',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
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
          SettingsCard([
            for (final f in _items)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 6),
                leading: Icon(f.isAuthor ? SiteIcons.userRound : SiteIcons.library, size: 20, color: cs.primary),
                title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                subtitle: !f.isAuthor && f.authorHint != null
                    ? Text('by ${f.authorHint}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))
                    : null,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (!f.isAuthor)
                    AutoRequestSwitch(
                      key: ValueKey('auto-request-${f.id}'),
                      value: f.autoRequest,
                      allSeries: widget.store.overview?.requestsAllSeries ?? false,
                      onChanged: _autoBusy ? null : (on) => _setAutoRequest(f, on),
                    ),
                  IconButton(
                    tooltip: 'Unfollow ${f.name}',
                    onPressed: () => _unfollow(f),
                    icon: Icon(SiteIcons.x, size: 18, color: cs.onSurfaceVariant),
                  ),
                ]),
              ),
          ]),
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
