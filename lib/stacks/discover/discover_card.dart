import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../widgets/action_pill.dart';
import '../../widgets/html_description.dart';
import '../book_page/poster_book_page.dart' show BookToolbar;
import '../brand/title_font.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../releases/new_releases.dart';
import '../releases/release_store_badges.dart' show openStorePage;
import '../../services/bookorbit_mapper.dart';
import '../site_icons.dart';
import 'discover.dart';
import 'discover_covers.dart';
import 'discover_env.dart';

/// Holding a cover: what can be done with the book, without opening its card.
void showDiscoverHoldMenu(BuildContext page, DiscoverEnv env, DiscoverBook b) {
  final nav = Navigator.of(page);
  final store = env.store;
  unawaited(showModalBottomSheet<void>(
    context: page,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) {
      final cs = Theme.of(sheet).colorScheme;
      final muted = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
      void then(VoidCallback act) {
        Navigator.pop(sheet);
        act();
      }

      Widget format(IconData icon, String tip, String f) => IconButton(
            tooltip: tip,
            icon: Icon(icon, size: 20, color: cs.onSurfaceVariant),
            onPressed: () => then(() => env.request(nav, b, formats: [f])),
          );
      final formats = store.formatsToRequest(b);
      return SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(children: [
              DiscoverArt(url: b.coverUrl, title: b.title, square: b.square, width: 52, radius: 8, icons: env.icons),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(sheet).textTheme.sectionTitle),
                  SeriesLine(name: b.seriesName, index: b.seriesIndex, style: muted),
                  Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                ]),
              ),
            ]),
          ),
          if (store.canRequest && !store.requested.contains(b.workKey))
            _SheetRow(
              icon: SiteIcons.bookPlus,
              label: requestWords(formats),
              onTap: () => then(() => env.request(nav, b)),
              end: store.access?.formatLocked == true
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      format(SiteIcons.bookOpen, 'Request ebook', 'ebook'),
                      format(SiteIcons.headphones, 'Request audiobook', 'audiobook'),
                    ]),
            ),
          if (canSave(env, b))
            _SheetRow(
              icon: store.isSaved(b) ? Icons.bookmark_rounded : SiteIcons.bookmark,
              label: store.isSaved(b) ? 'Remove from Saved' : 'Save for later',
              onTap: () => then(() => env.save(nav, b)),
            ),
          _SheetRow(
            icon: SiteIcons.eyeOff,
            label: 'Not interested',
            onTap: () => then(() => env.hide(nav, b)),
          ),
          const SizedBox(height: 12),
        ]),
      );
    },
  ));
}

/// Saved belongs to suggestions, and a book there needs a site to lead back to.
bool canSave(DiscoverEnv env, DiscoverBook b) =>
    env.store.access?.suggestions == true &&
    // The server keeps no list for somebody who has not agreed to lookups yet.
    env.store.acknowledged &&
    (b.release == null || b.links.isNotEmpty);

class _SheetRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? end;
  const _SheetRow({required this.icon, required this.label, required this.onTap, this.end});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        minTileHeight: 52,
        leading: Icon(icon, size: 21, color: Theme.of(context).colorScheme.primary),
        title: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        trailing: end,
        onTap: onTap,
      );
}

/// The website's pull-out book card, as a slide-up sheet with the full summary.
void showDiscoverCard(BuildContext page, DiscoverEnv env, DiscoverBook b) {
  final nav = Navigator.of(page);
  unawaited(showModalBottomSheet<void>(
    context: page,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.97,
      builder: (_, scroll) => DiscoverCard(nav: nav, env: env, book: b, scroll: scroll),
    ),
  ));
}

class DiscoverCard extends StatefulWidget {
  /// The page's own navigator: messages and follow-up pages outlive this sheet.
  final NavigatorState nav;
  final DiscoverEnv env;
  final DiscoverBook book;
  final ScrollController? scroll;
  const DiscoverCard({super.key, required this.nav, required this.env, required this.book, this.scroll});

  @override
  State<DiscoverCard> createState() => _DiscoverCardState();
}

class _DiscoverCardState extends State<DiscoverCard> {
  late DiscoverBook b = widget.book;
  bool _loadingDetails = false;

  DiscoverEnv get env => widget.env;

