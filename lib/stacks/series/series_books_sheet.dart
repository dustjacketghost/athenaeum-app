import 'package:flutter/material.dart';

import '../../widgets/overlay_toast.dart';
import '../releases/release_follow_button.dart' show releaseFollowsChanged;
import '../site_icons.dart';
import 'series_books.dart';
import 'series_offer.dart';

/// Opens the series pop-up: every book of the [target] series, which ones are in the
/// library or requested, and Request buttons for the rest.
Future<void> showSeriesBooksPopup(
  BuildContext context, {
  required SeriesBooksClient client,
  required SeriesTarget target,
  ValueChanged<int>? onOpenBook,
  VoidCallback? onRequested,
  bool prompted = false,
  SeriesBooksResult? initial,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => SeriesBooksPopup(
        client: client,
        target: target,
        prompted: prompted,
        initial: initial,
        scrollController: scroll,
        onOpenBook: onOpenBook,
        onRequested: onRequested,
      ),
    ),
  );
}

/// After a request: looks the series up quietly and opens the pop-up only
/// when there is something to offer, so a finished series never interrupts.
/// That is a book of it still missing, or, for its first book, following it.
/// [onlyEarlier] passes over later books, for a list that has them already.
Future<void> offerSeriesBooks(
  BuildContext context, {
  required SeriesBooksClient client,
  required SeriesTarget target,
  ValueChanged<int>? onOpenBook,
  VoidCallback? onRequested,
  bool onlyEarlier = false,
}) async {
  if (target.name.trim().isEmpty) return;
  try {
    if (!await client.allowed() || !await client.canRequest()) return;
    final found = await client.load(target);
    final place = placeInSeries(found.books, target);
    final others = onlyEarlier ? place.earlier : [for (final b in found.missing) if (b.key != place.key) b];
    final canFollow = place.first && found.books.isNotEmpty && !found.followed;
    if ((others.isEmpty && !canFollow) || !context.mounted) return;
    await showSeriesBooksPopup(context,
        client: client, target: target, onOpenBook: onOpenBook, onRequested: onRequested, prompted: true, initial: found);
  } catch (e) {
    debugPrint('[Stacks] series offer: $e');
  }
}

class SeriesBooksPopup extends StatefulWidget {
  final SeriesBooksClient client;
  final SeriesTarget target;
  final bool prompted;
  final SeriesBooksResult? initial;
  final ScrollController? scrollController;
  final ValueChanged<int>? onOpenBook;

  /// Called after the pop-up requests books, so request lists can refresh.
  final VoidCallback? onRequested;

  const SeriesBooksPopup({
    super.key,
    required this.client,
    required this.target,
    this.prompted = false,
    this.initial,
    this.scrollController,
    this.onOpenBook,
    this.onRequested,
  });

  @override
  State<SeriesBooksPopup> createState() => _SeriesBooksPopupState();
}

class _SeriesBooksPopupState extends State<SeriesBooksPopup> {
  SeriesBooksResult? _result;
  bool _loading = false;
  bool _failed = false;
  bool _canRequest = false;
  final Set<String> _busy = {};
  SeriesFollow? _follow;
  bool _followKnown = false;
  bool _followBusy = false;

  String get _seriesName => _result?.seriesName.isNotEmpty == true ? _result!.seriesName : widget.target.name;

  @override
  void initState() {
    super.initState();
    _result = widget.initial;
    _loadPermissions();
    if (_result == null) _load();
  }

  Future<void> _loadPermissions() async {
    final can = await widget.client.canRequest().catchError((_) => false);
    SeriesFollow? follow;
    var known = false;
    try {
      follow = await widget.client.findFollow(widget.target.name);
      known = true;
    } catch (e) {
      debugPrint('[Stacks] series follow: $e');
    }
    if (!mounted) return;
    setState(() {
      _canRequest = can;
      _follow = follow;
      _followKnown = known;
    });
  }

