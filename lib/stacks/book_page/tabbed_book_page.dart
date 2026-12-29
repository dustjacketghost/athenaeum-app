import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../../utils/duration_format.dart';
import '../../utils/local_path.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../rating/personal_rating.dart' show RatingScale;
import '../rating/personal_rating_card.dart' show ratingGold;
import '../site_icons.dart';
import '../taxonomy/age_groups.dart';
import '../taxonomy/taxonomy_display.dart';
import '../taxonomy/taxonomy_widgets.dart';

enum BookPageTab {
  overview('Overview'),
  chapters('Chapters'),
  details('Details');

  const BookPageTab(this.label);
  final String label;
}

/// The phone's tabbed book page: a blurred-cover header with the cover beside
/// the title, the rating row, the usual buttons, then Overview, Chapters and
/// Details tabs. The book sheet builds every piece; this only lays them out.
class TabbedBookPage extends StatefulWidget {
  const TabbedBookPage({
    super.key,
    this.controller,
    required this.bottomPadding,
    required this.top,
    this.backdrop,
    this.cover,
    required this.byline,
    this.clearOfClose = false,
    required this.header,
    required this.actions,
    required this.overview,
    required this.chapters,
    required this.details,
  });

  final ScrollController? controller;
  final double bottomPadding;

  /// The sheet's handle, or the room a card leaves above its content.
  final List<Widget> top;

  /// The cover picture, blurred behind the header.
  final Widget? backdrop;
  final Widget? cover;

  /// Title, authors, narrators and the facts line, beside the cover.
  final Widget byline;

  /// Leaves room for a card's close button in the top corner.
  final bool clearOfClose;

  /// Full width under the cover: series and the rating row.
  final List<Widget> header;
  final List<Widget> actions;
  final List<Widget> overview;
  final List<Widget> chapters;
  final List<Widget> details;

  @override
  State<TabbedBookPage> createState() => _TabbedBookPageState();
}

class _TabbedBookPageState extends State<TabbedBookPage> {
  BookPageTab _tab = BookPageTab.overview;

  void _select(BookPageTab tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final tabs = [
      BookPageTab.overview,
      if (widget.chapters.isNotEmpty) BookPageTab.chapters,
      BookPageTab.details,
    ];
    final tab = tabs.contains(_tab) ? _tab : BookPageTab.overview;
    List<Widget> parts(BookPageTab t) => switch (t) {
          BookPageTab.overview => widget.overview,
          BookPageTab.chapters => widget.chapters,
          BookPageTab.details => widget.details,
        };
    final cover = widget.cover;
    final backdrop = widget.backdrop;
    return ListView(
      controller: widget.controller,
      padding: EdgeInsets.only(bottom: widget.bottomPadding),
      children: [
        Stack(children: [
          if (backdrop != null) Positioned.fill(child: BlurredCoverBackdrop(child: backdrop)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ...widget.top,
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (cover != null) ...[cover, const SizedBox(width: 16)],
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 2, right: widget.clearOfClose ? 36 : 0),
                    child: widget.byline,
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              ...widget.header,
              const SizedBox(height: 10),
            ]),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ...widget.actions,
            const SizedBox(height: 18),
            BookPageTabBar(tabs: tabs, selected: tab, onSelect: _select),
            // The tabs not shown stay alive, so a recap still being written
            // on Overview finishes while another tab is open.
            for (final t in tabs)
              Visibility(
                key: ValueKey('book-tab-body-${t.name}'),
                visible: t == tab,
                maintainState: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: parts(t)),
              ),
            const SizedBox(height: 20),
          ]),
        ),
      ],
    );
  }
}

/// The cover blurred behind the top of the page, fading out downwards.
class BlurredCoverBackdrop extends StatelessWidget {
  const BlurredCoverBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final veil = Theme.of(context).scaffoldBackgroundColor;
    return IgnorePointer(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.9), Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
        child: ClipRect(
          child: Stack(fit: StackFit.expand, children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: child,
            ),
            ColoredBox(color: veil.withValues(alpha: 0.3)),
          ]),
        ),
      ),
    );
  }
}

/// The cover, filling the header, for the blur behind it.
class CoverBackdropImage extends StatelessWidget {
  const CoverBackdropImage({super.key, required this.url, this.headers, this.fit = BoxFit.cover});

  final String url;
  final Map<String, String>? headers;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (isLocalFilePath(url)) {
      return Image.file(File(url), fit: fit, errorBuilder: (_, __, ___) => const SizedBox.shrink());
    }
    return CachedNetworkImage(
      imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
      imageUrl: url,
      httpHeaders: headers,
      fit: fit,
      placeholder: (_, __) => const SizedBox.shrink(),
      errorWidget: (_, __, ___) => const SizedBox.shrink(),
    );
  }
}

class BookPageTabBar extends StatelessWidget {
  const BookPageTabBar({super.key, required this.tabs, required this.selected, required this.onSelect});

