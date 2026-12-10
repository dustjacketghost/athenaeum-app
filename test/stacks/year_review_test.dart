import 'package:absorb/stacks/year_review/year_review.dart';
import 'package:absorb/stacks/year_review/year_review_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> book(int id, String title) =>
    {'bookId': id, 'title': title, 'authors': ['Ann Writer'], 'hasCover': false, 'coverVersion': null};

Map<String, dynamic> sample({int year = 2025, bool partial = false, int finished = 12, int seconds = 360000}) => {
      'year': year,
      'timezone': 'UTC',
      'partial': partial,
      'throughDay': partial ? '$year-12-10' : '$year-12-31',
      'totals': {
        'booksFinished': finished,
        'reads': 13,
        'rereads': 1,
        'pages': 3400,
        'totalSeconds': seconds,
        'readingSeconds': seconds / 4,
        'listeningSeconds': seconds * 3 / 4,
        'activeDays': 200,
        'sessions': 400,
        'booksOpened': 15,
        'highlights': 8,
        'notes': 2,
      },
      'previousYear': {'year': year - 1, 'booksFinished': 8, 'totalSeconds': 300000},
      'goal': {'target': 20, 'reached': 12, 'metOn': null},
      'months': [
        for (var m = 1; m <= 12; m++)
          {'month': m, 'seconds': 30000, 'readingSeconds': 7500, 'listeningSeconds': 22500, 'booksFinished': m % 3 == 0 ? 2 : 1},
      ],
      'busiestMonth': 3,
      'busiestHour': 21,
      'busiestWeekday': 0,
      'busiestDay': {'day': '$year-03-14', 'seconds': 18000},
      'longestStreak': {'days': 21, 'startDay': '$year-03-01', 'endDay': '$year-03-21'},
      'longestSession': {'seconds': 14400, 'day': '$year-03-14', 'book': book(7, 'The Long Way')},
      'finishedBooks': [
        {...book(7, 'The Long Way'), 'endedOn': '$year-02-01', 'pageCount': 300, 'rating': 4.5},
        {...book(8, 'Small Hours'), 'endedOn': '$year-04-01', 'pageCount': 200, 'rating': null},
      ],
      'topBooks': [
        {...book(7, 'The Long Way'), 'seconds': 36000},
        {...book(8, 'Small Hours'), 'seconds': 20000},
      ],
      'topGenres': [
        {'name': 'Fantasy', 'seconds': 200000, 'books': 6},
        {'name': 'Mystery', 'seconds': 80000, 'books': 3},
      ],
      'topAuthors': [
        {'authorId': 3, 'name': 'Ann Writer', 'hasPhoto': false, 'seconds': 100000, 'books': 3},
      ],
      'highlight': {
        'annotationId': 1,
        'text': 'All we have to decide is what to do with the time that is given us.',
        'note': null,
        'book': book(7, 'The Long Way'),
      },
      'personality': {'code': 'listener', 'traits': {}},
    };

void main() {
  group('YearReview', () {
    test('reads the server answer', () {
      final r = YearReview.fromJson(sample());
      expect(r.booksFinished, 12);
      expect(r.listeningShare, 0.75);
      expect(r.booksChange, 50);
      expect(r.timeChange, 20);
      expect(r.goal?.target, 20);
      expect(r.longestSession?.title, 'The Long Way');
      expect(r.finishedBooks.first.rating, 4.5);
      expect(r.finishedBooks.last.rating, isNull);
      expect(r.highlight?.bookTitle, 'The Long Way');
      expect(r.personalityText.name, 'Listener');
      expect(r.isEmpty, isFalse);
    });

    test('copes with a thin answer and an unknown personality', () {
      final r = YearReview.fromJson({
        'year': 2024,
        'totals': {'booksFinished': 0, 'totalSeconds': 0},
        'personality': {'code': 'time-traveler'},
      });
      expect(r.isEmpty, isTrue);
      expect(r.previousYear, isNull);
      expect(r.booksChange, isNull);
      expect(r.personalityText.name, 'Reader');
    });

    test('formats like the website', () {
      expect(formatReviewDuration(45 * 60), '45 min');
      expect(formatReviewDuration(3 * 3600 + 20 * 60), '3 h 20 min');
      expect(formatReviewDuration(2 * 3600), '2 h');
      expect(formatReviewDuration(112.4 * 3600), '112 h');
      expect(hoursOf(5400), 1.5);
      expect(dayName('2025-03-14'), 'March 14');
      expect(hourName(21), '9 PM');
      expect(hourName(0), '12 AM');
      expect(signedPercent(-12), '-12%');
      expect(defaultReviewYear(DateTime(2027, 1, 5)), 2026);
      expect(defaultReviewYear(DateTime(2026, 12, 10)), 2026);
    });
  });

  group('YearReviewScreen', () {
    late List<int> loaded;
    late Map<int, Map<String, dynamic>> answers;

    YearReviewSource source() => YearReviewSource(
          load: (year) async {
            loaded.add(year);
            final a = answers[year];
            if (a == null) throw Exception('400');
            return a;
          },
          ratingScale: () async => 'ten',
          coverUrl: (_) => null,
          authorPhotoUrl: (_) => null,
        );

    setUp(() {
      loaded = [];
      answers = {2025: sample(), 2026: sample(year: 2026, partial: true)};
    });

    Future<void> pump(WidgetTester tester, {int? year}) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: YearReviewScreen(source: source(), year: year, now: DateTime(2026, 12, 10)),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the year like the website', (tester) async {
      await pump(tester, year: 2025);
      expect(loaded, [2025]);
      expect(find.text('12'), findsWidgets);
      expect(find.byKey(const Key('year-review-compare')), findsOneWidget);
      expect(find.textContaining('+50%'), findsOneWidget);
      expect(find.text('Listener'), findsOneWidget);
      expect(find.text('12 of 20'), findsOneWidget);
      expect(find.text('21 days in a row'), findsOneWidget);
      expect(find.text('Fantasy'), findsOneWidget);
      expect(find.textContaining('what to do with the time'), findsOneWidget);
      expect(find.text('The 2 books you finished'), findsOneWidget);
      expect(find.text('9'), findsOneWidget, reason: '4.5 stars on the ten-point scale');
    });

    testWidgets('steps between years and stops at this year', (tester) async {
      await pump(tester);
      expect(loaded, [2026]);
      expect(find.text('Counted through December 10'), findsOneWidget);
      final next = tester.widget<IconButton>(find.byKey(const Key('year-review-next')));
      expect(next.onPressed, isNull);

      await tester.tap(find.byKey(const Key('year-review-previous')));
      await tester.pumpAndSettle();
      expect(loaded, [2026, 2025]);
      expect(find.text('2025'), findsOneWidget);
    });

    testWidgets('says so when the year is empty or fails', (tester) async {
      answers[2025] = sample(finished: 0, seconds: 0);
      await pump(tester, year: 2025);
      expect(find.text('Nothing read in 2025 yet'), findsOneWidget);

      await tester.tap(find.byKey(const Key('year-review-previous')));
      await tester.pumpAndSettle();
      expect(find.text('Could not load your Year in Review.'), findsOneWidget);
    });
  });
}
