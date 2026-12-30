import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/book_requests_screen.dart';
import '../../widgets/book_detail_sheet.dart';
import '../../widgets/overlay_toast.dart';
import '../releases/new_releases.dart' show dayKey;
import '../requests/request_status.dart';
import 'discover.dart';
import 'discover_covers.dart';
import 'discover_env.dart';
import 'discover_settings_screen.dart';
import 'discover_store.dart';

/// A list the server hands out in pages of `books`.
class _Paged<T> {
  final Future<Map<String, dynamic>> Function(int offset) fetch;
  final T Function(Map<String, dynamic>) parse;
  _Paged(this.fetch, this.parse);

  List<T> items = [];
  int? next;
  bool loaded = false;
  bool failed = false;
  bool loading = false;
  int _turn = 0;

  /// Starts over, or adds the next page with [more].
  Future<void> load({bool more = false}) async {
    if (more && (loading || next == null)) return;
    final turn = ++_turn;
    loading = true;
    try {
      final j = await fetch(more ? next! : 0);
      if (turn != _turn) return;
      final page = [
        for (final b in (j['books'] as List? ?? const []))
          if (b is Map) parse(Map<String, dynamic>.from(b)),
      ];
      items = [if (more) ...items, ...page];
      next = (j['nextOffset'] as num?)?.toInt();
      loaded = true;
      failed = false;
    } catch (e) {
      debugPrint('[Stacks] discover list: $e');
      if (turn != _turn) return;
      failed = true;
    }
    loading = false;
  }

  /// Takes one row out. The next page then starts one earlier.
  void drop(T item) {
    if (items.remove(item) && next != null) next = next! - 1;
  }
}

/// Books requested from Discover lately, and everything hidden or set aside there.
class HiddenSettings extends StatefulWidget {
  final DiscoverEnv env;
  const HiddenSettings({super.key, required this.env});

  @override
  State<HiddenSettings> createState() => _HiddenSettingsState();
}

class _HiddenSettingsState extends State<HiddenSettings> {
  DiscoverStore get _store => widget.env.store;
  late final _requested = _Paged(_store.client.requested, RequestedBook.fromJson);
  late final _hidden = _Paged(_store.client.hidden, HiddenBook.fromJson);

  /// Null until read.
  List<({String kind, String name})>? _mutes;
  List<({int bookId, String title, String? author})>? _aside;
  bool _mutesFailed = false;
  bool _asideFailed = false;
  final _busy = <Object>{};

  @override
  void initState() {
    super.initState();
    if (_store.canRequest) unawaited(_load(_requested));
    unawaited(_load(_hidden));
    if (_store.access!.suggestions) {
      unawaited(_loadMutes());
      unawaited(_loadAside());
    }
  }

  Future<void> _load(_Paged<dynamic> list, {bool more = false}) async {
    final done = list.load(more: more);
    if (mounted) setState(() {});
    await done;
    if (mounted) setState(() {});
  }

  Future<void> _loadMutes() async {
    setState(() => _mutesFailed = false);
    try {
      final mutes = [
        for (final m in await _store.client.mutes())
          if (m is Map) (kind: '${m['kind']}', name: '${m['name']}'),
      ];
      if (mounted) setState(() => _mutes = mutes);
    } catch (e) {
      debugPrint('[Stacks] discover hidden names: $e');
      if (mounted) setState(() => _mutesFailed = true);
    }
  }

  Future<void> _loadAside() async {
    setState(() => _asideFailed = false);
    try {
      final aside = [
        for (final s in await _store.client.seedExclusions())
          if (s is Map && s['bookId'] is num)
            (bookId: (s['bookId'] as num).toInt(), title: '${s['title']}', author: s['author'] as String?),
      ];
      if (mounted) setState(() => _aside = aside);
    } catch (e) {
      debugPrint('[Stacks] discover books set aside: $e');
      if (mounted) setState(() => _asideFailed = true);
    }
  }

