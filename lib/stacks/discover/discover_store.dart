import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../services/api_service.dart' show StacksApiException;
import '../account_prefs.dart';
import '../releases/new_releases.dart';
import 'discover.dart';
import 'discover_client.dart';

/// How a request went. `choose` means nothing was filed because the reader
/// has to pick something first.
class RequestOutcome {
  final String outcome;
  final List<String> formats;
  final List<int> requestIds;
  final List<({int id, String name})> libraries;
  const RequestOutcome(this.outcome, {this.formats = const [], this.requestIds = const [], this.libraries = const []});

  static const failed = RequestOutcome('failed');
  bool get done => outcome == 'requested';
}

/// Everything one open Discover page knows: what the account may do, its
/// lists, and what the reader hid, saved or asked for since. Shared by the
/// page, the book card and Discover's settings, so a change on one shows on
/// the others at once.
class DiscoverStore extends ChangeNotifier {
  final DiscoverClient client;
  final DateTime Function() now;
  DiscoverStore(this.client, {this.now = DateTime.now});

  static const _filtersKey = 'stacks.discover.filters';

  DiscoverAccess? access;
  bool acknowledged = false;
  bool accessFailed = false;
  DiscoverFilters filters = const DiscoverFilters();

  List<String> get sources => access?.sources ?? const [];
  bool get canRequest => access?.canRequest ?? false;

  bool _gone = false;
  void _changed() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    for (final l in _lists.values) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> start() async {
    accessFailed = false;
    try {
      final saved = await AccountPrefs.getString(_filtersKey);
      if (saved != null) filters = DiscoverFilters.fromJson(jsonDecode(saved));
    } catch (e) {
      debugPrint('[Stacks] discover filters: $e');
    }
    try {
      final a = await client.access();
      access = a;
      acknowledged = a.acknowledged;
      if (a.suggestions && a.acknowledged) unawaited(loadSavedCount());
    } catch (e) {
      debugPrint('[Stacks] discover access: $e');
      accessFailed = true;
    }
    _changed();
  }

  void setFilters(DiscoverFilters next) {
    filters = next;
    unawaited(AccountPrefs.setString(_filtersKey, jsonEncode(next.toJson())));
    _changed();
  }

  // Suggestion lists, kept while the page is open so coming back to one never looks it up again.

  final _lists = <String, DiscoverList>{};

  DiscoverList listOf(DiscoverSeed seed) => _list(seed.key, seed.path, seed.query, asked: seed.asked);
  DiscoverList get releaseList => _list('releases', 'releases', const {});

  DiscoverList _list(String key, String path, Map<String, String> query, {bool asked = false}) {
    final known = _lists[key];
    if (known != null) return known;
    final list = DiscoverList._(this, path, query, asked: asked);
    _lists[key] = list;
    list.addListener(_changed);
    return list;
  }

  /// The one-time notice about what a lookup sends to the sites was accepted.
  Future<void> acknowledge() async {
    await client.acknowledge();
    acknowledged = true;
    unawaited(loadSavedCount());
  }

  // Coming soon.

  NewReleasesOverview? overview;
  bool overviewLoading = false;
  bool overviewFailed = false;
  int _overviewTurn = 0;

  Future<void> loadOverview() async {
    final turn = ++_overviewTurn;
    overviewLoading = true;
    _changed();
    try {
      final next = NewReleasesOverview.fromJson(await client.releases.overview());
      if (turn != _overviewTurn) return;
      overview = next;
      overviewFailed = false;
    } catch (e) {
      debugPrint('[Stacks] coming soon: $e');
      if (turn != _overviewTurn) return;
      overviewFailed = true;
    }
    overviewLoading = false;
    _changed();
  }

  /// The books on Coming soon that are still to be decided on.
  List<DiscoverBook> get comingSoon => [
        for (final r in overview?.items ?? const <NewRelease>[])
          if (!r.requested && !r.hidden)
            if (DiscoverBook.ofRelease(r) case final b when isShown(b) && !requested.contains(b.workKey)) b,
      ];

  // What the reader hid, muted, set aside or saved here, over what the server said.

  final _hidden = <String>{};
  final _muted = <String>{};
  final _setAside = <int>{};
  final _saved = <String, bool>{};
  int? savedCount;
  int _countTurn = 0;
  final _saving = <String>{};

  /// Changes the server has not answered yet, and whether to count again after them.
  int _pending = 0;
  bool _recount = false;

  static String _muteId(String kind, String name) => '$kind:${nameKey(name)}';