  /// Only the newest lookup may change the list, so a slow retry can't undo a request.
  int _loadGen = 0;

  Future<void> _load() async {
    final gen = ++_loadGen;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final found = await widget.client.load(widget.target);
      if (!mounted || gen != _loadGen) return;
      setState(() => _result = found);
    } catch (e) {
      debugPrint('[Stacks] series books: $e');
      if (mounted && gen == _loadGen) setState(() => _failed = true);
    } finally {
      if (mounted && gen == _loadGen) setState(() => _loading = false);
    }
  }

  void _toast(String text, {bool failed = false}) =>
      showOverlayToast(context, text, icon: failed ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded);

  Future<void> _request(List<String> keys) async {
    if (keys.isEmpty || _busy.isNotEmpty) return;
    setState(() => _busy.addAll(keys));
    try {
      final outcome = await widget.client.request(widget.target, keys);
      // Told even when the pop-up was closed mid-request, so lists still refresh.
      if (outcome.requested.isNotEmpty) widget.onRequested?.call();
      if (!mounted) return;
      if (outcome.requested.length == 1 && keys.length == 1) {
        final title = _result?.books.where((b) => b.key == outcome.requested.first).firstOrNull?.title ?? '';
        _toast('Requested $title');
      } else if (outcome.requested.isNotEmpty) {
        final failed = outcome.failed.length;
        _toast("Requested ${outcome.requested.length} books${failed > 0 ? ", $failed couldn't be requested" : ''}",
            failed: failed > 0);
      } else if (outcome.failed.isNotEmpty) {
        _toast("${outcome.failed.length} couldn't be requested", failed: true);
      }
      if (outcome.requested.isNotEmpty) {
        _loadGen++;
        setState(() => _result = _result?.withRequested(outcome.requested.toSet()));
      }
      await _load();
    } catch (e) {
      debugPrint('[Stacks] series request: $e');
      if (mounted) _toast("Couldn't request that. Try again in a moment.", failed: true);
    } finally {
      if (mounted) setState(() => _busy.clear());
    }
  }


  Future<void> _toggleFollow() async {
    final follow = _follow;
    await _changeFollow(() async {
      if (follow == null) {
        _follow = await _newFollow();
        return 'Following $_seriesName';
      }
      await widget.client.unfollow(follow.id);
      _follow = null;
      return 'Stopped following $_seriesName';
    });
  }

  /// Switching it on follows the series when it is not followed yet.
  Future<void> _setAutoRequest(bool on) async {
    final follow = _follow;
    await _changeFollow(() async {
      _follow = follow == null ? await _newFollow(autoRequest: on) : await widget.client.setAutoRequest(follow.id, on);
      return on
          ? 'New books in $_seriesName will be requested for you'
          : 'New books in $_seriesName will no longer be requested for you';
    });
  }

  Future<SeriesFollow> _newFollow({bool autoRequest = false}) {
    final result = _result;
    return widget.client.follow(
      SeriesTarget(
        name: _seriesName,
        author: widget.target.author,
        hardcoverIds: result?.hardcoverIds ?? const [],
        audibleAsins: result?.audibleAsins ?? const [],
      ),
      seriesId: result?.seriesId,
      autoRequest: autoRequest,
    );
  }

  Future<void> _changeFollow(Future<String> Function() change) async {
    setState(() => _followBusy = true);
    try {
      final done = await change();
      if (mounted) _toast(done);
      releaseFollowsChanged.value++;
    } catch (e) {
      debugPrint('[Stacks] series follow toggle: $e');
      if (mounted) _toast("Couldn't change that. Try again in a moment.", failed: true);
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  void _openBook(int id) {
    Navigator.of(context).pop();
    widget.onOpenBook?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final result = _result;
    final books = result?.books ?? const <SeriesBook>[];
    final place = placeInSeries(books, widget.target);
    // The book just requested is left out: its other format may be missing on purpose.
    final missing = [
      for (final b in result?.missing ?? const <SeriesBook>[])
        if (!(widget.prompted && b.key == place.key)) b,
    ];
    final showEarlier = _canRequest && place.earlier.isNotEmpty;
    // Left out when the earlier books are all that is missing, since both buttons would ask for the same ones.
    final showAll = _canRequest && missing.length > (showEarlier ? place.earlier.length : 0);
    final following = _follow != null;
    final allSeries = following && result?.autoRequestsAllSeries == true;

    Widget message(String text, {Widget? action}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            if (action != null) ...[const SizedBox(height: 12), action],
          ]),
        );

    final body = <Widget>[];
    if (books.isEmpty) {
      if (_loading || (result == null && !_failed)) {
        body.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Row(children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text('Looking up the series...', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ));
      } else if (_failed) {
        body.add(message("Couldn't look up this series. Try again in a moment.",
            action: OutlinedButton(onPressed: _load, child: const Text('Try again'))));
      } else if (result != null && !result.hasSources) {
        body.add(message('No book sites are turned on for New Releases, so the series cannot be looked up. '
            'An admin can turn on Hardcover or Audible in the metadata settings.'));
      } else {
        body.add(message('The book sites did not list any books for this series.'));
      }
    } else {
      if (_failed) {
        body.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Expanded(
              child: Text("Couldn't refresh this list.", style: tt.bodySmall?.copyWith(color: cs.error)),
            ),
            TextButton(key: const Key('series-refresh-retry'), onPressed: _load, child: const Text('Try again')),
          ]),
        ));
      }
      if (result!.failedSources.isNotEmpty) {
        body.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text('Some book sites did not answer, so this list may be missing books.',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ));
      }
      for (var i = 0; i < books.length; i++) {
        if (i > 0) body.add(Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)));
        body.add(_SeriesBookRow(
          book: books[i],
          formats: result.formats,
          canRequest: _canRequest,
          busy: _busy.contains(books[i].key),
          anyBusy: _busy.isNotEmpty,
          onRequest: _request,
          onOpenBook: widget.onOpenBook == null ? null : _openBook,
        ));
      }
    }

    final footerNotes = <String>[
      if (result != null && result.formats.isNotEmpty)
        'Requests are for: ${formatList(result.formats.map(formatName))}',
      if (books.isNotEmpty && missing.isEmpty) 'You have every book in this series, or have requested it.',
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.prompted ? 'More books in $_seriesName' : _seriesName,
              style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            widget.prompted
                ? 'This book is part of a series. Want the others too?'
                : 'Every book in this series, and which ones you still need.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ]),
      ),
      Divider(height: 1, color: cs.outlineVariant),
      Expanded(
        child: ListView(
          controller: widget.scrollController,
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
          children: body,
        ),
      ),
      Divider(height: 1, color: cs.outlineVariant),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final note in footerNotes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(note, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
            const SizedBox(height: 4),
            if (_followKnown)
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                OutlinedButton.icon(
                  key: const ValueKey('series-follow'),
                  onPressed: _followBusy ? null : _toggleFollow,
                  style: following
                      ? OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          foregroundColor: cs.primary,
                          backgroundColor: cs.primary.withValues(alpha: 0.10),
                          side: BorderSide(color: cs.primary.withValues(alpha: 0.4)),
                        )
                      : OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 14)),
                  icon: Icon(following ? SiteIcons.bellRing : SiteIcons.bellPlus, size: 18),
                  label: Text(following ? 'Following' : 'Follow'),
                ),
                if (_canRequest && result != null)
                  AutoRequestSwitch(
                    value: _follow?.autoRequest == true,
                    allSeries: allSeries,
                    label: 'Auto-request',
                    onChanged: _followBusy ? null : _setAutoRequest,
                  ),
              ]),
            if (showEarlier || showAll) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                if (showEarlier)
                  FilledButton(
                    key: const ValueKey('series-request-earlier'),
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: _busy.isNotEmpty ? null : () => _request([for (final b in place.earlier) b.key]),
                    child: Text('Request earlier books (${place.earlier.length})'),
                  ),
                if (showAll)
                  _RequestAllButton(
                    label: '${widget.prompted && place.first ? 'Request the rest' : 'Request all missing'} (${missing.length})',
                    outlined: showEarlier,
                    working: _busy.length > 1,
                    onPressed: _busy.isNotEmpty ? null : () => _request([for (final b in missing) b.key]),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    ]);
  }
}

