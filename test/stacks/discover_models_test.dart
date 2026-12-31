import 'dart:convert';

import 'package:absorb/stacks/discover/discover.dart';
import 'package:absorb/stacks/releases/new_releases.dart';
import 'package:flutter_test/flutter_test.dart';

import 'discover_fixture.dart';

DiscoverBook book(String key,
        {String source = 'audible', String? index, double? rating, double score = 1, int? reason}) =>
    DiscoverBook.fromJson(
        suggestion(key, 'Book $key', source: source, series: 'Salt', index: index, rating: rating, score: score, reason: reason));

void main() {
  test('a book found by both sites becomes one, Audible first, with both ratings', () {
    final merged = mergePages(
      [book('a', source: 'goodreads', rating: 4.1, score: 2, reason: 1), book('b', score: 2.5)],
      [book('a', rating: 4.6, score: 1, reason: 2)],
    );
    expect(merged.map((b) => b.workKey), ['a', 'b']);
    final a = merged.first;
    expect(a.links.map((l) => l.source), ['audible', 'goodreads']);
    expect(a.ratings.map((r) => r.rating), [4.6, 4.1]);
    expect(a.reasons.map((r) => r.bookId), [1, 2]);
    expect(a.score, 3);
  });

  test('a fresher copy from the same site adds no votes, and equals keep their order', () {
    final merged = mergePages([book('a', reason: 1), book('b'), book('c')], [book('a', reason: 1)]);
    expect(merged.map((b) => b.workKey), ['a', 'b', 'c']);
    expect(merged.first.score, 1);
  });

  test('a book on its way shows the cover of the shape covers are set to, when it has one', () {
    DiscoverBook of(String? other) => DiscoverBook.ofRelease(NewRelease.fromJson(
        {...release(1, 'Next', '2027-01-12'), 'coverUrl': 'tall.jpg', 'coverShape': 'portrait', 'otherCoverUrl': other}));
    final both = of('square.jpg').withDetails(const {});
    expect(both.cover(square: true), (url: 'square.jpg', square: true));
    expect(both.cover(square: false), (url: 'tall.jpg', square: false));
    expect(of(null).cover(square: true), (url: 'tall.jpg', square: false));
  });

  group('filters', () {
    const both = ['audible', 'goodreads'];
    test('format counts only with both sites on', () {
      const audio = DiscoverFilters(format: 'audio');
      expect(audio.passes(book('a', source: 'goodreads'), both), isFalse);
      expect(audio.passes(book('a', source: 'goodreads'), const ['goodreads']), isTrue);
    });

    test('later books in a series', () {
      const skip = DiscoverFilters(skipSequels: true);
      expect(skip.passes(book('a', index: '2'), both), isFalse);
      for (final first in ['1', '0.5', '1-3', null]) {
        expect(skip.passes(book('a', index: first), both), isTrue, reason: '$first');
      }
    });

    test('minimum ratings per site, by how they combine', () {
      final b = book('a', rating: 4.5);
      const least = {'audible': 4.0, 'goodreads': 4.0};
      expect(const DiscoverFilters(minRatings: least).passes(b, both), isTrue);
      expect(const DiscoverFilters(minRatings: least, match: 'all').passes(b, both), isFalse);
      expect(const DiscoverFilters(minRatings: least, match: 'any').passes(b, both), isTrue);
      expect(const DiscoverFilters(minRatings: least).passes(book('b'), both), isFalse);
      expect(const DiscoverFilters(minRatings: {'audible': 4.8}).passes(b, both), isFalse);
    });

    test('are kept as they were, and odd saved values fall back', () {
      const f = DiscoverFilters(format: 'book', minRatings: {'audible': 4.2}, match: 'any', skipSequels: true);
      expect(DiscoverFilters.fromJson(jsonDecode(jsonEncode(f.toJson()))).toJson(), f.toJson());
      expect(DiscoverFilters.fromJson({'format': 'x', 'match': 'y'}).toJson(), const DiscoverFilters().toJson());
    });
  });

  test('release days: one chip while both formats share the day, two when they differ', () {
    NewRelease r(String? ebook, String? audio) =>
        NewRelease.fromJson(release(1, 'A', '2027-01-05', ebook: ebook, audio: audio));
    expect(releaseDays(r('2027-01-05', '2027-01-05')), [(day: '2027-01-05', ebook: true, audiobook: true)]);
    expect(releaseDays(r('2027-01-05', '2027-02-02')), [
      (day: '2027-01-05', ebook: true, audiobook: false),
      (day: '2027-02-02', ebook: false, audiobook: true),
    ]);
    expect(releaseDays(r(null, null)), isEmpty);
  });

  test('labels', () {
    expect(listeningTime(34860), '9h 41m');
    expect(listeningTime(2880), '48m');
    expect([shortCount(812), shortCount(1200), shortCount(999600), shortCount(3400000)], ['812', '1.2K', '1M', '3.4M']);
    expect(seriesNumber(6.5), '6.5');
    expect(seriesNumber(12.0), '12');
    expect(DiscoverSeed.books([3]).label, '1 chosen book');
    expect(DiscoverSeed.like(book('a b'))!.path, 'like/audible/audible-a%20b');
  });
}