  void _say(String text, {bool failed = false}) {
    if (!mounted) return;
    showOverlayToast(context, text,
        icon: failed ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded);
  }

  /// Runs one row's action, with its button off until it is done.
  Future<void> _act(Object row, Future<void> Function() action) async {
    if (!_busy.add(row)) return;
    setState(() {});
    try {
      await action();
    } catch (e) {
      debugPrint('[Stacks] discover settings: $e');
      _say("Couldn't change that. Try again.", failed: true);
    } finally {
      _busy.remove(row);
      if (mounted) setState(() {});
    }
  }

  Future<void> _cancel(RequestedBook b) => _act(b, () async {
        final ok = await _store.cancel(b.cancellable);
        _say(ok ? 'Cancelled the request for ${b.title}' : "Couldn't cancel that request", failed: !ok);
        await _load(_requested);
      });

  Future<void> _restore(HiddenBook b) => _act(b, () async {
        await _store.client.restoreHidden(b.key);
        // Hidden on both shelves it has two rows, and comes back on both.
        for (final same in [..._hidden.items]) {
          if (same.workKey == b.workKey) _hidden.drop(same);
        }
        _store.noteShown(b.workKey);
        if (_hidden.items.isEmpty) await _load(_hidden, more: true);
      });

  Future<void> _restoreAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Show every hidden book again?'),
        content: const Text('Hidden authors and series stay hidden.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore all')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _act(_hidden, () async {
      await _store.client.restoreAllHidden();
      _store.noteShown(null);
      await _load(_hidden);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 12.5, height: 1.3, color: cs.onSurfaceVariant);
    Widget button(String label, String spoken, Object row, VoidCallback onTap) => TextButton(
        onPressed: _busy.contains(row) ? null : onTap, child: Text(label, semanticsLabel: spoken));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 36), children: [
      if (_store.canRequest) ...[
        SettingsTitle(
          'Requested books',
          end: TextButton(
            onPressed: () => unawaited(BookRequestsScreen.open(context, openList: true)),
            child: const Text('All requests'),
          ),
        ),
        ..._paged(
          _requested,
          empty: 'No requests in the last 30 days',
          row: (b) => _BookRow(
            env: widget.env,
            coverUrl: b.coverUrl,
            square: !b.has('ebook'),
            title: b.title,
            seriesName: b.seriesName,
            seriesIndex: b.seriesIndex,
            authors: b.authors,
            under: [
              if (b.has('ebook'))
                Icon(Icons.menu_book, size: 13, color: cs.onSurfaceVariant, semanticLabel: 'Ebook'),
              if (b.has('audiobook'))
                Icon(Icons.headphones, size: 13, color: cs.onSurfaceVariant, semanticLabel: 'Audiobook'),
              if (b.requestedAt case final at?)
                Text(_dayWord(at), style: small),
              for (final s in b.statuses)
                Text(requestStatusLabel(AppLocalizations.of(context)!, s),
                    style: small.copyWith(fontWeight: FontWeight.w700, color: requestStatusColor(cs, s))),
            ],
            end: b.cancellable.isEmpty
                ? null
                : button('Cancel', 'Cancel the request for ${b.title}', b, () => _cancel(b)),
          ),
        ),
        const SizedBox(height: 24),
      ],
      SettingsTitle(
        'Hidden books',
        end: _hidden.items.isEmpty
            ? null
            : TextButton(onPressed: _busy.contains(_hidden) ? null : _restoreAll, child: const Text('Restore all')),
      ),
      ..._paged(
        _hidden,
        empty: 'No hidden books',
        row: (b) => _BookRow(
          env: widget.env,
          coverUrl: b.coverUrl,
          square: b.square,
          title: b.title,
          seriesName: b.seriesName,
          seriesIndex: b.seriesIndex,
          authors: b.authors,
          under: [Text(b.alreadyRead ? 'Already read' : 'Not interested', style: small)],
          end: button('Restore', 'Restore ${b.title}', b, () => _restore(b)),
        ),
      ),
      if (_mutes case final mutes?) ...[
        const SizedBox(height: 24),
        const SettingsTitle('Hidden authors and series'),
        if (mutes.isEmpty)
          _Note('No hidden authors or series')
        else
          SettingsCard([
            for (final m in mutes)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 6),
                title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                subtitle: Text(m.kind == 'author' ? 'Author' : 'Series', style: small),
                trailing: button('Restore', 'Restore ${m.name}', m, () {
                  _act(m, () async {
                    if (!await _store.setMuted(m.kind, m.name, false)) throw StateError('mute not changed');
                    mutes.remove(m);
                  });
                }),
              ),
          ]),
      ] else if (_mutesFailed) ...[
        const SizedBox(height: 24),
        const SettingsTitle('Hidden authors and series'),
        _Failed(onRetry: _loadMutes),
      ],
      if (_aside case final aside?) ...[
        const SizedBox(height: 24),
        const SettingsTitle('Books not used for suggestions'),
        if (aside.isEmpty)
          _Note('Every book you liked can lead to suggestions')
        else
          SettingsCard([
            for (final s in aside)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 6),
                onTap: () => showBookDetailSheet(context, '${s.bookId}'),
                title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                subtitle: s.author == null
                    ? null
                    : Text(s.author!, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                trailing: button('Use again', 'Use ${s.title} again', s, () {
                  _act(s, () async {
                    if (!await _store.setSeedAside(s.bookId, false)) throw StateError('book not changed');
                    aside.remove(s);
                  });
                }),
              ),
          ]),
      ] else if (_asideFailed) ...[
        const SizedBox(height: 24),
        const SettingsTitle('Books not used for suggestions'),
        _Failed(onRetry: _loadAside),
      ],
    ]);
  }

  String _dayWord(DateTime at) {
    final day = dayKey(at);
    return day == dayKey(widget.env.today) ? 'Today' : shortDay(day);
  }

  List<Widget> _paged<T>(_Paged<T> list, {required String empty, required Widget Function(T) row}) => [
        if (list.items.isNotEmpty)
          SettingsCard([for (final b in list.items) row(b)])
        else if (list.failed)
          _Failed(onRetry: () => _load(list))
        else if (!list.loaded || list.next != null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
          )
        else
          _Note(empty),
        if (list.items.isNotEmpty && list.next != null)
          Center(
            child: TextButton(
                onPressed: list.loading ? null : () => _load(list, more: true), child: const Text('Load more')),
          ),
      ];
}

