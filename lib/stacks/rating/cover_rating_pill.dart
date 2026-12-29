import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../status/reading_status.dart';
import 'cawpile.dart';
import 'personal_rating.dart';

/// A rating or CAWPILE score saved on this phone, until the server's lists
/// catch up.
class _Saved {
  final double? value;
  final DateTime at;
  bool confirmed = false;
  _Saved(this.value, this.at);
}

/// Ratings the library covers show: the reader's scale, whether they rate
/// with CAWPILE, and what was saved on this phone since the list was fetched,
/// so a cover updates right after rating a book. Saved ratings are kept per
/// account, and give way once a list shows the same rating (so later website
/// changes show) or after [savedFor].
class RatingMemory {
  RatingMemory._();

  static const savedFor = Duration(minutes: 15);
  static final ValueNotifier<RatingScale> scale = ValueNotifier(RatingScale.five);
  static final ValueNotifier<int> saved = ValueNotifier(0);
  static final ValueNotifier<bool> cawpile = ValueNotifier(false);
  static final Map<String, _Saved> _stars = {};
  static final Map<String, _Saved> _scores = {};
  static int _session = 0;
  static String Function() accountSource = () => ReadStatusMemory.accountKey();
  static DateTime Function() clock = DateTime.now;

  static void rememberScale(RatingScale value) => scale.value = value;
  static void rememberCawpile(bool on) => cawpile.value = on;

  /// [stars] null means the rating was cleared. [account] is the account the
  /// save was made in, taken when it started.
  static void remember(String bookId, double? stars, {String? account}) => _remember(_stars, bookId, stars, account);

  /// Like [remember], for a CAWPILE score. Null means the scores were removed.
  static void rememberScore(String bookId, double? score, {String? account}) =>
      _remember(_scores, bookId, score, account);

  static void _remember(Map<String, _Saved> kept, String bookId, double? value, String? account) {
    kept['${account ?? accountSource()}|$bookId'] = _Saved(value, clock());
    saved.value++;
  }

  /// The rating to show for [bookId], given the one its list came with.
  static double? shown(String bookId, double? listed) => _shown(_stars, bookId, listed);

  /// The CAWPILE score to show for [bookId], given the one its list came with.
  static double? shownScore(String bookId, double? listed) => _shown(_scores, bookId, listed);

  static double? _shown(Map<String, _Saved> kept, String bookId, double? listed) {
    final entry = kept['${accountSource()}|$bookId'];
    if (entry == null || entry.confirmed) return listed;
    if (entry.value == listed || clock().difference(entry.at) > savedFor) {
      entry.confirmed = true;
      return listed;
    }
    return entry.value;
  }

  /// Loads the reader's scale and CAWPILE switch, trying again a few times while the server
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
        final value = await service.stacksRatingSettingsOrNull();
        if (session != _session) return;
        if (value != null) {
          rememberScale(RatingScale.of(value.scale));
          rememberCawpile(value.cawpile);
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
    cawpile.value = false;
    _stars.clear();
    _scores.clear();
    saved.value = 0;
    accountSource = () => 'test';
    clock = DateTime.now;
  }
}

/// The personal rating a library cover should show, in stars out of 5, or
/// null when the book is unrated.
double? coverRating(Map<String, dynamic> item) {
  if (item['bookOrbit'] is! Map) return null;
  final value = (item['bookOrbit'] as Map)['rating'];
  final listed = value is num && value > 0 ? value.toDouble() : null;
  final id = item['id'];
  return id is String ? RatingMemory.shown(id, listed) : listed;
}

/// The CAWPILE score a library cover should show instead of its stars, or
/// null when the book has none or the reader doesn't rate with CAWPILE.
double? coverCawpileScore(Map<String, dynamic> item) {
  if (!RatingMemory.cawpile.value || item['bookOrbit'] is! Map) return null;
  final value = (item['bookOrbit'] as Map)['cawpileScore'];
  final listed = value is num ? value.toDouble() : null;
  final id = item['id'];
  return id is String ? RatingMemory.shownScore(id, listed) : listed;
}

/// Whether [item] still belongs under the Rated filter ([rated] true) or the
/// Not rated filter (false), counting ratings saved since the list loaded.
bool matchesRatedFilter(Map<String, dynamic> item, {required bool rated}) => (coverRating(item) != null) == rated;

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

/// The website's cover rating: a dark pill with a colored star and the exact
/// CAWPILE score, or else the rating on the reader's scale, for the bottom
/// left of a library cover.
class CoverRatingPill extends StatelessWidget {
  final Map<String, dynamic> item;

  const CoverRatingPill({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([RatingMemory.saved, RatingMemory.scale, RatingMemory.cawpile]),
      builder: (context, _) {
        final score = coverCawpileScore(item);
        final stars = score == null ? coverRating(item) : cawpileStars(score);
        if (stars == null) return const SizedBox.shrink();
        final scale = RatingMemory.scale.value;
        final number = score == null ? formatPoints(scale.shown(stars)) : formatCawpileScore(score);
        final label = score == null ? scale.label(stars) : '$number/10';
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
                number,
                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700, height: 1),
              ),
            ]),
          ),
        );
      },
    );
  }
}
