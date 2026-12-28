import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/api_service.dart';
import '../brand/title_font.dart';
import '../site_icons.dart';
import 'story_client.dart';
import 'story_guide_status.dart';

const _textFormats = {'epub', 'kepub', 'mobi', 'azw3', 'azw'};

/// The book a story guide is read from: this one when it has an ebook,
/// otherwise a linked edition that does.
class StoryGuideSource {
  final int bookId;
  final String? title;
  final bool linked;
  const StoryGuideSource(this.bookId, {this.title, this.linked = false});
}

/// Why the card couldn't ask about a guide, or null when the server has no
/// story guides to ask about.
String? storyGuideLoadError(Object e) {
  if (e is! StacksApiException) return "Couldn't reach the server.";
  if (e.status == 404) return null;
  final body = e.body;
  if (body is Map && body['errorCode'] == 'API_KEY_ROUTE_FORBIDDEN') {
    return "This app is signed in with an API key, and those can't use story guides. "
        'Sign in with your username and password instead.';
  }
  final message = (e.message ?? '').trim();
  return message.isEmpty ? 'The server answered with error ${e.status}.' : message;
}

/// Dawson's Stacks: a book's story guide on its page. Shows a ready guide to
/// everyone, and lets someone who may build guides build, follow and steer one.
class StoryGuideCard extends StatefulWidget {
  final StoryClient client;
  final int bookId;

  /// Opens Constellations once the guide is ready.
  final VoidCallback? onOpenConstellations;

  const StoryGuideCard({super.key, required this.client, required this.bookId, this.onOpenConstellations});

  @override
  State<StoryGuideCard> createState() => _StoryGuideCardState();
}

class _StoryGuideCardState extends State<StoryGuideCard> {
  StoryGuideSource? _source;
  StoryGuideStatus? _status;
  StoryGuideAction? _pending;
  String? _error;

