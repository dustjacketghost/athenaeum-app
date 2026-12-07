import 'package:flutter/material.dart';

import 'personal_rating.dart';
import 'personal_rating_card.dart';

/// "My rating" as a small box in the row of Goodreads, Amazon and other
/// ratings. Unrated books show a "Rate" box. Tapping opens the rating sheet.
class MyRatingChip extends StatelessWidget {
  final PersonalRatingController controller;
  const MyRatingChip({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.loaded) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final stars = controller.shown;
        final scale = controller.scale;
        return Tooltip(
          message: stars == null ? 'Rate this book' : 'My rating ${scale.label(stars)}',
          child: Material(
            color: ratingGold.withValues(alpha: 0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: BorderSide(color: ratingGold.withValues(alpha: 0.55)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('my-rating-chip'),
              onTap: () => showPersonalRatingSheet(context, controller),
              child: SizedBox(
                height: 24,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Icon(
                        stars == null ? Icons.star_outline_rounded : Icons.star_rounded,
                        size: 15,
                        color: ratingGold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cs.surface.withValues(alpha: 0.5),
                        border: Border(left: BorderSide(color: ratingGold.withValues(alpha: 0.3))),
                      ),
                      child: Text(
                        stars == null ? 'Rate' : formatPoints(scale.shown(stars)),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: stars == null ? cs.onSurfaceVariant : cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "My rating:" on its own line above the other ratings, with small stars
/// and the number. Tapping opens the rating sheet.
class MyRatingLine extends StatelessWidget {
  final PersonalRatingController controller;
  const MyRatingLine({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.loaded) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final stars = controller.shown;
        final scale = controller.scale;
        final size = scale.ten ? 13.0 : 16.0;
        return Center(
          child: InkWell(
            key: const ValueKey('my-rating-line'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => showPersonalRatingSheet(context, controller),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'My rating:',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(width: 8),
                    if (stars == null)
                      Text('Tap to rate', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))
                    else ...[
                      for (var i = 0; i < scale.icons; i++)
                        RatingStar(size: size, fill: scale.fillOf(i, stars), on: ratingGold, off: cs.outlineVariant),
                      const SizedBox(width: 8),
                      Text(
                        scale.label(stars),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
