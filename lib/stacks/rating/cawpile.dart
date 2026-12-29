import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';
import 'cover_rating_pill.dart';
import 'personal_rating.dart';
import 'personal_rating_card.dart';

/// CAWPILE as the website has it: seven scores from 1 to 10, averaged to one
/// decimal and halved into 0.5 to 5 stars.
const cawpileSlots = ['c', 'a', 'w', 'p', 'i', 'l', 'e'];
const cawpileVariants = ['fiction', 'nonfiction'];

/// The website's English names for each kind of book.
const cawpileSlotNames = <String, Map<String, String>>{
  'fiction': {
    'c': 'Characters',
    'a': 'Atmosphere',
    'w': 'Writing',
    'p': 'Plot',
    'i': 'Intrigue',
    'l': 'Logic',
    'e': 'Enjoyment',
  },
  'nonfiction': {
    'c': 'Credibility',
    'a': 'Authenticity',
    'w': 'Writing',
    'p': 'Personal impact',
    'i': 'Intrigue',
    'l': 'Logic',
    'e': 'Enjoyment',
  },
};

/// The website's longer explanation for each category: what it means and how to score it.
const cawpileSlotInfo = <String, Map<String, (String, String)>>{
  'fiction': {
    'c': (
      'How well the people in the story are written: whether they feel believable, grow over the book, and make you care what happens to them.',
      'Score low if they felt flat or hard to tell apart. Score high if they felt like real people you will remember. You do not have to like them, only believe them.',
    ),
    'a': (
      'The mood and sense of place: the world, the setting and the feeling the book leaves you with.',
      'Score low if the setting felt like a blank stage. Score high if you could picture it and felt the mood the author was going for.',
    ),
    'w': (
      'The author\'s style: the sentences, the dialogue and how the words read on the page.',
      'Score low if the prose got in the way or felt clumsy. Score high if the writing itself was a pleasure and suited the story, whether plain or poetic.',
    ),
    'p': (
      'What happens and how it is put together: the structure, the pacing, the twists and the ending.',
      'Score low if it dragged, wandered or fell apart. Score high if events built well and the ending paid off.',
    ),
    'i': (
      'How strongly the book pulled you along: the urge to keep turning pages.',
      'Score low if you had to push yourself to pick it up. Score high if you could not put it down.',
    ),
    'l': (
      'Whether the story makes sense on its own terms: the world\'s rules, any magic or technology, and why people act the way they do.',
      'Score low for plot holes or choices that made no sense. Score high if everything held together, even the fantastical parts.',
    ),
    'e': (
      'Your overall gut feeling about the book, separate from how well made it is.',
      'Set the other scores aside. Score low if you did not enjoy your time with it. Score high if you loved it, flaws and all.',
    ),
  },
  'nonfiction': {
    'c': (
      'How far you can trust the book: its research, its sources and the author\'s knowledge of the subject.',
      'Score low if claims went unsupported or felt shaky. Score high if it was well researched and backed up what it said.',
    ),
    'a': (
      'Whether the author brings something genuine and their own: a fresh angle, an honest voice or real experience.',
      'Score low if it felt like a rehash of things you have read before. Score high if it offered a view only this author could.',
    ),
    'w': (
      'How clearly and engagingly the author explains things.',
      'Score low if it was dry, confusing or padded out. Score high if it was clear, well paced and a pleasure to read.',
    ),
    'p': (
      'How much the book affected you: what you learned, or how it changed your thinking or habits.',
      'Score low if it left no mark. Score high if you will keep thinking about it or acting on it.',
    ),
    'i': (
      'How well the book held your interest from start to finish.',
      'Score low if you had to push yourself to pick it up. Score high if you could not put it down.',
    ),
    'l': (
      'How well the argument is built: whether it is organised, reasoned and easy to follow.',
      'Score low if it jumped around or the conclusions did not follow. Score high if each point built clearly on the last.',
    ),
    'e': (
      'Your overall gut feeling about the book, separate from how useful or well made it is.',
      'Set the other scores aside. Score low if you did not enjoy your time with it. Score high if you loved it, flaws and all.',
    ),
  },
};

const cawpileScaleGuide = '1 to 3: poor. 4 to 6: okay. 7 to 8: good. 9 to 10: outstanding.';

String cawpileVariantLabel(String variant) => variant == 'nonfiction' ? 'Non-fiction' : 'Fiction';

/// The mean of the seven scores, rounded to one decimal.
double cawpileScore(Map<String, int> scores) {
  var sum = 0;
  for (final slot in cawpileSlots) {
    sum += scores[slot]!;
  }
  return (sum * 10 / cawpileSlots.length).round() / 10;
}

/// The stars a score gives, from 0.5 to 5: the score rounded to a whole number,
/// then halved. The same rule as the website's `cawpileStars`, which the server
/// saves by; when the two differ, a fresh rating looks changed by hand.
double cawpileStars(double score) => ((score * 10).round().clamp(10, 100) + 5) ~/ 10 / 2;

/// One decimal, and a plain `10` for a perfect ten.
String formatCawpileScore(double score) => score >= 10 ? '10' : score.toStringAsFixed(1);

class CawpileRating {
  final String variant;
  final Map<String, int> scores;
  final double score;
  const CawpileRating({required this.variant, required this.scores, required this.score});

