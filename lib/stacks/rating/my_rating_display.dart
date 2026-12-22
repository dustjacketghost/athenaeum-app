import 'package:flutter/material.dart';

import '../site_icons.dart';
import 'cawpile.dart';
import 'personal_rating_card.dart';
import 'rate_sheet.dart';

/// "My rating: 7.75/10" on its own line above the other ratings. Before the
/// book is rated it says "Tap to rate". Tapping opens the rating sheet.
class MyRatingLine extends StatelessWidget {
  final PersonalRatingController controller;
  final CawpileController? cawpile;
  final Color? accent;
  const MyRatingLine({super.key, required this.controller, this.cawpile, this.accent});

  Widget _retry(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: TextButton.icon(
        key: const ValueKey('my-rating-retry'),
        onPressed: controller.load,
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: cs.onSurfaceVariant),
        icon: const Icon(SiteIcons.refreshCw, size: 14),
        label: const Text("My rating didn't load. Tap to retry", style: TextStyle(fontSize: 12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.failed) return _retry(context);
        if (!controller.loaded) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final stars = controller.shown;
        return Center(
          child: InkWell(
            key: const ValueKey('my-rating-line'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => openRating(context, controller, cawpile, accent: accent),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('My rating:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                const SizedBox(width: 6),
                if (stars == null) ...[
                  Icon(SiteIcons.star, size: 14, color: ratingGold),
                  const SizedBox(width: 3),
                  Text('Tap to rate', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ] else
                  Text(controller.scale.label(stars),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// The rating as a small pill for the tabbed book page's rating row: the
/// score with a gold star, or "Rate" before the book has one.
class MyRatingPill extends StatelessWidget {
  final PersonalRatingController controller;
  final CawpileController? cawpile;
  final Color? accent;
  const MyRatingPill({super.key, required this.controller, this.cawpile, this.accent});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.failed) return MyRatingLine(controller: controller);
        if (!controller.loaded) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final stars = controller.shown;
        return Semantics(
          button: true,
          label: stars == null ? 'Rate this book' : 'My rating ${controller.scale.label(stars)}',
          excludeSemantics: true,
          onTap: () => openRating(context, controller, cawpile, accent: accent),
          child: InkWell(
            key: const ValueKey('my-rating-pill'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => openRating(context, controller, cawpile, accent: accent),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(SiteIcons.star, size: 14, color: ratingGold),
                const SizedBox(width: 5),
                Text(
                  stars == null ? 'Rate' : controller.scale.label(stars),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}