  bool isShown(DiscoverBook b) {
    if (_hidden.contains(b.workKey)) return false;
    if (b.reasons.isNotEmpty && b.reasons.every((r) => _setAside.contains(r.bookId))) return false;
    // Hidden names steer suggestions only; Coming soon lists what the reader follows.
    if (_muted.isEmpty || b.release != null) return true;
    return !b.authors.any((a) => _muted.contains(_muteId('author', a))) &&
        !(b.seriesName != null && _muted.contains(_muteId('series', b.seriesName!)));
  }

  bool isSaved(DiscoverBook b) => _saved[b.workKey] ?? b.saved;
  bool isSetAside(DiscoverReason r) => _setAside.contains(r.bookId);

  Future<void> loadSavedCount() async {
    // A count read now could miss a change that is still on its way.
    _recount = _pending > 0;
    if (_recount) return;
    final turn = ++_countTurn;
    try {
      final total = await client.savedCount();
      if (turn != _countTurn) return;
      savedCount = total;
      _changed();
    } catch (e) {
      debugPrint('[Stacks] saved count: $e');
    }
  }

  void _countSaved(int by) {
    _countTurn++;
    final n = savedCount;
    if (n != null) {
      savedCount = n + by < 0 ? 0 : n + by;
    } else {
      _recount = true;
    }
  }

  /// Shows a change at once and takes it back when the server refuses it.
  Future<bool> _attempt(String what, VoidCallback apply, Future<void> Function() send, VoidCallback revert) async {
    _pending++;
    apply();
    _changed();
    try {
      await send();
      return true;
    } catch (e) {
      debugPrint('[Stacks] discover $what: $e');
      revert();
      _changed();
      return false;
    } finally {
      _pending--;
      if (_recount && _pending == 0 && !_gone) unawaited(loadSavedCount());
    }
  }

  /// One change per book at a time, so a refused one always goes back to what the server has.
  Future<bool> toggleSaved(DiscoverBook b) {
    if (!_saving.add(b.workKey)) return Future.value(true);
    final next = !isSaved(b);
    return _attempt(
      'save',
      () {
        _saved[b.workKey] = next;
        _countSaved(next ? 1 : -1);
      },
      () => client.put('saved', {'workKey': b.workKey, 'saved': next, if (next) 'work': b.toWork()}),
      () {
        _saved[b.workKey] = !next;
        _countSaved(next ? -1 : 1);
      },
    ).whenComplete(() => _saving.remove(b.workKey));
  }

  /// Hides a book from its shelf. The server also takes it off the Saved list.
  Future<bool> hide(DiscoverBook b, {bool read = false}) {
    final release = b.release;
    final was = isSaved(b);
    return _attempt(
      'hide',
      () {
        _hidden.add(b.workKey);
        if (release != null) return;
        _saved[b.workKey] = false;
        if (was) _countSaved(-1);
      },
      () => release != null
          ? client.releases.setHidden(release.id, true)
          : client.put('dismissal',
              {'workKey': b.workKey, 'dismissed': true, 'reason': read ? 'read' : 'hidden', 'work': b.toWork()}),
      () {
        _hidden.remove(b.workKey);
        if (release != null) return;
        _saved[b.workKey] = was;
        if (was) _countSaved(1);
      },
    );
  }

  Future<bool> unhide(DiscoverBook b) async {
    final release = b.release;
    try {
      if (release != null) {
        await client.releases.setHidden(release.id, false);
      } else {
        await client.put('dismissal', {'workKey': b.workKey, 'dismissed': false});
      }
    } catch (e) {
      debugPrint('[Stacks] discover unhide: $e');
      return false;
    }
    _hidden.remove(b.workKey);
    _changed();
    if (release != null) unawaited(loadOverview());
    return true;
  }

  /// The book was shown again from the Hidden list, or with [workKey] null, every book was.
  void noteShown(String? workKey) {
    workKey == null ? _hidden.clear() : _hidden.remove(workKey);
    _changed();
    // Coming soon leaves hidden books out when it is read.
    if (overview != null) unawaited(loadOverview());
  }

  Future<bool> setMuted(String kind, String name, bool on) {
    final id = _muteId(kind, name);
    return _attempt(
      'mute',
      () => on ? _muted.add(id) : _muted.remove(id),
      () => client.put('mute', {'kind': kind, 'name': name, 'muted': on}),
      () => on ? _muted.remove(id) : _muted.add(id),
    );
  }

  Future<bool> setSeedAside(int bookId, bool on) => _attempt(
        'seed',
        () => on ? _setAside.add(bookId) : _setAside.remove(bookId),
        () => client.put('seed-exclusion', {'bookId': bookId, 'excluded': on}),
        () => on ? _setAside.remove(bookId) : _setAside.add(bookId),
      );

  // Requests.

  final sending = <String>{};

  /// Books somebody already asked for, by work.
  final requested = <String>{};

  /// The formats this reader asked for, by work.
  final _mine = <String, Set<String>>{};
  final _checked = <String>{};

