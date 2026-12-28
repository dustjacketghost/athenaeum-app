import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/library_provider.dart';
import '../../services/bookorbit_media_proxy.dart';
import '../../widgets/stats_tints.dart';
import '../status/reading_status.dart';
import 'timeline_models.dart';
import 'timeline_time.dart';

const tabular = [FontFeature.tabularFigures()];

/// A book's cover in the shape of the edition that was read or heard.
class TimelineCover extends StatelessWidget {
  final TimelineBook? book;
  final bool listening;
  final double height;

  /// Set to fill a box of another shape.
  final double? width;
  final double radius;
  const TimelineCover({
    super.key,
    required this.book,
    required this.listening,
    required this.height,
    this.width,
    this.radius = 5,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final book = this.book;
    final headers = context.read<LibraryProvider>().mediaHeaders;
    final blank = ColoredBox(
      color: cs.surfaceContainerHighest,
      child: Center(
        child: Icon(
          listening ? Icons.headphones_rounded : Icons.menu_book_rounded,
          size: height * 0.36,
          color: cs.onSurfaceVariant.withValues(alpha: 0.4),
        ),
      ),
    );
    final version = book?.coverVersion;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width ?? (listening ? height : height * 2 / 3),
        height: height,
        child: book == null || !book.hasCover
            ? blank
            : CachedNetworkImage(
                imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                imageUrl: BookOrbitMediaProxy.instance.urlFor(
                  '/api/v1/books/${book.id}/thumbnail?medium=${listening ? 'audio' : 'ebook'}'
                  '${version == null ? '' : '&t=${Uri.encodeQueryComponent(version)}'}',
                ),
                httpHeaders: headers,
                fit: BoxFit.cover,
                placeholder: (_, _) => blank,
                errorWidget: (_, _, _) => blank,
              ),
      ),
    );
  }
}

/// How long, with headphones or a book for how it was spent.
class TimelineKindTime extends StatelessWidget {
  final bool listening;
  final double seconds;
  const TimelineKindTime({super.key, required this.listening, required this.seconds});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          listening ? Icons.headphones_rounded : Icons.menu_book_rounded,
          size: 14,
          color: timelineMediumColor(cs, listening: listening),
          semanticLabel: listening ? 'Listened' : 'Read',
        ),
        const SizedBox(width: 4),
        Text(
          timelineLength(seconds),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFeatures: tabular),
        ),
      ],
    );
  }
}

Color timelineMediumColor(ColorScheme cs, {required bool listening}) =>
    StatsTints(cs).of(listening ? StatTint.listening : StatTint.reading) ?? cs.onSurface;

IconData timelineMilestoneIcon(TimelineMilestoneKind kind) => switch (kind) {
  TimelineMilestoneKind.started => Icons.play_arrow_outlined,
  TimelineMilestoneKind.completed => LucideIcons.bookOpenCheck,
  TimelineMilestoneKind.skimmed => LucideIcons.eye,
  TimelineMilestoneKind.abandoned => LucideIcons.bookMinus,
};

Color timelineMilestoneColor(BuildContext context, TimelineMilestoneKind kind) {
  final cs = Theme.of(context).colorScheme;
  return switch (kind) {
    TimelineMilestoneKind.started => cs.primary,
    TimelineMilestoneKind.completed => StatsTints(cs).of(StatTint.finished) ?? cs.onSurface,
    TimelineMilestoneKind.skimmed => readStatusInk(context, 'skimmed'),
    TimelineMilestoneKind.abandoned => readStatusInk(context, 'abandoned'),
  };
}

class TimelineMilestoneChip extends StatelessWidget {
  final TimelineMilestone milestone;
  const TimelineMilestoneChip(this.milestone, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = timelineMilestoneColor(context, milestone.kind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(timelineMilestoneIcon(milestone.kind), size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              milestone.verb,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// One sitting: when, a dot on the day's line, the cover, how far, how long.
class TimelineSittingRow extends StatelessWidget {
  final TimelineSitting sitting;
  final TimelineBook? book;
  final TimelineClock clock;
  final bool first;
  final bool last;
  final VoidCallback onTap;
  const TimelineSittingRow({
    super.key,
    required this.sitting,
    required this.book,
    required this.clock,
    required this.first,
    required this.last,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final at = clock.parts(sitting.startedAt);
    final progress = timelineProgress(sitting.progressFrom, sitting.progressTo);
    final milestone = sitting.milestone;
    final line = SizedBox(width: 1.5, child: ColoredBox(color: cs.outlineVariant));
    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          // The line down the day, broken above the first sitting and below the last.
          PositionedDirectional(
            start: 12 + 38 + 12.25,
            top: 0,
            bottom: 0,
            child: Column(
              children: [
                Expanded(child: first ? const SizedBox() : line),
                Expanded(child: last ? const SizedBox() : line),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 14, 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 38,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            at.time,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFeatures: tabular),
                          ),
                          if (at.half.isNotEmpty)
                            Text(at.half, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 26,
                    child: Center(
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: timelineMediumColor(cs, listening: sitting.listening),
                          shape: BoxShape.circle,
                          border: Border.all(color: cs.surfaceContainerLow, width: 2),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Center(
                      child: TimelineCover(
                        book: book,
                        listening: sitting.listening,
                        height: sitting.listening ? 44 : 50,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book?.title ?? 'Untitled',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        if (progress.isNotEmpty || milestone != null) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              if (progress.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    progress,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontFeatures: tabular),
                                  ),
                                ),
                              if (progress.isNotEmpty && milestone != null) const SizedBox(width: 7),
                              if (milestone != null) Flexible(child: TimelineMilestoneChip(milestone)),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TimelineKindTime(listening: sitting.listening, seconds: sitting.seconds),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The card a day's sittings sit on, as on Stats.
class TimelineCard extends StatelessWidget {
  final Widget child;
  const TimelineCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.onSurface.withValues(alpha: 0.06)),
      ),
      child: child,
    );
  }
}
