import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/stacks/taxonomy/age_groups.dart';
import 'package:absorb/stacks/taxonomy/genre_icons.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_display.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_icon_bodies.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_widgets.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TaxonomyDisplay.reset();
    AgeGroupMemory.reset();
  });

  group('genreIconFor', () {
    test('matches a genre whole, then by its words, like the website', () {
      expect(genreIconFor('Science Fiction'), 'keyline-icons:alien');
      expect(genreIconFor(' sci-fi '), 'keyline-icons:alien');
      expect(genreIconFor('Paranormal Romance'), 'solar:moon-stars-linear');
      expect(genreIconFor('Crime Fiction'), 'keyline-icons:fingerprint-pattern');
      expect(genreIconFor('Cookbooks'), isNull);
    });

    test('every picked icon has a drawing', () {
      for (final name in [
        'LitRPG',
        'Self-Help',
        'Non-Fiction',
        'Memoir',
        'Science Fiction',
        'Realistic Fiction',
        'Literary Fiction',
        'Paranormal',
        'Fantasy',
        'Romance',
        'Mystery',
        'Thriller',
        'Horror',
        'Historical',
        'Adventure',
      ]) {
        expect(taxonomyIconBodies.containsKey(genreIconFor(name)), isTrue, reason: name);
      }
    });
  });

  test('a book card or detail carries its age group', () {
    Map<String, dynamic> metadata(Map<String, dynamic> item) =>
        (item['media'] as Map<String, dynamic>)['metadata'] as Map<String, dynamic>;
    expect(metadata(BookOrbitMapper.item(card: {'id': 1, 'title': 'A', 'ageGroupId': 2}))['ageGroupId'], 2);
    expect(metadata(BookOrbitMapper.item(detail: {'id': 1, 'title': 'A', 'ageGroupId': 3}))['ageGroupId'], 3);
    expect(metadata(BookOrbitMapper.item(card: {'id': 1, 'title': 'A'}))['ageGroupId'], isNull);
  });

  test('reads an age group from the server and skips broken ones', () {
    final group = AgeGroup.fromJson({
      'id': 2,
      'name': 'Young Adult',
      'ages': 'Ages 12 to 18',
      'icon': 'tabler:device-gamepad-2-filled',
      'position': 1,
    });
    expect(group?.name, 'Young Adult');
    expect(group?.position, 1);
    expect(AgeGroup.fromJson({'id': 'x', 'name': 'Adult'}), isNull);
    expect(AgeGroup.fromJson({'id': 3, 'name': ''}), isNull);
  });

  testWidgets('the age group badge shows the book\'s group, and its icon alone when set to', (tester) async {
    AgeGroupMemory.reset(const [
      AgeGroup(id: 1, name: 'Middle Grade', icon: 'tabler:lego-filled', position: 0),
      AgeGroup(id: 2, name: 'Young Adult', icon: 'tabler:device-gamepad-2-filled', position: 1),
    ]);
    await tester.pumpWidget(_wrap(const AgeGroupBadge(ageGroupId: 2, accent: Colors.purple)));
    expect(find.text('Young Adult'), findsOneWidget);
    expect(find.byType(TaxonomyIcon), findsOneWidget);

    TaxonomyDisplay.ageBadge.value = TaxonomyMode.icon;
    await tester.pump();
    expect(find.text('Young Adult'), findsNothing);
    expect(find.bySemanticsLabel('Age group: Young Adult'), findsOneWidget);

    await tester.pumpWidget(_wrap(const AgeGroupBadge(ageGroupId: 9, accent: Colors.purple)));
    expect(find.byType(TaxonomyIcon), findsNothing);
  });

  testWidgets('genres show apart from tags, and tags start folded away', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      _wrap(
        BookGenresAndTags(
          genres: const ['Fantasy', 'Romance'],
          tags: const ['Found Family', 'Witches'],
          accent: Colors.purple,
          onTag: opened.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GENRES'), findsOneWidget);
    expect(find.text('Fantasy'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Witches'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tags-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Witches'), findsOneWidget);

    await tester.tap(find.text('Witches'));
    expect(opened, ['Witches']);
  });

  testWidgets('the genre pill setting is saved and changes the pills', (tester) async {
    await tester.pumpWidget(_wrap(const TaxonomyDisplaySettingTile()));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('genre-pill-mode')), matching: find.text('Icon')));
    await tester.pumpAndSettle();

    expect(TaxonomyDisplay.genrePills.value, TaxonomyMode.icon);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(TaxonomyDisplay.genrePillKey), 'icon');
  });
}