  /// The requests behind the marks, so cancelling some leaves the other books' marks alone.
  final _requests = <String, ({DiscoverBook book, Set<int> ids})>{};

  /// Goes up when a request is made or cancelled; an answer asked for before that is out of date.
  int _marksTurn = 0;

  void _noteRequests(DiscoverBook b, Iterable<int> ids) =>
      (_requests[b.workKey] ??= (book: b, ids: <int>{})).ids.addAll(ids);

  void _unmark(DiscoverBook b) {
    requested.remove(b.workKey);
    _mine.remove(b.workKey);
    _requests.remove(b.workKey);
  }

  Set<String> requestedFormats(DiscoverBook b) => _mine[b.workKey] ?? const {};

  /// Whether there is a format left this reader could ask for.
  bool canAskFor(DiscoverBook b) {
    final asked = requestedFormats(b);
    if (asked.length == 1 && access?.formatLocked == true) return !asked.containsAll(access!.defaultFormats!);
    return asked.length < 2;
  }

  /// The formats one tap on Request asks for: the server's default, or the
  /// other one once one is asked for. Null when only the server knows.
  List<String>? formatsToRequest(DiscoverBook b) {
    final asked = requestedFormats(b);
    if (asked.length == 1) return [asked.single == 'ebook' ? 'audiobook' : 'ebook'];
    return access?.defaultFormats ?? (b.release == null ? null : overview?.defaultFormats);
  }

  Future<RequestOutcome> request(DiscoverBook b, {List<String>? formats, int? libraryId}) async {
    if (!sending.add(b.workKey)) return RequestOutcome.failed;
    _changed();
    try {
      final res = await _file(b, formats, libraryId);
      if (res.done) {
        requested.add(b.workKey);
        (_mine[b.workKey] ??= {}).addAll(res.formats);
        _noteRequests(b, res.requestIds);
        _marksTurn++;
        if (b.release != null) unawaited(loadOverview());
      }
      return res;
    } catch (e) {
      debugPrint('[Stacks] discover request: $e');
      return RequestOutcome.failed;
    } finally {
      sending.remove(b.workKey);
      _changed();
    }
  }

  Future<RequestOutcome> _file(DiscoverBook b, List<String>? formats, int? libraryId) async {
    final release = b.release;
    final Map<String, dynamic> res;
    if (release != null) {
      try {
        res = await client.releases.request(release.id, formats);
      } on StacksApiException catch (e) {
        // Refused as it stands, for example because no library is set for it.
        if (const [400, 403, 409].contains(e.status)) return const RequestOutcome('choose');
        rethrow;
      }
    } else {
      final day = b.releaseDay;
      res = await client.request({
        'work': b.toWork(),
        'formats': ?formats,
        'libraryId': ?libraryId,
        if (day != null) 'releaseDate': b.releaseDate,
      });
      if (res['outcome'] != 'requested') {
        return RequestOutcome('choose',
            formats: [for (final f in (res['formats'] as List? ?? const [])) '$f'],
            libraries: res['reason'] == 'SUBMIT_DESTINATION_REQUIRED'
                ? [
                    for (final l in (res['libraries'] as List? ?? const []))
                      if (l is Map && l['id'] is num) (id: (l['id'] as num).toInt(), name: '${l['name']}'),
                  ]
                : const []);
      }
    }
    return RequestOutcome('requested',
        formats: [for (final f in (res['requested'] as List? ?? const [])) '$f'],
        requestIds: [for (final id in (res['requestIds'] as List? ?? const [])) if (id is num) id.toInt()]);
  }

  /// Takes requests back. False when the server kept any of them.
  Future<bool> cancel(List<int> requestIds) async {
    final kept = {...requestIds};
    try {
      final failed = (await client.cancelRequests(requestIds))['failed'] as List? ?? const [];
      kept.removeWhere((id) => !failed.contains(id));
    } catch (e) {
      debugPrint('[Stacks] discover cancel: $e');
    }
    _marksTurn++;
    final touched = <DiscoverBook>[];
    for (final (:book, :ids) in _requests.values.toList()) {
      if (!ids.any(requestIds.contains)) continue;
      touched.add(book);
      ids.removeWhere((id) => requestIds.contains(id) && !kept.contains(id));
      if (ids.isEmpty) _unmark(book);
    }
    // Still standing in part, or asked for by somebody else too: the server says.
    unawaited(checkRequests(touched, again: true));
    if (overview != null) unawaited(loadOverview());
    _changed();
    return kept.isEmpty;
  }

