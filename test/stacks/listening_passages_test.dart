import 'package:absorb/stacks/listening/listening_help.dart';
import 'package:absorb/stacks/listening/listening_passages.dart';
import 'package:flutter_test/flutter_test.dart';

String filler(int words) => List.filled(words, 'word').join(' ');

void main() {
  test('heardSections stops at the spot', () {
    expect(heardSections(['one', 'two three', 'four'], 1, 3), ['one', 'two']);
    expect(heardSections(['abc'], 0, 99), ['abc']);
    expect(heardSections(const [], 0, 0), isEmpty);
  });

  test('spotAtFraction walks the sections by length', () {
    expect(spotAtFraction([100, 100], 0.25), (si: 0, offset: 50));
    expect(spotAtFraction([100, 100], 0.75), (si: 1, offset: 50));
    expect(spotAtFraction([100, 100], 2), (si: 1, offset: 100));
    expect(spotAtFraction([0, 0], 0.5), (si: 0, offset: 0));
  });

  test('passageBudget follows the server and stays in bounds', () {
    expect(passageBudget(8000), 28000);
    expect(passageBudget(null), 28000);
    expect(passageBudget(1), 2000);
    expect(passageBudget(1000000), 64000);
  });

  test('lastStretch keeps the end and starts at a sentence', () {
    expect(lastStretch(const ['', '  ']), isNull);
    expect(lastStretch(['Short one.', 'Short two.']), 'Short one.\n\nShort two.');
    final long = 'Alpha beta gamma. ${filler(3000)} The end.';
    final cut = lastStretch([long], maxChars: 500)!;
    expect(cut.length, lessThanOrEqualTo(500));
    expect(cut.endsWith('The end.'), isTrue);
    expect(cut.startsWith('word'), isTrue);
    final sentences = lastStretch(['${filler(50)}. Then Ada left. ${filler(20)}'], maxChars: 200)!;
    expect(sentences.startsWith('Then Ada left.') || sentences.startsWith('word'), isTrue);
  });

  test('searchWords tries the whole name, then its longer words from the end', () {
    expect(searchWords('  Captain  Ada Vance '), ['Captain Ada Vance', 'Vance', 'Ada', 'Captain']);
    expect(searchWords('Ada'), ['Ada']);
    expect(searchWords(' '), isEmpty);
  });

  test('termPassages finds mentions as whole words, first and latest', () {
    final heard = [
      'Long ago Ada came to the city. ${filler(200)} Adam was not her.',
      '${filler(200)} Ada met Vance. ${filler(200)} Ada flew home.',
    ];
    final found = termPassages(heard, 'ada', before: 20, after: 20)!;
    expect(found.matched, 'ada');
    expect(found.passages, hasLength(3));
    expect(found.passages.first, contains('Ada came'));
    expect(found.passages.last, contains('Ada flew'));
    expect(found.passages.any((p) => p.contains('Adam')), isFalse);

    final tight = termPassages(heard, 'Ada', before: 20, after: 20, budget: 80)!;
    expect(tight.passages.first, contains('Ada came'));
    expect(tight.passages.length, lessThan(3));
  });

  test('termPassages falls back to a surname and says nothing for an unknown name', () {
    final heard = ['Vance looked up. ${filler(10)}'];
    final found = termPassages(heard, 'Captain Vance')!;
    expect(found.matched, 'Vance');
    expect(termPassages(heard, 'Zed'), isNull);
  });

  test('termPassages merges close mentions into one passage', () {
    final found = termPassages(['Ada and Ada and Ada.'], 'Ada')!;
    expect(found.passages, ['Ada and Ada and Ada.']);
  });

  test('isTermSelection takes short names only', () {
    expect(isTermSelection(' Ada Vance '), isTrue);
    expect(isTermSelection(''), isFalse);
    expect(isTermSelection('one two three four five six seven eight nine'), isFalse);
    expect(isTermSelection('x' * 121), isFalse);
  });

  group('preparePassages', () {
    final sections = ['${filler(100)} Ada arrived.', 'Ada spoke. ${filler(100)} Ada left. Ada returned.'];
    String text(int i) => sections[i];
    final lengths = [for (final s in sections) s.length];

    test('uses the words just heard as the spot', () {
      final cut = sections[1].indexOf('Ada left');
      final p = preparePassages(
          sectionText: text, sectionLengths: lengths, hit: (si: 1, e: cut), near: 0.5, ask: ListeningAsk.whoIs, term: 'Ada', budget: 28000);
      expect(p.problem, isNull);
      expect(p.estimated, isFalse);
      expect(p.passages.join(' '), isNot(contains('returned')));
    });

    test('estimates the spot a little early without them', () {
      final p = preparePassages(
          sectionText: text, sectionLengths: lengths, hit: null, near: 0.4, ask: ListeningAsk.whatHappened, budget: 28000);
      expect(p.estimated, isTrue);
      expect(p.passages, hasLength(1));
      expect(p.passages.single, isNot(contains('Ada left')));
    });

    test('explains a selection with the text just before it, and nothing after', () {
      final end = sections[1].indexOf('Ada left') + 'Ada left.'.length;
      final p = preparePassages(
          sectionText: text,
          sectionLengths: lengths,
          hit: (si: 1, e: end),
          near: 0,
          ask: ListeningAsk.explain,
          budget: 28000,
          selectionLength: 9);
      expect(p.passages.single.endsWith('Ada left.'), isTrue);
      expect(p.passages.single, contains('Ada arrived.'));
      expect(p.passages.single, isNot(contains('returned')));
    });

    test('says when there is too little or nothing to go on', () {
      expect(
          preparePassages(sectionText: text, sectionLengths: lengths, hit: (si: 0, e: 20), near: 0, ask: ListeningAsk.whatHappened, budget: 1)
              .problem,
          PrepareProblem.tooEarly);
      expect(
          preparePassages(sectionText: text, sectionLengths: lengths, hit: null, near: 0.9, ask: ListeningAsk.whoIs, term: 'Zed', budget: 1)
              .problem,
          PrepareProblem.notYet);
      expect(
          preparePassages(sectionText: text, sectionLengths: const [], hit: null, near: 0.9, ask: ListeningAsk.whoIs, budget: 1).problem,
          PrepareProblem.unreadable);
    });
  });
}
