import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import 'personal_rating.dart';

/// Ratings the library covers show: the reader's scale, and ratings saved on
/// this phone since the list was fetched, so a cover updates right after
/// rating a book.
class RatingMemory {
  RatingMemory._();

  static final ValueNotifier<RatingScale> scale = ValueNotifier(RatingScale.five);
  static final ValueNotifier<Map<String, double?>> saved = ValueNotifier(const {});
  static int _session = 0;

  static void rememberScale(RatingScale value) => scale.value = value;

  /// [stars] null means the rating was cleared.
  static void remember(String bookId, double? stars) {
    saved.value = {...saved.value, bookId: stars};
  }

  /// Loads the reader's scale, trying again a few times while the server
  /// can't be reached. A newer call ends an older one.
  static Future<void> loadScale(
    ApiService? Function() api, {
    Duration firstPause = const Duration(seconds: 20),
    int tries = 5,
  }) async {
    final session = ++_session;
    var pause = firstPause;
    for (var i = 0; i < tries; i++) {
      final service = api();
      if (service is BookOrbitApiService) {
        final value = await service.stacksRatingScaleOrNull();
        if (session != _session) return;
        if (value != null) {
          rememberScale(RatingScale.of(value));
          return;
        }
      }
      await Future<void>.delayed(pause);
      if (session != _session) return;
      pause *= 2;
    }
  }

  @visibleForTesting
  static void reset() {
    _session++;
    scale.value = RatingScale.five;
    saved.value = const {};
  }
}

/// The personal rating a library cover should show, in stars out of 5, or
/// null when the book is unrated.
double? coverRating(Map<String, dynamic> item) {
  if (item['bookOrbit'] is! Map) return null;
  final id = item['id'];
  final memory = RatingMemory.saved.value;
  if (id is String && memory.containsKey(id)) return memory[id];
  final value = (item['bookOrbit'] as Map)['rating'];
  return value is num && value > 0 ? value.toDouble() : null;
}

/// The website's star color for a rating, by whole stars.
Color coverRatingColor(double stars) {
  final r = stars.round();
  if (r <= 1) return const Color(0xFFDC2626);
  if (r == 2) return const Color(0xFFEA580C);
  if (r == 3) return const Color(0xFFCA8A04);
  if (r == 4) return const Color(0xFF65A30D);
  return const Color(0xFF059669);
}

/// How far up the pill sits so it clears the cover's Finished / Saved banner.
double coverRatingBottom({required bool isFinished, required bool isDownloaded}) {
  final rows = (isFinished ? 1 : 0) + (isDownloaded ? 1 : 0);
  if (rows == 0) return 6;
  return 10 + rows * 13 + (rows - 1) * 2 + 4;
}

/// The website's cover rating: a dark pill with a colored star and the
/// rating on the reader's scale, for the bottom left of a library cover.
class CoverRatingPill extends StatelessWidget {
  final Map<String, dynamic> item;

  const CoverRatingPill({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([RatingMemory.saved, RatingMemory.scale]),
      builder: (context, _) {
        final stars = coverRating(item);
        if (stars == null) return const SizedBox.shrink();
        final scale = RatingMemory.scale.value;
        final label = scale.label(stars);
        final color = coverRatingColor(stars);
        return Semantics(
          label: 'My rating: $label',
          excludeSemantics: true,
          child: Container(
            key: const ValueKey('cover-rating-pill'),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.star_rounded, size: 12, color: color),
              const SizedBox(width: 2),
              Text(
                formatPoints(scale.shown(stars)),
                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700, height: 1),
              ),
            ]),
          ),
        );
      },
    );
  }
}