  /// The book's `cawpile`, or null when it has none or is not complete.
  static CawpileRating? fromJson(Object? json) {
    if (json is! Map) return null;
    final variant = json['variant'];
    final raw = json['scores'];
    if (variant is! String || !cawpileVariants.contains(variant) || raw is! Map) return null;
    final scores = <String, int>{};
    for (final slot in cawpileSlots) {
      final v = raw[slot];
      if (v is! num || v < 1 || v > 10) return null;
      scores[slot] = v.round();
    }
    final score = json['score'];
    return CawpileRating(
      variant: variant,
      scores: scores,
      score: score is num ? score.toDouble() : cawpileScore(scores),
    );
  }

  double get stars => cawpileStars(score);

  /// Stars set by hand after scoring keep the scores and win, so the mismatch
  /// is worked out from the stars shown. No stars counts too.
  bool starsChangedByHand(double? shownStars) => shownStars != stars;
}

/// The server calls CAWPILE makes, so it can be tried with made-up answers.
abstract class CawpileClient {
  Future<bool> enabled();
  Future<Map<String, dynamic>> book(int bookId);
  Future<Map<String, dynamic>> save(int bookId, String variant, Map<String, int> scores);
  Future<Map<String, dynamic>> remove(int bookId);
}

class BookOrbitCawpileClient implements CawpileClient {
  final BookOrbitApiService api;
  const BookOrbitCawpileClient(this.api);

  @override
  Future<bool> enabled() => api.stacksCawpileEnabled();
  @override
  Future<Map<String, dynamic>> book(int bookId) => api.stacksBook(bookId);
  @override
  Future<Map<String, dynamic>> save(int bookId, String variant, Map<String, int> scores) =>
      api.stacksSaveCawpile(bookId, variant, scores);
  @override
  Future<Map<String, dynamic>> remove(int bookId) => api.stacksRemoveCawpile(bookId);
}

/// What the scoring sheet is waiting on. Match saves the stored scores again
/// to set the stars from them.
enum CawpileAction { save, remove, match }

/// One book's CAWPILE scores. Works beside [rating], whose stars a save sets
/// and whose stars decide whether they were changed by hand.
class CawpileController extends ChangeNotifier {
  final CawpileClient client;
  final int bookId;
  final PersonalRatingController rating;
  CawpileController({required this.client, required this.bookId, required this.rating});

  bool enabled = false;
  bool loaded = false;

  /// The rating is locked on the server: scores show but can't be changed.
  bool locked = false;
  CawpileRating? saved;
  CawpileAction? busy;
  bool _disposed = false;
  Future<void>? _loading;

  /// Completes once the first load has finished.
  Future<void> get ready => _loading ?? load();

  Future<void> load() => _loading = _load();

  Future<void> _load() async {
    try {
      enabled = await client.enabled();
      RatingMemory.rememberCawpile(enabled);
      if (enabled) _apply(await client.book(bookId));
      loaded = true;
    } catch (e) {
      // Without the switch or the book there is nothing to show; the star
      // rating line handles its own retry.
      debugPrint('[Stacks] cawpile: $e');
      enabled = false;
    }
    _notify();
  }

  void _apply(Map<String, dynamic> book) {
    saved = CawpileRating.fromJson(book['cawpile']);
    final locks = book['lockedFields'];
    locked = locks is List && locks.contains('rating');
  }

  /// Scoring this book can begin: switched on, unlocked, and not scored yet.
  bool get canStart => loaded && enabled && !locked && saved == null;

  bool get changedByHand => saved?.starsChangedByHand(rating.shown) ?? false;

  /// Saves the scores, which also sets the stars. False when it failed.
  Future<bool> save(String variant, Map<String, int> scores) =>
      _run(CawpileAction.save, () => client.save(bookId, variant, scores));

  /// Removes the scores and keeps the stars.
  Future<bool> remove() => _run(CawpileAction.remove, () => client.remove(bookId));

  /// Sets the stars back from the stored scores.
  Future<bool> match() async {
    final current = saved;
    if (current == null) return false;
    return _run(CawpileAction.match, () => client.save(bookId, current.variant, current.scores));
  }

  Future<bool> _run(CawpileAction action, Future<Map<String, dynamic>> Function() call) async {
    if (busy != null || locked) return false;
    busy = action;
    _notify();
    final account = RatingMemory.accountSource();
    try {
      final book = await call();
      RatingMemory.rememberScore('$bookId', CawpileRating.fromJson(book['cawpile'])?.score, account: account);
      if (_disposed) return true;
      _apply(book);
      final stars = book['ratingExact'] ?? book['rating'];
      rating.confirm(stars is num ? stars.toDouble() : null);
      return true;
    } catch (e) {
      debugPrint('[Stacks] cawpile ${action.name}: $e');
      return false;
    } finally {
      busy = null;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A CAWPILE controller beside [rating] when it talks to BookOrbit.
CawpileController? cawpileFor(PersonalRatingController rating) {
  final client = rating.client;
  if (client is! BookOrbitRatingClient) return null;
  return CawpileController(client: BookOrbitCawpileClient(client.api), bookId: rating.bookId, rating: rating);
}