class _Failed extends StatelessWidget {
  final VoidCallback onRetry;
  const _Failed({required this.onRetry});

  @override
  Widget build(BuildContext context) => Row(children: [
        const Expanded(child: _Note("Couldn't load this list")),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ]);
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
        child: Text(text, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class _BookRow extends StatelessWidget {
  final DiscoverEnv env;
  final String? coverUrl;
  final bool square;
  final String title;
  final String? seriesName;
  final String? seriesIndex;
  final List<String> authors;
  final List<Widget> under;
  final Widget? end;
  const _BookRow({
    required this.env,
    required this.coverUrl,
    required this.square,
    required this.title,
    required this.seriesName,
    required this.seriesIndex,
    required this.authors,
    required this.under,
    this.end,
  });

  @override
  Widget build(BuildContext context) {
    final small = TextStyle(fontSize: 12.5, height: 1.35, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 6, 10),
      child: Row(children: [
        ExcludeSemantics(
          child: SizedBox(
            width: 52,
            child: Center(
              child: DiscoverArt(
                  env: env, url: coverUrl, title: title, square: square, width: env.squareCovers ? 52 : 46, radius: 8),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w600)),
            SeriesLine(name: seriesName, index: seriesIndex, style: small),
            if (authors.isNotEmpty)
              Text(authors.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
            const SizedBox(height: 3),
            Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: under),
          ]),
        ),
        const SizedBox(width: 4),
        ?end,
      ]),
    );
  }
}
