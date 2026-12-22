import 'package:flutter/material.dart';

import '../../widgets/action_pill.dart';

import '../rating/cawpile.dart';
import '../rating/cawpile_widgets.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../rating/my_rating_display.dart';
import '../rating/personal_rating_card.dart';
import '../site_icons.dart';
import 'tabbed_book_page.dart';

/// The phone's poster book page (Hads' pick, 2026-12-21): the big cover
/// centred over a blurred copy of itself, the title and byline under it, one
/// ratings strip, Play over a joined toolbar, the series recap, then
/// Overview, Chapters and Details tabs. The book sheet builds every piece;
/// this only lays them out.
class PosterBookPage extends StatefulWidget {
  const PosterBookPage({
    super.key,
    this.controller,
    required this.bottomPadding,
    required this.top,
    this.backdrop,
    required this.cover,
    required this.heading,
    this.ratings,
    required this.actions,
    required this.recap,
    required this.overview,
    required this.chapters,
    required this.details,
    required this.accent,
  });

  final ScrollController? controller;
  final double bottomPadding;
  final Color accent;

  /// The sheet's handle.
  final List<Widget> top;

  /// The cover picture, blurred behind the top of the page.
  final Widget? backdrop;
  final List<Widget> cover;

  /// Title, authors, narrators, the facts line and series, centred.
  final List<Widget> heading;
  final Widget? ratings;
  final List<Widget> actions;

  /// The series recap, between the buttons and the tabs.
  final List<Widget> recap;
  final List<Widget> overview;
  final List<Widget> chapters;
  final List<Widget> details;

  @override
  State<PosterBookPage> createState() => _PosterBookPageState();
}

class _PosterBookPageState extends State<PosterBookPage> {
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
    final backdrop = widget.backdrop;
    final ratings = widget.ratings;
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
              ...widget.cover,
              ...widget.heading,
              const SizedBox(height: 16),
            ]),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (ratings != null) ...[ratings, const SizedBox(height: 20)],
            ...widget.actions,
            ...widget.recap,
            const SizedBox(height: 20),
            BookPageLineTabs(tabs: tabs, selected: tab, onSelect: _select, accent: widget.accent),
            // The tabs not shown stay alive, so a story guide still being
            // built on Overview finishes while another tab is open.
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

