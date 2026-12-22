import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a StoryGraph rating gets its own logo, colour and name, after Hardcover', () {
    final badges = BookOrbitMapper.providerBadges(
      {'hardcover': 'the-book', 'goodreads': '123'},
      [
        {'provider': 'storygraph', 'rating': 4.12, 'ratingCount': null},
        {'provider': 'hardcover', 'rating': 4.0, 'ratingCount': 50},
        {'provider': 'goodreads', 'rating': 4.2, 'ratingCount': 900},
      ],
    );

    expect(badges.map((b) => b['key']), ['goodreads', 'hardcover', 'storygraph']);
    final storygraph = badges.last;
    expect(storygraph['label'], 'StoryGraph');
    expect(storygraph['icon'], 'storygraph.svg');
    expect(storygraph['mark'], 'SG');
    expect(storygraph['color'], 0xFF14B8A6);
    expect(storygraph['rating'], 4.12);
    expect(storygraph['count'], isNull);
    expect(storygraph['url'], isNull);
  });
}