  final List<BookPageTab> tabs;
  final BookPageTab selected;
  final ValueChanged<BookPageTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: Row(children: [
        for (final tab in tabs)
          Expanded(
            child: Semantics(
              button: true,
              selected: tab == selected,
              child: Material(
                color: tab == selected ? cs.surfaceContainerHighest : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                child: InkWell(
                  key: ValueKey('book-tab-${tab.name}'),
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => onSelect(tab),
                  child: Center(
                    child: Text(
                      tab.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: tab == selected ? FontWeight.w700 : FontWeight.w500,
                        color: tab == selected ? cs.onSurface : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// One quiet line under the byline: age group, year, length and the average
/// rating around the web.
class BookFactsLine extends StatefulWidget {
  const BookFactsLine({
    super.key,
    this.ageGroupId,
    required this.accent,
    this.year = '',
    this.duration = 0,
    this.webRating,
    this.center = false,
  });

  final bool center;
  final Object? ageGroupId;
  final Color accent;
  final String year;
  final double duration;
  final double? webRating;

  @override
  State<BookFactsLine> createState() => _BookFactsLineState();
}

class _BookFactsLineState extends State<BookFactsLine> {
  @override
  void initState() {
    super.initState();
    TaxonomyDisplay.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
    return ListenableBuilder(
      listenable: Listenable.merge([AgeGroupMemory.groups, RatingMemory.scale]),
      builder: (context, _) => ValueListenableBuilder<TaxonomyMode>(
        valueListenable: TaxonomyDisplay.ageBadge,
        builder: (context, mode, _) {
          final RatingScale scale = RatingMemory.scale.value;
          final group = widget.ageGroupId == null ? null : AgeGroupMemory.byId(widget.ageGroupId);
          final webRating = widget.webRating;
          final ageColor = group == null
              ? null
              : ageGroupColor(widget.accent, AgeGroupMemory.slotOf(group), Theme.of(context).brightness);
          // One paragraph so it wraps like text. The no-break space keeps
          // each dot on the end of a line, never at the start of the next.
          final parts = <List<InlineSpan>>[
            if (group != null)
              [
                if (mode.showsIcon)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsets.only(right: mode.showsText ? 4 : 0),
                      child: TaxonomyIcon(icon: group.icon, size: 14, color: ageColor!),
                    ),
                  ),
                if (mode.showsText)
                  TextSpan(
                    text: group.name.replaceAll(' ', '\u00a0'),
                    style: TextStyle(fontWeight: FontWeight.w600, color: ageColor),
                  ),
              ],
            if (widget.year.isNotEmpty) [TextSpan(text: widget.year)],
            if (widget.duration > 0) [TextSpan(text: formatHm(widget.duration).replaceAll(' ', '\u00a0'))],
            if (webRating != null)
              [
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsets.only(right: 3),
                    child: Icon(SiteIcons.star, size: 13, color: ratingGold),
                  ),
                ),
                TextSpan(text: '${scale.site(webRating)}/${scale.max}'),
              ],
          ];
          if (parts.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              label: [
                if (group != null) 'Age group: ${group.name}',
                if (widget.year.isNotEmpty) widget.year,
                if (widget.duration > 0) formatHm(widget.duration),
                if (webRating != null) 'Rated ${scale.site(webRating)} out of ${scale.max} around the web',
              ].join(', '),
              excludeSemantics: true,
              child: Text.rich(
                key: const ValueKey('book-facts-line'),
                textAlign: widget.center ? TextAlign.center : TextAlign.start,
                TextSpan(style: style.copyWith(height: 1.5), children: [
                  for (var i = 0; i < parts.length; i++) ...[
                    if (i > 0) const TextSpan(text: '\u00a0\u00a0\u00b7  '),
                    ...parts[i],
                  ],
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The book's series as plain links in the accent colour.
class SeriesLinks extends StatelessWidget {
  const SeriesLinks({
    super.key,
    required this.entries,
    required this.accent,
    required this.onOpen,
    this.center = false,
  });

  final bool center;
  final List<dynamic> entries;
  final Color accent;
  final ValueChanged<Map<dynamic, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: center ? WrapAlignment.center : WrapAlignment.start,
      spacing: 14,
      runSpacing: 2,
      children: [
        for (final s in entries.whereType<Map<dynamic, dynamic>>())
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => onOpen(s),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.collections_bookmark_rounded, size: 15, color: accent),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${s['name'] as String? ?? ''}'
                    '${(s['sequence'] as String? ?? '').isNotEmpty ? ' #${s['sequence']}' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: accent),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 16, color: accent.withValues(alpha: 0.6)),
              ]),
            ),
          ),
      ],
    );
  }
}

/// The average of the ratings the book has around the web, in stars out of 5.
double? averageWebRating(Iterable<Map<String, dynamic>> badges, {num? fallback}) {
  final scores = [
    for (final b in badges)
      if (((b['rating'] as num?) ?? 0) > 0) (b['rating'] as num).toDouble(),
  ];
  if (scores.isEmpty) return fallback != null && fallback > 0 ? fallback.toDouble() : null;
  return scores.reduce((a, b) => a + b) / scores.length;
}