  /// Marks the books that were asked for already. 25 at a time, as each is
  /// asked about once per format and the server takes 50 questions. With
  /// [again] the answers replace the marks the books have.
  Future<void> checkRequests(List<DiscoverBook> books, {bool again = false}) async {
    if (!canRequest) return;
    const kinds = ['ebook', 'audiobook'];
    if (again) _checked.removeAll([for (final b in books) b.workKey]);
    final open = [for (final b in books) if (_checked.add(b.workKey)) b];
    for (var at = 0; at < open.length; at += 25) {
      final part = open.skip(at).take(25).toList();
      final turn = _marksTurn;
      try {
        final answers = await client.availability([
          for (final b in part)
            for (final kind in kinds)
              {
                'title': b.title.length > 500 ? b.title.substring(0, 500) : b.title,
                if (b.authors.isNotEmpty)
                  'author': b.authors.first.length > 255 ? b.authors.first.substring(0, 255) : b.authors.first,
                'mediaKind': kind,
                if (b.links.isNotEmpty) ...{'providerKey': b.links.first.source, 'providerId': b.links.first.id},
              },
        ]);
        if (_gone || answers.length != part.length * kinds.length) return;
        if (turn != _marksTurn) {
          final rest = open.skip(at).toList();
          _checked.removeAll([for (final b in rest) b.workKey]);
          return await checkRequests(rest, again: again);
        }
        for (final (i, b) in part.indexed) {
          if (again) _unmark(b);
          for (final (k, kind) in kinds.indexed) {
            final a = answers[i * kinds.length + k];
            if (a is! Map || a['existingRequestId'] == null) continue;
            requested.add(b.workKey);
            _noteRequests(b, [(a['existingRequestId'] as num).toInt()]);
            if (a['alreadySubscribed'] == true) (_mine[b.workKey] ??= {}).add(kind);
          }
        }
        _changed();
      } catch (e) {
        // The marks are extra: asked again the next time the list changes.
        debugPrint('[Stacks] discover request marks: $e');
        _checked.removeAll([for (final b in open.skip(at)) b.workKey]);
        return;
      }
    }
  }
}

/// One list of suggestions, a page at a time.
class DiscoverList extends ChangeNotifier {
  final DiscoverStore _store;
  final String _path;
  final Map<String, String> _query;

  /// Looked up as soon as it opens, because choosing it was the request.
  final bool asked;
  DiscoverList._(this._store, this._path, this._query, {this.asked = false});

  List<DiscoverBook> books = const [];
  String? outcome;
  bool partial = false;
  bool loading = false;
  bool cooling = false;
  String? _cursor;
  Timer? _cooldown;
  bool _gone = false;
  bool _opened = false;

  bool get hasMore => _cursor != null;

  /// Nothing was looked up yet, so the page offers to.
  bool get waiting => !loading && outcome == null;

  @override
  void dispose() {
    _gone = true;
    _cooldown?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_gone) notifyListeners();
  }

  /// Shows what the server already saved, which never contacts a site.
  void open() {
    if (_opened) return;
    _opened = true;
    if (_store.acknowledged) unawaited(asked ? load() : load(cachedOnly: true));
  }

  Future<void> load({bool more = false, bool cachedOnly = false}) async {
    if (loading || cooling || (more && _cursor == null)) return;
    loading = true;
    _notify();
    var again = false;
    try {
      final j = await _store.client.list(_path, {
        ..._query,
        if (more) 'cursor': _cursor!,
        if (cachedOnly) 'cached': 'true',
      });
      if (_gone) return;
      final page = [
        for (final b in (j['suggestions'] as List? ?? const []))
          if (b is Map && b['workKey'] is String) DiscoverBook.fromJson(Map<String, dynamic>.from(b)),
      ];
      if (cachedOnly && page.isEmpty) return;
      books = mergePages(more ? books : const [], page);
      outcome = '${j['outcome'] ?? 'ok'}';
      partial = j['partial'] == true;
      _cursor = j['nextCursor'] as String?;
      final wait = (j['retryAfterSeconds'] as num?)?.toInt() ?? 0;
      if (wait > 0) {
        cooling = true;
        _cooldown = Timer(Duration(seconds: wait), () {
          cooling = false;
          _notify();
        });
      }
      unawaited(_store.checkRequests(books));
    } catch (e) {
      debugPrint('[Stacks] discover list: $e');
      final status = e is StacksApiException ? e.status : 0;
      if (status == 409 && more) {
        // The books it started from changed since, so the list starts over.
        books = const [];
        outcome = null;
        partial = false;
        _cursor = null;
        again = true;
        return;
      }
      if (const [401, 403, 404, 409].contains(status)) {
        books = const [];
        _cursor = null;
      }
      if (cachedOnly && books.isEmpty) return;
      outcome = 'unavailable';
      partial = books.isNotEmpty;
    } finally {
      loading = false;
      _notify();
      if (again) unawaited(load());
    }
  }
}
