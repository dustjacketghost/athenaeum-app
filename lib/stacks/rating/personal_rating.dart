import '../../services/api_service.dart';
import 'cover_rating_pill.dart';

/// Personal ratings as the fork stores them: stars out of 5 in eighth-star
/// steps. The five-star scale shows quarter stars; the ten-point scale shows
/// quarter points (one point is half a star).
class RatingScale {
  final bool ten;
  const RatingScale(this.ten);

  static const five = RatingScale(false);
  static const tenPoint = RatingScale(true);

  factory RatingScale.of(String value) => value == 'ten' ? tenPoint : five;

  /// How many icons the row shows.
  int get icons => ten ? 10 : 5;

  /// Stars one icon is worth.
  double get unit => ten ? 0.5 : 1;

  /// Stars one quarter-icon step is worth.
  double get step => unit / 4;

  int get max => ten ? 10 : 5;

  /// The number the reader sees for a stored rating.
  double shown(double stars) => stars / unit;

  /// Snaps [stars] to a step the server accepts, from one step to 5 stars.
  double snap(double stars) {
    final steps = (stars / step).round();
    return (steps.clamp(1, (5 / step).round()) * step).toDouble();
  }

  /// The rating for a touch at [fraction] (0 to 1) along the icon row,
  /// rounded up to the next quarter of an icon.
  double atFraction(double fraction) {
    final quarters = (fraction.clamp(0.0, 1.0) * icons * 4).ceil();
    return snap(quarters * step);
  }

  /// How full icon [index] (from 0) is, from 0 to 1.
  double fillOf(int index, double? stars) {
    if (stars == null) return 0;
    return (shown(stars) - index).clamp(0.0, 1.0).toDouble();
  }

  String label(double? stars) {
    if (stars == null) return 'Not rated';
    return '${formatPoints(shown(stars))}/$max';
  }

  /// A rating from around the web, which sites give out of 5, as the number
  /// this scale shows, so it compares with your own.
  String site(double stars) => shown(stars).toStringAsFixed(1);

  /// Like [site], without the decimal on a whole number.
  String siteShort(double stars) {
    final value = shown(stars);
    return value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  }
}

/// A typed 10-point rating as stored stars, or null when it is not 1 to 10
/// in steps of 0.5 (the website's rule, so both take the same numbers).
double? parseTenPointRating(String text) {
  final normalized = text.trim().replaceFirst(',', '.');
  if (!RegExp(r'^\d{1,2}(\.\d+)?$').hasMatch(normalized)) return null;
  final value = double.parse(normalized);
  if (value < 1 || value > 10) return null;
  if ((value * 2).roundToDouble() != value * 2) return null;
  return value / 2;
}

String formatPoints(double value) {
  final s = value.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// The server calls a rating makes, so the card can be tried with made-up answers.
abstract class RatingClient {
  Future<double?> rating(int bookId);
  Future<String> scale();
  Future<void> save(int bookId, double? stars);
}

class BookOrbitRatingClient implements RatingClient {
  final BookOrbitApiService api;
  const BookOrbitRatingClient(this.api);

  @override
  Future<double?> rating(int bookId) => api.stacksPersonalRating(bookId);
  /// The server's scale, or the one already known when it can't be reached,
  /// so a failed check never switches every cover to the 5-star scale.
  @override
  Future<String> scale() async =>
      await api.stacksRatingScaleOrNull() ?? (RatingMemory.scale.value.ten ? 'ten' : 'five');
  @override
  Future<void> save(int bookId, double? stars) => api.stacksSetPersonalRating(bookId, stars);
}
