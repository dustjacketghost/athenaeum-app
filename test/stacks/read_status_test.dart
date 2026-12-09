import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/utils/read_status.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('statuses match the fork, in its order', () {
    expect(bookOrbitReadStatuses, [
      'unread',
      'want_to_read',
      'reading',
      'on_hold',
      'rereading',
      'read',
      'skimmed',
      'abandoned',
      'not_interested',
    ]);
  });

  test('labels use the fork wording', () {
    final l = AppLocalizationsEn();
    expect(bookOrbitReadStatuses.map((s) => readStatusLabel(l, s)).toList(), [
      'Unread',
      'Want to Read',
      'Reading',
      'On Hold',
      'Rereading',
      'Finished',
      'Skimmed',
      'Abandoned',
      'Not Interested',
    ]);
    expect(readStatusIcon('not_interested'), LucideIcons.ban);
  });
}