/// Tabs as words with a short accent line under the one that's open.
class BookPageLineTabs extends StatelessWidget {
  const BookPageLineTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.accent,
  });

  final List<BookPageTab> tabs;
  final Color accent;
  final BookPageTab selected;
  final ValueChanged<BookPageTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)))),
      child: Row(children: [
        for (final tab in tabs)
          Expanded(
            child: Semantics(
              button: true,
              selected: tab == selected,
              child: InkWell(
                key: ValueKey('book-tab-${tab.name}'),
                onTap: () => onSelect(tab),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Text(
                      tab.label,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: tab == selected ? FontWeight.w700 : FontWeight.w500,
                        color: tab == selected ? accent : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Container(
                    height: 3,
                    width: 44,
                    decoration: BoxDecoration(
                      color: tab == selected ? accent : Colors.transparent,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// One bar of buttons joined edge to edge, each an icon over a short name,
/// always with rounded corners whatever the Player Cards button shape.
class BookToolbar extends StatelessWidget {
  const BookToolbar({super.key, required this.items});

  final List<ActionPillData> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final line = cs.onSurface.withValues(alpha: 0.1);
    return Container(
      key: const ValueKey('book-toolbar'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.14)),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) VerticalDivider(width: 1, thickness: 1, color: line),
            Expanded(child: _ToolbarCell(data: items[i])),
          ],
        ]),
      ),
    );
  }
}

class _ToolbarCell extends StatelessWidget {
  const _ToolbarCell({required this.data});

  final ActionPillData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = data.tint;
    final ink = !data.enabled && !data.busy
        ? cs.onSurface.withValues(alpha: 0.3)
        : tint ?? cs.onSurface.withValues(alpha: 0.85);
    final fill = data.fill;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('book-toolbar-${data.id ?? data.label}'),
        onTap: data.enabled ? data.onTap : null,
        onLongPress: data.onLongPress,
        child: Stack(alignment: Alignment.center, children: [
          if (fill != null && fill > 0)
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: fill.clamp(0.0, 1.0),
                child: ColoredBox(color: (tint ?? cs.onSurface).withValues(alpha: 0.14)),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 9, 4, 8),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(
                  height: 20,
                  child: data.busy
                      ? Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: ink),
                          ),
                        )
                      : Icon(data.icon, size: 20, color: ink),
                ),
                const SizedBox(height: 4),
                Text(
                  data.label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.15,
                    fontWeight: FontWeight.w500,
                    color: tint ?? (data.enabled ? cs.onSurfaceVariant : ink),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The book's ratings in one strip: the average around the web beside your
/// own. Tapping the web side opens each site's rating. Your side is your
/// CAWPILE score once you have one, and tapping it shows the seven scores.
class BookRatingsStrip extends StatefulWidget {
  const BookRatingsStrip({
    super.key,
    this.webRating,
    this.siteCount = 0,
    this.sites,
    this.rating,
    this.cawpile,
    required this.accent,
  });

  final Color accent;
  final double? webRating;

  /// How many sites rated the book.
  final int siteCount;

  /// Each site's rating, shown when the web side is opened.
  final Widget? sites;
  final PersonalRatingController? rating;
  final CawpileController? cawpile;

  @override
  State<BookRatingsStrip> createState() => _BookRatingsStripState();
}

class _BookRatingsStripState extends State<BookRatingsStrip> {
  bool _webOpen = false;
  bool _cawpileOpen = false;

  void _toggleWeb() => setState(() => _webOpen = !_webOpen);
  void _toggleCawpile() => setState(() => _cawpileOpen = !_cawpileOpen);

  @override
  Widget build(BuildContext context) {
    final rating = widget.rating;
    final cawpile = widget.cawpile;
    return ListenableBuilder(
      listenable: Listenable.merge([?rating, ?cawpile, RatingMemory.scale]),
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final line = cs.onSurface.withValues(alpha: 0.1);
        final web = _webCell(cs);
        final failed = rating != null && rating.failed;
        final mine = rating == null || !rating.loaded || failed ? null : _myCell(cs, rating, cawpile);
        if (web == null) {
          if (failed) return MyRatingLine(controller: rating);
          if (mine == null) return const SizedBox.shrink();
        }
        final scored = _scored(cawpile);
        return Container(
          key: const ValueKey('book-ratings-strip'),
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
          ),
          child: Column(children: [
            IntrinsicHeight(
              child: Row(children: [
                if (web != null) Expanded(child: web),
                if (web != null && mine != null) VerticalDivider(width: 1, thickness: 1, color: line),
                if (mine != null) Expanded(child: mine),
              ]),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.topCenter,
              child: Column(children: [
                if (_webOpen && widget.sites != null) ...[
                  const SizedBox(height: 10),
                  Divider(height: 1, color: line),
                  const SizedBox(height: 12),
                  KeyedSubtree(key: const ValueKey('book-ratings-sites'), child: widget.sites!),
                  const SizedBox(height: 2),
                ],
                if (failed) ...[
                  const SizedBox(height: 6),
                  MyRatingLine(controller: rating),
                ],
                if (_cawpileOpen && scored != null) ...[
                  const SizedBox(height: 10),
                  Divider(height: 1, color: line),
                  const SizedBox(height: 12),
                  _CawpileScores(controller: cawpile!, rating: scored, accent: widget.accent),
                ],
              ]),
            ),
          ]),
        );
      },
    );
  }

  CawpileRating? _scored(CawpileController? cawpile) =>
      cawpile != null && cawpile.loaded && cawpile.enabled ? cawpile.saved : null;

  Widget? _webCell(ColorScheme cs) {
    final web = widget.webRating;
    if (web == null) return null;
    final opens = widget.sites != null;
    final sites = widget.siteCount;
    final scale = RatingMemory.scale.value;
    final score = scale.site(web);
    return _Cell(
      key: const ValueKey('book-ratings-web'),
      semantics: 'Rated $score out of ${scale.max} around the web'
          '${sites > 0 ? ' by $sites ${sites == 1 ? 'site' : 'sites'}' : ''}',
      expanded: opens ? _webOpen : null,
      onTap: opens ? _toggleWeb : null,
      value: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic, children: [
        const Icon(SiteIcons.star, size: 18, color: ratingGold),
        const SizedBox(width: 5),
        _number(cs, score),
        Text('/${scale.max}', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
      ]),
      label: sites > 0 ? 'WEB \u00b7 $sites ${sites == 1 ? 'SITE' : 'SITES'}' : 'WEB',
    );
  }

  Widget _myCell(ColorScheme cs, PersonalRatingController rating, CawpileController? cawpile) {
    final accent = widget.accent;
    final scored = _scored(cawpile);
    if (scored != null) {
      final score = formatCawpileScore(scored.score);
      return _Cell(
        key: const ValueKey('book-ratings-mine'),
        semantics: 'My CAWPILE score $score out of 10'
            '${cawpile!.changedByHand ? ', stars changed by hand' : ''}',
        expanded: _cawpileOpen,
        onTap: _toggleCawpile,
        dot: cawpile.changedByHand,
        value: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic, children: [
          Icon(SiteIcons.star, size: 18, color: accent),
          const SizedBox(width: 5),
          _number(cs, score),
          Text('/10', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        ]),
        label: 'YOURS \u00b7 CAWPILE',
      );
    }
    final stars = rating.shown;
    void rate() => showRateSheet(context, rating, cawpile, accent: accent);
    if (stars == null) {
      return _Cell(
        key: const ValueKey('book-ratings-mine'),
        semantics: 'Rate this book',
        onTap: rate,
        value: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(SiteIcons.star, size: 18, color: cs.onSurfaceVariant),
          const SizedBox(width: 5),
          Text('Rate', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: cs.onSurface)),
        ]),
        label: 'YOURS',
      );
    }
    final points = rating.scale.label(stars).split('/');
    return _Cell(
      key: const ValueKey('book-ratings-mine'),
      semantics: 'My rating ${rating.scale.label(stars)}',
      onTap: rate,
      value: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic, children: [
        Icon(SiteIcons.star, size: 18, color: accent),
        const SizedBox(width: 5),
        _number(cs, points.first),
        if (points.length > 1) Text('/${points.last}', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
      ]),
      label: 'YOURS',
    );
  }

  Widget _number(ColorScheme cs, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: cs.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
}