  @override
  void initState() {
    super.initState();
    final release = b.release;
    if (release != null) _loadDetails(release);
    unawaited(env.store.checkRequests([b]));
  }

  Future<void> _loadDetails(NewRelease release) async {
    _loadingDetails = true;
    try {
      final details = await env.store.client.releaseDetails(release.id);
      if (mounted) setState(() => b = b.withDetails(details));
    } catch (e) {
      debugPrint('[Stacks] release details: $e');
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  void _leave(VoidCallback then) {
    Navigator.pop(context);
    then();
  }

  void _request([List<String>? formats]) => env.request(widget.nav, b, formats: formats);
  void _save() => env.save(widget.nav, b);
  void _moreLike() => _leave(() => env.moreLike(b));
  void _openSeries() => env.openSeries(widget.nav, b);

  void _notInterested() {
    if (b.release != null) return _leave(() => env.hide(widget.nav, b));
    final author = b.authors.firstOrNull;
    final series = b.seriesName;
    unawaited(showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        void pick(VoidCallback then) {
          Navigator.pop(sheet);
          _leave(then);
        }

        return SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _SheetRow(
                icon: SiteIcons.eyeOff, label: 'Hide this book', onTap: () => pick(() => env.hide(widget.nav, b))),
            _SheetRow(
                icon: LucideIcons.bookCheck,
                label: 'Already read',
                onTap: () => pick(() => env.hide(widget.nav, b, read: true))),
            if (author != null)
              _SheetRow(
                  icon: SiteIcons.userRound,
                  label: 'Hide books by $author',
                  onTap: () => pick(() => env.mute(widget.nav, 'author', author))),
            if (series != null)
              _SheetRow(
                  icon: SiteIcons.library,
                  label: 'Hide this series',
                  onTap: () => pick(() => env.mute(widget.nav, 'series', series))),
            const SizedBox(height: 12),
          ]),
        );
      },
    ));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([env.store, RatingMemory.scale]),
        builder: (context, _) => _card(context),
      );

  Widget _card(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    final store = env.store;
    final saved = store.isSaved(b);
    final release = b.release;
    final glow = DiscoverArt.source(b.coverUrl, env.icons);
    final facts = _facts();
    final day = release == null ? b.releaseDay : null;
    final out = day != null && !day.isAfter(env.today);
    final sites = [
      if (release != null)
        ...release.storeLinks(amazonDomain: env.amazonDomain)
      else
        for (final l in b.links)
          if (l.url.isNotEmpty && discoverSources.contains(l.source))
            StoreLink.fromBadge(BookOrbitMapper.providerBadge(l.source), l.url),
    ];

    return Stack(children: [
      if (glow != null)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 340,
          child: _ScrollsAway(
            scroll: widget.scroll,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.1, 0.96],
                colors: [Colors.white, Colors.transparent],
              ).createShader(r),
              // Drawn a few pixels wide and stretched: a soft glow without a costly blur.
              child: Opacity(
                opacity: 0.5,
                child: CachedNetworkImage(
                  imageUrl: glow.$1,
                  httpHeaders: glow.$2,
                  memCacheWidth: 10,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
        Center(
          child: Container(
            width: 34,
            height: 4,
            decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 30, offset: Offset(0, 14))],
            ),
            child: DiscoverArt(
                url: b.coverUrl,
                title: b.title,
                square: b.square,
                width: b.square ? 184 : 148,
                radius: 14,
                icons: env.icons),
          ),
        ),
        const SizedBox(height: 20),
        Text(b.title, textAlign: TextAlign.center, style: tt.sectionTitle?.copyWith(fontSize: 25, height: 1.15)),
        const SizedBox(height: 5),
        if (b.seriesName != null)
          Center(
            child: env.canOpenSeries(b)
                ? InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _openSeries,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: SeriesLine(
                          name: b.seriesName, index: b.seriesIndex, style: muted.copyWith(color: cs.primary)),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: SeriesLine(name: b.seriesName, index: b.seriesIndex, style: muted),
                  ),
          ),
        Text(b.authorLine, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: cs.onSurface)),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: cs.surface.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
            ),
            child: IntrinsicHeight(
              child: Row(children: [
                for (final (i, f) in facts.indexed) ...[
                  if (i > 0) VerticalDivider(width: 1, color: cs.onSurface.withValues(alpha: 0.12)),
                  Expanded(child: f),
                ],
              ]),
            ),
          ),
        ],
        if (store.canRequest) ...[const SizedBox(height: 14), ..._requestArea(context)],
        const SizedBox(height: 10),
        BookToolbar(items: [
          if (canSave(env, b))
            ActionPillData(
                icon: saved ? Icons.bookmark_rounded : SiteIcons.bookmark,
                label: saved ? 'Saved' : 'Save',
                tint: saved ? cs.primary : null,
                onTap: _save),
          if (release == null && DiscoverSeed.like(b) != null)
            ActionPillData(icon: SiteIcons.sparkles, label: 'More like this', onTap: _moreLike),
          ActionPillData(icon: SiteIcons.eyeOff, label: 'Not interested', onTap: _notInterested),
        ]),
        const SizedBox(height: 14),
        for (final r in b.reasons)
          if (!store.isSetAside(r))
            _Why(
              icon: LucideIcons.compass,
              before: r.words.$1,
              name: r.title,
              after: r.words.$2,
              action: "Don't use",
              label: 'Stop suggesting books because of ${r.title}',
              onTap: () => env.setAside(widget.nav, r),
            ),
        for (final f in release?.matchedFollows ?? const <MatchedFollow>[])
          _Why(
            icon: f.isAuthor ? SiteIcons.userRound : SiteIcons.library,
            before: 'You follow ',
            name: f.name,
            action: 'Unfollow',
            label: f.unfollowLabel,
            onTap: () => _leave(() => env.unfollow(widget.nav, release!, f)),
          ),
        if (_loadingDetails)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
          )
        else if (b.description != null) ...[
          const SizedBox(height: 8),
          HtmlDescription(
              html: b.description!,
              maxLines: null,
              style: TextStyle(fontSize: 14.5, height: 1.5, color: cs.onSurface.withValues(alpha: 0.88))),
        ],
        const SizedBox(height: 16),
        if (b.narrators.isNotEmpty) _line(LucideIcons.mic, 'Narrated by ${b.narrators.join(', ')}', muted),
        if (day != null)
          _line(LucideIcons.calendarDays, '${out ? 'Released' : 'Out'} ${dayLabel(b.releaseDate!)}', muted),
        if (sites.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final s in sites)
              OutlinedButton.icon(
                onPressed: () => openStorePage(s.url),
                icon: SiteLogo(s.key, icons: env.icons, size: 16),
                label: Text(s.label, semanticsLabel: 'Open on ${s.label}'),
              ),
          ]),
        ],
      ]),
    ]);
  }

  Widget _line(IconData icon, String text, TextStyle style) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 15, color: style.color)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: style)),
        ]),
      );

  List<Widget> _facts() {
    final cs = Theme.of(context).colorScheme;
    final scale = RatingMemory.scale.value;
    final named = env.store.sources.length > 1;
    final release = b.release;
    Widget icon(IconData i) => Icon(i, size: 16, color: cs.primary);
    return [
      for (final r in b.ratings)
        _Fact(
          mark: named ? SiteLogo(r.source, icons: env.icons, size: 16) : icon(Icons.star_rounded),
          value: scale.site(r.rating),
          under: r.count == null ? discoverSourceName(r.source) : '${shortCount(r.count!)} rating${r.count == 1 ? '' : 's'}',
          label: '${ratingWords(r)}'
              '${r.count == null ? '' : ', ${r.count} rating${r.count == 1 ? '' : 's'}'}',
        ),
      if (release?.ebookDate case final day?) _Fact(mark: icon(SiteIcons.bookOpen), value: shortDay(day), under: 'Ebook'),
      if (release?.audiobookDate case final day?)
        _Fact(mark: icon(SiteIcons.headphones), value: shortDay(day), under: 'Audiobook'),
      if (b.durationSeconds case final s? when s > 0)
        _Fact(mark: icon(SiteIcons.clock), value: listeningTime(s), under: 'Listening time'),
    ];
  }

  List<Widget> _requestArea(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = env.store;
    final mine = store.requestedFormats(b);
    final busy = store.sending.contains(b.workKey);
    const good = Color(0xFF6FD694);
    return [
      if (mine.isNotEmpty)
        Container(
          height: 50,
          decoration: BoxDecoration(
            color: good.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: good.withValues(alpha: 0.4)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
            const Icon(LucideIcons.bookCheck, size: 18, color: good),
            Text(
                switch (mine.toList()) {
                  ['ebook'] => 'Ebook requested',
                  ['audiobook'] => 'Audiobook requested',
                  _ => 'Requested',
                },
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: good)),
          ]),
        ),
      if (mine.isNotEmpty && store.canAskFor(b)) const SizedBox(height: 8),
      if (store.canAskFor(b))
        _RequestButton(
          words: requestWords(store.formatsToRequest(b)),
          quiet: mine.isNotEmpty,
          busy: busy,
          choices: mine.isEmpty && store.access?.formatLocked != true,
          color: cs.primary,
          onRequest: _request,
          onOther: (choice) => switch (choice) {
            'both' => _request(const ['ebook', 'audiobook']),
            'more' => _leave(() => env.openRequestForm(widget.nav, b)),
            _ => _request([choice]),
          },
        ),
    ];
  }
}

