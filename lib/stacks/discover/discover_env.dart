import 'dart:async';

import 'package:flutter/material.dart';

import '../../screens/book_requests_screen.dart';
import '../../widgets/book_detail_sheet.dart';
import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import '../releases/new_releases.dart';
import '../releases/release_store_badges.dart' show StoreIcons;
import '../series/series_books.dart';
import '../series/series_books_sheet.dart';
import 'discover.dart';
import 'discover_store.dart';

/// What the widgets of one open Discover page share, and the actions its
/// covers, book card and hold menu have in common. Messages go through the
/// navigator, as the sheet an action was tapped on is often gone by then.
class DiscoverEnv {
  final DiscoverStore store;

  /// Where site logos and the covers kept on the server come from.
  final StoreIcons? icons;
  final SeriesBooksClient? series;

  /// Opens For you from a new starting point.
  final ValueChanged<DiscoverSeed> onSeed;
  final DateTime? _today;

  /// The app's Cover shape setting, which every cover here takes.
  bool squareCovers = true;

  /// The store the server's Amazon links go to.
  String amazonDomain = 'amazon.com';

  DiscoverEnv({required this.store, required this.onSeed, this.icons, this.series, DateTime? today}) : _today = today;

  DateTime get today => _today ?? DateTime.now();

  static const _good = Icons.check_circle_outline_rounded;
  static const _bad = Icons.error_outline_rounded;

  void _say(NavigatorState nav, String text, {bool failed = false}) {
    if (nav.mounted) showNavigatorOverlayToast(nav, text, icon: failed ? _bad : _good);
  }

  void _offerUndo(NavigatorState nav, String text, IconData icon, Future<bool> Function() undo, String failed) {
    if (!nav.mounted) return;
    showOffer(nav, text, action: 'Undo', icon: icon, onTap: () async {
      if (!await undo()) _say(nav, failed, failed: true);
    });
  }

  Future<void> request(NavigatorState nav, DiscoverBook b, {List<String>? formats, int? libraryId}) async {
    final wanted = formats ?? store.formatsToRequest(b);
    final res = await store.request(b, formats: wanted, libraryId: libraryId);
    if (!nav.mounted || (res.outcome == 'failed' && store.sending.contains(b.workKey))) return;
    if (res.outcome == 'failed') return _say(nav, "Couldn't request ${b.title}", failed: true);
    if (!res.done) {
      if (res.libraries.isEmpty || libraryId != null) return openRequestForm(nav, b);
      final picked = await _pickLibrary(nav, res.libraries);
      if (picked != null) await request(nav, b, formats: wanted ?? res.formats, libraryId: picked);
      return;
    }
    final text = switch (res.formats) {
      [_, _, ...] => 'Requested ${b.title} in both formats',
      ['ebook'] => 'Requested ${b.title} as an ebook',
      ['audiobook'] => 'Requested ${b.title} as an audiobook',
      _ => 'Requested ${b.title}',
    };
    if (res.requestIds.isEmpty) {
      _say(nav, text);
    } else {
      _offerUndo(nav, text, _good, () => store.cancel(res.requestIds), "Couldn't cancel that request");
    }
    _offerSeries(nav, b);
  }

  /// The app's own request search, for a book one tap can't ask for.
  void openRequestForm(NavigatorState nav, DiscoverBook b) =>
      unawaited(BookRequestsScreen.open(nav.context, query: [b.title, ?b.authors.firstOrNull].join(' ')));

  Future<int?> _pickLibrary(NavigatorState nav, List<({int id, String name})> libraries) => showModalBottomSheet<int>(
        context: nav.context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const DiscoverSheetTitle('Library for this request'),
            for (final l in libraries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: Icon(Icons.library_books_outlined, size: 21, color: Theme.of(ctx).colorScheme.primary),
                title: Text(l.name),
                onTap: () => Navigator.pop(ctx, l.id),
              ),
            const SizedBox(height: 12),
          ]),
        ),
      );

  /// Coming soon lists the later books itself, so only earlier ones are worth asking about there.
  void _offerSeries(NavigatorState nav, DiscoverBook b) {
    final client = series;
    final target = b.seriesTarget;
    if (client == null || target == null) return;
    unawaited(offerSeriesBooks(nav.context,
        client: client,
        target: target,
        onlyEarlier: b.release != null,
        onOpenBook: (id) => showBookDetailSheet(nav.context, '$id'),
        onRequested: _seriesRequested));
  }

  void _seriesRequested() {
    if (store.overview != null) unawaited(store.loadOverview());
  }

  bool canOpenSeries(DiscoverBook b) =>
      series != null && store.access?.releases == true && b.seriesTarget != null;

  void openSeries(NavigatorState nav, DiscoverBook b) => unawaited(showSeriesBooksPopup(nav.context,
      client: series!,
      target: b.seriesTarget!,
      onOpenBook: (id) => showBookDetailSheet(nav.context, '$id'),
      onRequested: _seriesRequested));

  Future<void> save(NavigatorState nav, DiscoverBook b) async {
    if (!await store.toggleSaved(b)) _say(nav, "Couldn't update Saved", failed: true);
  }

  Future<void> hide(NavigatorState nav, DiscoverBook b, {bool read = false}) async {
    if (!await store.hide(b, read: read)) return _say(nav, "Couldn't hide ${b.title}", failed: true);
    _offerUndo(nav, read ? 'Marked ${b.title} as read' : 'Hid ${b.title}', Icons.visibility_off_rounded,
        () => store.unhide(b), "Couldn't show ${b.title} again");
  }

  Future<void> mute(NavigatorState nav, String kind, String name) async {
    if (!await store.setMuted(kind, name, true)) return _say(nav, "Couldn't save this choice", failed: true);
    _offerUndo(nav, kind == 'author' ? 'Hid books by $name' : 'Hid $name', Icons.visibility_off_rounded,
        () => store.setMuted(kind, name, false), "Couldn't show $name again");
  }

  Future<void> setAside(NavigatorState nav, DiscoverReason r) async {
    if (!await store.setSeedAside(r.bookId, true)) return _say(nav, "Couldn't save this choice", failed: true);
    _offerUndo(nav, "Suggestions won't start from ${r.title}", _good, () => store.setSeedAside(r.bookId, false),
        "Couldn't use ${r.title} again");
  }

  Future<void> unfollow(NavigatorState nav, NewRelease release, MatchedFollow follow) async {
    try {
      await store.client.releases.unfollow(follow.id);
    } catch (e) {
      debugPrint('[Stacks] discover unfollow: $e');
      return _say(nav, "Couldn't unfollow ${follow.name}", failed: true);
    }
    unawaited(store.loadOverview());
    _offerUndo(nav, 'Unfollowed ${follow.name}', _good, () async {
      try {
        await store.client.releases.follow(follow.kind, follow.name,
            authorId: follow.isAuthor ? release.authorIds[follow.name.toLowerCase()] : null,
            seriesId: follow.isAuthor ? null : release.seriesId);
        unawaited(store.loadOverview());
        return true;
      } catch (e) {
        debugPrint('[Stacks] discover follow again: $e');
        return false;
      }
    }, "Couldn't follow ${follow.name} again");
  }

  void moreLike(DiscoverBook b) {
    final seed = DiscoverSeed.like(b);
    if (seed != null) onSeed(seed);
  }
}

/// The heading of Discover's pick sheets.
class DiscoverSheetTitle extends StatelessWidget {
  final String text;
  const DiscoverSheetTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(text, style: Theme.of(context).textTheme.sectionTitle?.copyWith(fontSize: 18)),
        ),
      );
}