  /// Why the first ask failed. Said on the card, since a card that only hides
  /// reads as a book with no story guide.
  String? _loadError;
  bool _loading = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StoryGuideCard old) {
    super.didUpdateWidget(old);
    if (old.bookId != widget.bookId) {
      _poll?.cancel();
      setState(() {
        _source = null;
        _status = null;
        _loadError = null;
      });
      _load();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _retryLoad() {
    setState(() => _loading = true);
    _load();
  }

  Future<void> _load() async {
    final bookId = widget.bookId;
    try {
      final own = StoryGuideStatus.fromJson(await widget.client.guideStatus(bookId));
      var source = StoryGuideSource(bookId);
      var status = own;
      if (own.fileId == null) {
        final linked = await _linkedEbook();
        if (linked != null) {
          source = linked;
          status = StoryGuideStatus.fromJson(await widget.client.guideStatus(linked.bookId));
        }
      }
      if (!mounted || bookId != widget.bookId) return;
      setState(() {
        _source = source;
        _status = status.fileId == null ? null : status;
        _error = null;
        _loadError = null;
        _loading = false;
      });
      _schedule();
    } catch (e) {
      debugPrint('[Stacks] story guide status failed for $bookId: $e');
      if (!mounted || bookId != widget.bookId) return;
      setState(() {
        _loadError = storyGuideLoadError(e);
        _loading = false;
      });
    }
  }

  /// A linked edition with an ebook, for an audiobook that has none itself.
  Future<StoryGuideSource?> _linkedEbook() async {
    final book = await widget.client.book(widget.bookId);
    final linked = book['linkedBooks'];
    if (linked is! List) return null;
    for (final entry in linked.whereType<Map<String, dynamic>>()) {
      final formats = (entry['formats'] as List?)?.whereType<String>().map((f) => f.toLowerCase()) ?? const [];
      final id = entry['bookId'];
      if (id is int && formats.any(_textFormats.contains)) {
        return StoryGuideSource(id, title: entry['title'] as String?, linked: true);
      }
    }
    return null;
  }

  Future<void> _refresh() async {
    final source = _source;
    if (source == null) return;
    try {
      final status = StoryGuideStatus.fromJson(await widget.client.guideStatus(source.bookId));
      if (!mounted) return;
      setState(() => _status = status.fileId == null ? null : status);
      _schedule();
    } catch (e) {
      debugPrint('[Stacks] story guide refresh failed: $e');
      _schedule();
    }
  }

  void _schedule() {
    _poll?.cancel();
    if (_status?.changing == true) _poll = Timer(const Duration(seconds: 5), _refresh);
  }

  Future<void> _perform(StoryGuideAction action) async {
    final source = _source;
    final status = _status;
    if (source == null || status == null || _pending != null) return;
    if (!await _confirm(action, status)) return;
    setState(() {
      _pending = action;
      _error = null;
    });
    final api = widget.client;
    final id = source.bookId;
    final file = status.fileId;
    try {
      final json = switch (action) {
        StoryGuideAction.build => await api.guideBuild(id, file, 'build'),
        StoryGuideAction.update => await api.guideBuild(id, file, 'update'),
        StoryGuideAction.rebuild => await api.guideBuild(id, file, 'rebuild'),
        StoryGuideAction.retry ||
        StoryGuideAction.keepBuilding ||
        StoryGuideAction.resume =>
          await api.guideJob(id, file, 'retry'),
        StoryGuideAction.cancelBuild || StoryGuideAction.dismiss => await api.guideJob(id, file, 'cancel'),
        StoryGuideAction.useOffer => await api.guideMatch(id, file, true),
        StoryGuideAction.skipOffer => await api.guideMatch(id, file, false),
      };
      if (!mounted) return;
      setState(() => _status = StoryGuideStatus.fromJson(json));
    } on StacksApiException catch (e) {
      // A refused build answers 409 with the status, which says why.
      final body = e.body;
      if (!mounted) return;
      setState(() {
        if (e.status == 409 && body is Map<String, dynamic>) {
          _status = StoryGuideStatus.fromJson(body);
        } else {
          _error = e.message ?? "That didn't work. Try again in a moment.";
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = "Couldn't reach the server. Try again in a moment.");
    } finally {
      if (mounted) setState(() => _pending = null);
      _schedule();
    }
  }

  Future<bool> _confirm(StoryGuideAction action, StoryGuideStatus status) async {
    final (String title, String body, String? estimate, String yes, bool destructive)? ask = switch (action) {
      StoryGuideAction.build => (
          'Build a story guide?',
          "Your server's AI reads the whole book once. Everyone who reads this book can use it.",
          storyGuideEstimateText(status.estimate),
          'Build',
          false,
        ),
      StoryGuideAction.update => (
          'Update the story guide?',
          'Only the parts improved since it was built are redone.',
          storyGuideEstimateText(status.updateEstimate),
          'Update',
          false,
        ),
      StoryGuideAction.rebuild => (
          'Rebuild the story guide from scratch?',
          'Replaces the guide for everyone who reads this book. Fixes made for everyone are kept.',
          storyGuideEstimateText(status.estimate),
          'Rebuild',
          false,
        ),
      StoryGuideAction.cancelBuild => (
          'Cancel the build?',
          status.job?.kind == 'rebuild' ? 'The current guide stays.' : 'Work done so far is kept for next time.',
          null,
          'Cancel build',
          true,
        ),
      StoryGuideAction.keepBuilding => (
          'Keep building?',
          status.job?.spentCost != null
              ? 'This build has cost ${formatDollars(status.job!.spentCost!)} so far, more than expected. '
                  'It keeps going until it next asks.'
              : 'This build is costing more than expected. It keeps going until it next asks.',
          null,
          'Continue',
          false,
        ),
      _ => null,
    };
    if (ask == null) return true;
    final (title, body, estimate, yes, destructive) = ask;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(estimate == null ? body : '$body\n\n$estimate.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(action == StoryGuideAction.cancelBuild ? 'Keep building' : 'Not now'),
            ),
            FilledButton(
              style: destructive ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(yes),
            ),
          ],
        );
      },
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final presentation = storyGuidePresentation(_status);
    final loadError = _loadError;
    if (presentation.isEmpty && loadError == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final source = _source;
    final extra = presentation.menu.where((a) => !_rowActions(presentation).contains(a)).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(SiteIcons.galaxy, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Story guide', style: tt.cardTitle?.copyWith(fontWeight: FontWeight.w600)),
          ),
          if (_pending != null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (extra.isNotEmpty)
            PopupMenuButton<StoryGuideAction>(
              tooltip: 'Story guide actions',
              icon: Icon(SiteIcons.ellipsis, color: cs.onSurfaceVariant),
              onSelected: _perform,
              itemBuilder: (_) => [for (final a in extra) PopupMenuItem(value: a, child: Text(a.label))],
            )
          else
            const SizedBox(height: 40),
        ]),
        if (source != null && source.linked)
          Padding(
            padding: const EdgeInsets.only(bottom: 6, right: 8),
            child: Text(
              source.title == null ? 'From your ebook edition' : 'From your ebook edition of ${source.title}',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        if (loadError != null)
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(loadError, style: tt.bodyMedium?.copyWith(height: 1.4)),
              const SizedBox(height: 10),
              FilledButton.tonal(
                key: const ValueKey('story-guide-retry'),
                onPressed: _loading ? null : _retryLoad,
                child: const Text('Try again'),
              ),
            ]),
          ),
        for (final row in presentation.rows) Padding(padding: const EdgeInsets.only(right: 8, top: 4), child: _row(row, cs, tt)),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 8),
            child: Text(_error!, style: tt.bodySmall?.copyWith(color: cs.error)),
          ),
      ]),
    );
  }

  Set<StoryGuideAction> _rowActions(StoryGuidePresentation p) => {
        for (final row in p.rows)
          ...switch (row) {
            StoryGuideBuildRow() => [StoryGuideAction.build],
            StoryGuideUpdateRow() => [StoryGuideAction.update],
            StoryGuideNoticeRow(:final actions) => actions,
            StoryGuideOfferRow() => [StoryGuideAction.useOffer],
            StoryGuideProgressRow() || StoryGuideWaitingRow() => [StoryGuideAction.cancelBuild],
            _ => const <StoryGuideAction>[],
          },
      };

  Widget _row(StoryGuideRow row, ColorScheme cs, TextTheme tt) {
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.4);
    final body = tt.bodyMedium?.copyWith(height: 1.4);
    return switch (row) {
      StoryGuideReadyRow(:final guide) => _ready(guide, cs, tt, muted),
      StoryGuideBuildRow(:final estimate) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('No story guide yet. Building one lets you see who is who and recap the book.', style: body),
          if (storyGuideEstimateText(estimate) case final e?) ...[
            const SizedBox(height: 4),
            Text(e, style: muted),
          ],
          const SizedBox(height: 10),
          _buttons([StoryGuideAction.build], cs),
        ]),
      StoryGuideCheckingRow() => Row(children: [
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text('Checking this book', style: muted),
        ]),
      StoryGuideWaitingRow(:final title, :final ahead) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((_status?.canManage ?? false) ? 'Waiting to start' : title, style: body),
          if (ahead != null) Text('$ahead book${ahead == 1 ? '' : 's'} ahead', style: muted),
          if (_status?.canManage ?? false) ...[const SizedBox(height: 10), _buttons([StoryGuideAction.cancelBuild], cs)],
        ]),
      StoryGuideProgressRow() => _progress(row, cs, tt, body, muted),
      StoryGuideNoticeRow(:final title, :final sentence, :final actions, :final settingsHint) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != 'Story guide') Text(title, style: muted),
          Text(sentence, style: body),
          if (settingsHint) Text("Change this in the server's AI settings on the website.", style: muted),
          if (actions.isNotEmpty) ...[const SizedBox(height: 10), _buttons(actions, cs)],
        ]),
      StoryGuideUpdateRow() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 6),
          Text('An improved story guide is available.', style: body),
          if (storyGuideEstimateText(_status?.updateEstimate) case final e?) Text(e, style: muted),
          const SizedBox(height: 10),
          _buttons([StoryGuideAction.update], cs),
        ]),
      StoryGuideOfferRow(:final offer) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            offer.title == null
                ? 'Another copy of this book has a story guide that fits most of this one.'
                : 'Your ${offer.format ?? 'other'} copy of ${offer.title} has a story guide that fits most of this one.',
            style: body,
          ),
          const SizedBox(height: 10),
          _buttons([StoryGuideAction.useOffer, StoryGuideAction.skipOffer], cs),
        ]),
    };
  }

  Widget _ready(StoryGuideInfo guide, ColorScheme cs, TextTheme tt, TextStyle? muted) {
    final coverage = guide.coverage;
    final whole = coverage == null || coverage >= 0.995;
    final built = guide.builtAt == null ? null : DateFormat.yMMMd().format(guide.builtAt!);
    final counts = guide.counts;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(SiteIcons.circleCheck, size: 16, color: cs.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            whole ? 'Ready · whole book' : 'Ready · ${(coverage * 100).round()}% of the book',
            style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ]),
      if (built != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text('Built $built', style: muted)),
      if (counts != null) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (n, one, many) in [
            (counts.people, 'person', 'people'),
            (counts.places, 'place', 'places'),
            (counts.terms, 'term', 'terms'),
            (counts.ties, 'tie', 'ties'),
            (counts.summaries, 'chapter summary', 'chapter summaries'),
          ])
            if (n > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('${NumberFormat.decimalPattern().format(n)} ${n == 1 ? one : many}',
                    style: tt.labelSmall?.copyWith(color: cs.primary)),
              ),
        ]),
      ],
      if (widget.onOpenConstellations != null) ...[
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: widget.onOpenConstellations,
          icon: const Icon(SiteIcons.sparkles, size: 18),
          label: const Text('Constellations'),
        ),
      ],
    ]);
  }

  Widget _progress(StoryGuideProgressRow row, ColorScheme cs, TextTheme tt, TextStyle? body, TextStyle? muted) {
    Widget bar(String label, double? value) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: muted)),
              if (value != null) Text('${(value * 100).round()}%', style: muted),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: cs.onSurface.withValues(alpha: 0.08),
              ),
            ),
          ]),
        );
    final left = row.minutesLeft;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(row.title, style: body?.copyWith(fontWeight: FontWeight.w600)),
      bar('This step: ${row.step}', row.fraction),
      if (row.overall != null) bar('Overall', row.overall),
      if (left != null || row.spentCost != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            [
              if (left != null) 'About $left minute${left == 1 ? '' : 's'} left',
              if (row.spentCost != null) '${formatDollars(row.spentCost!)} so far',
            ].join(' · '),
            style: muted,
          ),
        ),
      const SizedBox(height: 10),
      _buttons([StoryGuideAction.cancelBuild], cs),
    ]);
  }

  Widget _buttons(List<StoryGuideAction> actions, ColorScheme cs) {
    final busy = _pending != null;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (i, a) in actions.indexed)
        if (i == 0 && a != StoryGuideAction.cancelBuild && a != StoryGuideAction.dismiss)
          FilledButton.tonal(onPressed: busy ? null : () => _perform(a), child: Text(a.label))
        else
          OutlinedButton(onPressed: busy ? null : () => _perform(a), child: Text(a.label)),
    ]);
  }
}
