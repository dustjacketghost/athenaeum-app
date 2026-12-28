import 'package:absorb/services/book_requests.dart';
import 'package:absorb/services/bookorbit_match.dart';
import 'package:absorb/stacks/releases/new_releases.dart';
import 'package:absorb/stacks/series/series_books.dart';
import 'package:absorb/stacks/series/series_offer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SeriesBook book(String title, num? index, {int? owned}) =>
      SeriesBook(key: title, title: title, seriesIndex: index, ownedBookId: owned);
  List<String> keys(SeriesPlace p) => [for (final b in p.earlier) b.key];

  test('the list numbering wins over the request, and owned books are left out', () {
    final place = placeInSeries([book('One', 1), book('Half', 1.5, owned: 4), book('Two', 2), book('Three', 3)],
        const SeriesTarget(name: 'S', title: 'Two (Unabridged): A Novel', seriesIndex: 3));
    expect((place.key, place.first), ('Two', false));
    expect(keys(place), ['One']);
  });

  test('does not guess between books that share the start of their title', () {
    final books = [book('Saga: Dawn', 1), book('Saga: Dusk', 2)];
    expect(placeInSeries(books, const SeriesTarget(name: 'S', title: 'Saga: Dusk')).key, 'Saga: Dusk');
    final unknown = placeInSeries(books, const SeriesTarget(name: 'S', title: 'Saga'));
    expect((unknown.key, unknown.first, unknown.earlier.length), (null, false, 0));
    expect(placeInSeries(books, const SeriesTarget(name: 'S', title: 'Saga', seriesIndex: 2)).key, 'Saga: Dusk');
  });

  test('does not take a book with another subtitle for the requested one', () {
    final place = placeInSeries([book('Saga: Dawn', 1)],
        const SeriesTarget(name: 'S', title: 'Saga: Dusk', seriesIndex: 2));
    expect((place.key, place.first), (null, false));
    expect(keys(place), ['Saga: Dawn']);
  });

  test('a search result reads its series from any source that has it', () {
    final work = BookRequestWork('k', const [
      MatchCandidate({'provider': 'google', 'providerId': 'g', 'title': 'Two', 'coverUrl': 'http://c', 'authors': ['Ann']}),
      MatchCandidate(
          {'provider': 'hardcover', 'providerId': 'two-slug', 'title': 'Two', 'seriesName': 'Saga', 'seriesIndex': '2'}),
      MatchCandidate({'provider': 'audnexus', 'providerId': 'B0TWO', 'title': 'Two'}),
    ]);
    final target = seriesTargetOfWork(work)!;
    expect((target.name, target.author, target.title, target.seriesIndex), ('Saga', 'Ann', 'Two', 2));
    expect((target.hardcoverIds.single, target.audibleAsins.single), ('two-slug', 'B0TWO'));
    expect(seriesTargetOfWork(BookRequestWork('k', const [MatchCandidate({'title': 'Alone'})])), isNull);
  });

  test('a release carries its site ids', () {
    NewRelease release(String? series) => NewRelease(
        id: 1,
        title: 'Two',
        authors: const ['Ann'],
        releaseDate: '2027-01-01',
        seriesName: series,
        seriesIndex: 2,
        providerIds: const {'hardcover': 'two-slug'});
    final target = seriesTargetOfRelease(release('Saga'))!;
    expect((target.hardcoverIds.single, target.audibleAsins.length, target.seriesIndex), ('two-slug', 0, 2));
    expect(seriesTargetOfRelease(release(' ')), isNull);
  });
}