/// Moves up with the page it lies behind, so text never ends up over it.
class _ScrollsAway extends StatelessWidget {
  final ScrollController? scroll;
  final Widget child;
  const _ScrollsAway({required this.scroll, required this.child});

  @override
  Widget build(BuildContext context) {
    final still = ExcludeSemantics(child: child);
    final scroll = this.scroll;
    if (scroll == null) return still;
    return AnimatedBuilder(
      animation: scroll,
      builder: (_, child) => Transform.translate(
          offset: Offset(0, scroll.hasClients ? -scroll.offset.clamp(0.0, 400.0) : 0), child: child),
      child: still,
    );
  }
}

class _RequestButton extends StatelessWidget {
  final String words;
  final bool quiet;
  final bool busy;
  final bool choices;
  final Color color;
  final VoidCallback onRequest;
  final ValueChanged<String> onOther;
  const _RequestButton({
    required this.words,
    required this.quiet,
    required this.busy,
    required this.choices,
    required this.color,
    required this.onRequest,
    required this.onOther,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = quiet ? cs.primary : cs.onPrimary;
    return SizedBox(
      height: 50,
      child: Material(
        color: quiet ? Colors.transparent : cs.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: quiet ? BorderSide(color: cs.primary.withValues(alpha: 0.6)) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          Expanded(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: busy ? null : onRequest,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (busy)
                    SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: ink))
                  else
                    Icon(SiteIcons.bookPlus, size: 19, color: ink),
                  const SizedBox(width: 9),
                  Text(words, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: ink)),
                ]),
              ),
            ),
          ),
          Container(width: 1, height: 26, color: ink.withValues(alpha: 0.3)),
          PopupMenuButton<String>(
            tooltip: 'Other ways to request',
            enabled: !busy,
            onSelected: onOther,
            itemBuilder: (_) => [
              if (choices) ...const [
                PopupMenuItem(value: 'both', child: Text('Ebook and audiobook')),
                PopupMenuItem(value: 'ebook', child: Text('Ebook')),
                PopupMenuItem(value: 'audiobook', child: Text('Audiobook')),
              ],
              const PopupMenuItem(value: 'more', child: Text('More options')),
            ],
            child: SizedBox.square(dimension: 50, child: Icon(SiteIcons.chevronDown, size: 19, color: ink)),
          ),
        ]),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  final Widget mark;
  final String value;
  final String under;
  final String? label;
  const _Fact({required this.mark, required this.value, required this.under, this.label});

  @override
  Widget build(BuildContext context) => Semantics(
        label: label ?? '$under, $value',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
          child: Column(children: [
            FittedBox(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
                mark,
                Text(value, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(height: 2),
            Text(under,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );
}

/// Why the book is here, with a way to stop that.
class _Why extends StatelessWidget {
  final IconData icon;
  final String before;
  final String name;
  final String after;
  final String action;
  final String label;
  final VoidCallback onTap;
  const _Why({
    required this.icon,
    required this.before,
    required this.name,
    this.after = '',
    required this.action,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 2, 4, 2),
      decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Icon(icon, size: 16, color: cs.primary),
        const SizedBox(width: 9),
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: before),
              TextSpan(text: name, style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w600)),
              TextSpan(text: after),
            ]),
            style: TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: cs.onSurface),
          onPressed: onTap,
          child: Text(action,
              semanticsLabel: label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}