class _RequestAllButton extends StatelessWidget {
  final String label;
  final bool outlined;
  final bool working;
  final VoidCallback? onPressed;
  const _RequestAllButton({required this.label, required this.outlined, required this.working, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (working) ...[
        const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 8),
      ],
      Text(label),
    ]);
    const key = ValueKey('series-request-all');
    return outlined
        ? OutlinedButton(
            key: key,
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: onPressed,
            child: child)
        : FilledButton(
            key: key, style: FilledButton.styleFrom(visualDensity: VisualDensity.compact), onPressed: onPressed, child: child);
  }
}

/// Whether the new books of one series are requested as they are announced.
/// Locked on while the New Releases setting covers every followed series.
class AutoRequestSwitch extends StatelessWidget {
  final bool value;
  final bool allSeries;
  final String? label;
  final ValueChanged<bool>? onChanged;
  const AutoRequestSwitch({super.key, required this.value, required this.allSeries, this.label, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final text = label;
    final change = allSeries ? null : onChanged;
    final toggle = Switch(
      value: allSeries || value,
      onChanged: change,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Tooltip(
      message: allSeries
          ? 'Your New Releases setting already requests new books in every series you follow'
          : 'Auto-request new books',
      child: text == null
          ? toggle
          : MergeSemantics(
              child: GestureDetector(
                onTap: change == null ? null : () => change(!value),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  toggle,
                  const SizedBox(width: 6),
                  Flexible(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
                ]),
              ),
            ),
    );
  }
}

class _SeriesBookRow extends StatelessWidget {
  final SeriesBook book;
  final List<String> formats;
  final bool canRequest;
  final bool busy;
  final bool anyBusy;
  final void Function(List<String> keys) onRequest;
  final ValueChanged<int>? onOpenBook;

