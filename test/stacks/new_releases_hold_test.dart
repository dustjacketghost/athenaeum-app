import 'package:flutter_test/flutter_test.dart';
import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/stacks/releases/new_releases_hold.dart';
import 'package:absorb/widgets/nav_hold_options.dart';

void main() {
  final l = AppLocalizationsEn();

  tearDown(() => StacksNewReleasesHold.available = false);

  test('New Releases is a hold option with its own label', () {
    expect(navHoldOptions.map((o) => o.id), contains('newReleases'));
    expect(navHoldLabel('newReleases', l), 'New Releases');
  });

  test('offered only when the account can open New Releases', () {
    bool offered() => navHoldAllIds(admin: NavHoldAdmin.none, libraryIds: const []).contains('newReleases');
    expect(offered(), isFalse);
    expect(navHoldIdAvailable('newReleases', admin: NavHoldAdmin.none, rmabConfigured: false, rmabWeb: false), isFalse);

    StacksNewReleasesHold.available = true;
    expect(offered(), isTrue);
    expect(
      navHoldDefaultMenu(admin: NavHoldAdmin.none, rmabConfigured: false, rmabWeb: false),
      contains('newReleases'),
    );
  });

  test('refresh is off without a BookOrbit server', () async {
    StacksNewReleasesHold.available = true;
    expect(await StacksNewReleasesHold.refresh(null), isFalse);
    expect(StacksNewReleasesHold.available, isFalse);
  });
}