class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.value,
    required this.label,
    required this.semantics,
    this.onTap,
    this.expanded,
    this.dot = false,
  });

  final Widget value;
  final String label;
  final String semantics;
  final VoidCallback? onTap;

  /// Open or folded, for a side that unfolds; null for one that doesn't.
  final bool? expanded;

  /// The stars were changed by hand after scoring.
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final expanded = this.expanded;
    return Semantics(
      button: onTap != null,
      expanded: expanded,
      label: semantics,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 34,
              child: Center(
                child: Stack(clipBehavior: Clip.none, children: [
                  value,
                  if (dot)
                    Positioned(
                      right: -10,
                      top: 2,
                      child: Container(
                        key: const ValueKey('cawpile-hand-dot'),
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (expanded != null) ...[
                const SizedBox(width: 2),
                Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 15, color: cs.onSurfaceVariant),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

/// The seven CAWPILE scores under their icons, with Edit CAWPILE.
class _CawpileScores extends StatelessWidget {
  const _CawpileScores({required this.controller, required this.rating, required this.accent});

  final CawpileController controller;
  final CawpileRating rating;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(key: const ValueKey('book-ratings-cawpile'), children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        for (final slot in cawpileSlots)
          Tooltip(
            message: cawpileSlotNames[rating.variant]?[slot] ?? '',
            child: Column(children: [
              CawpileSlotIcon(slot: slot, value: rating.scores[slot], color: accent, size: 34),
              const SizedBox(height: 4),
              Text(
                '${rating.scores[slot]}',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface),
              ),
            ]),
          ),
      ]),
      if (!controller.locked)
        Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
          TextButton.icon(
            key: const ValueKey('cawpile-edit'),
            onPressed: () => showCawpileSheet(context, controller, color: accent),
            style: TextButton.styleFrom(foregroundColor: accent, visualDensity: VisualDensity.compact),
            icon: const Icon(SiteIcons.penLine, size: 14),
            label: const Text('Edit CAWPILE', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          // Stars changed by hand since scoring: set them back from the scores.
          if (controller.changedByHand)
            TextButton.icon(
              key: const ValueKey('cawpile-match'),
              onPressed: controller.busy != null ? null : controller.match,
              style: TextButton.styleFrom(foregroundColor: accent, visualDensity: VisualDensity.compact),
              icon: const Icon(SiteIcons.refreshCw, size: 14),
              label: const Text('Match stars', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
        ]),
    ]);
  }
}

/// Stars, with the way into CAWPILE under them while it's switched on.
Future<void> showRateSheet(BuildContext context, PersonalRatingController rating, CawpileController? cawpile,
    {required Color accent}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 12, 16 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PersonalRatingEditor(controller: rating, autofocus: true),
          // CAWPILE may still be loading when the sheet opens.
          if (cawpile != null)
            ListenableBuilder(
              listenable: cawpile,
              builder: (_, __) => !cawpile.loaded || !cawpile.enabled || cawpile.locked
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Center(
                        child: CawpileEmptyChip(
                          color: accent,
                          label: 'Rate with CAWPILE',
                          onTap: () {
                            Navigator.pop(sheet);
                            showCawpileSheet(context, cawpile, color: accent);
                          },
                        ),
                      ),
                    ),
            ),
        ]),
      ),
    ),
  );
}