  const _SeriesBookRow({
    required this.book,
    required this.formats,
    required this.canRequest,
    required this.busy,
    required this.anyBusy,
    required this.onRequest,
    this.onOpenBook,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final small = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final placeholder = Container(
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(SiteIcons.bookOpen, size: 16, color: cs.onSurfaceVariant),
    );
    final partly = book.partlyLabel(formats);
    final date = book.dateLine;

    Widget trailing;
    if (!book.isMissing) {
      final owned = book.status == 'owned';
      final label = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(SiteIcons.check, size: 16, color: cs.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(owned ? 'In library' : 'Requested', style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
      ]);
      trailing = owned && book.ownedBookId != null && onOpenBook != null
          ? TextButton(onPressed: () => onOpenBook!(book.ownedBookId!), child: label)
          : Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: label);
    } else if (canRequest) {
      trailing = OutlinedButton.icon(
        onPressed: anyBusy ? null : () => onRequest([book.key]),
        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        icon: busy
            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(SiteIcons.plus, size: 16),
        label: const Text('Request'),
      );
    } else {
      trailing = const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            width: 40,
            height: 56,
            child: book.coverUrl == null
                ? placeholder
                : Image.network(book.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (book.numberLabel != null) Text(book.numberLabel!, style: small),
            Text(book.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (book.comingSoon || date != null || partly != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (book.comingSoon)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(SiteIcons.clock, size: 11, color: cs.primary),
                        const SizedBox(width: 3),
                        Text('Coming soon',
                            style: tt.labelSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  if (date != null) Text(date, style: small),
                  if (partly != null) Text(partly, style: small),
                ]),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        trailing,
      ]),
    );
  }
}
