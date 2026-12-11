import 'package:absorb/stacks/account_prefs.dart';
import 'package:absorb/stacks/story/constellations.dart';
import 'package:absorb/stacks/story/constellations_follow.dart';
import 'package:absorb/stacks/story/constellations_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  var scope = 'home|ada';

  setUp(() {
    scope = 'home|ada';
    AccountPrefs.scopeSource = () => scope;
  });

  test('each account keeps its own choice', () async {
    SharedPreferences.setMockInitialValues({});
    await AccountPrefs.setString('view', 'calendar');
    await AccountPrefs.setBool('follow', true);
    expect(await AccountPrefs.getString('view'), 'calendar');
    expect(await AccountPrefs.getBool('follow'), isTrue);

    scope = 'home|bo';
    expect(await AccountPrefs.getString('view'), isNull);
    expect(await AccountPrefs.getBool('follow'), isNull);
    await AccountPrefs.setString('view', 'list');

    scope = 'home|ada';
    expect(await AccountPrefs.getString('view'), 'calendar');
  });

  test('a choice saved before accounts had their own is still read', () async {
    SharedPreferences.setMockInitialValues({'view': 'calendar', 'follow': true});
    expect(await AccountPrefs.getString('view'), 'calendar');
    expect(await AccountPrefs.getBool('follow'), isTrue);

    await AccountPrefs.setBool('follow', false);
    expect(await AccountPrefs.getBool('follow'), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('follow'), isTrue, reason: 'the old phone-wide value is left alone');
  });

  test('a stale copy made at first sign-in does not win over the newer phone-wide value', () async {
    SharedPreferences.setMockInitialValues({
      'view': 'calendar',
      'home|ada:view': 'list',
      'follow': true,
      'home|ada:follow': false,
    });
    expect(await AccountPrefs.getString('view'), 'calendar');
    expect(await AccountPrefs.getBool('follow'), isTrue);

    await AccountPrefs.setString('view', 'list');
    expect(await AccountPrefs.getString('view'), 'list');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('home|ada:own_view'), 'list');
  });

  test('with nobody signed in the choice stays phone-wide', () async {
    SharedPreferences.setMockInitialValues({});
    scope = '';
    await AccountPrefs.setString('view', 'calendar');
    expect((await SharedPreferences.getInstance()).getString('view'), 'calendar');
    expect(await AccountPrefs.getString('view'), 'calendar');
  });

  test('clearing a choice does not bring the old one back', () async {
    SharedPreferences.setMockInitialValues({'view': 'calendar'});
    await AccountPrefs.setString('view', null);
    expect(await AccountPrefs.getString('view'), isNull);
  });

  test('Constellations progress and following belong to the account', () async {
    SharedPreferences.setMockInitialValues({'stacks.storyProgress.7': '3', 'stacks_constellations_follow_7': true});
    const store = PrefsStoryProgressStore();
    final follow = ListeningFollow.prefs(7, (_) async => (section: null, problem: null));
    expect(await store.read(7), const StoryProgress.upTo(3));
    expect(await follow.isOn(), isTrue);

    await store.write(7, const StoryProgress.all());
    await follow.setOn(false);
    expect(await store.read(7), const StoryProgress.all());
    expect(await follow.isOn(), isFalse);

    scope = 'home|bo';
    expect(await store.read(7), const StoryProgress.upTo(3), reason: 'still the old phone-wide one');
    await store.write(7, null);
    expect(await store.read(7), isNull);

    scope = 'home|ada';
    expect(await store.read(7), const StoryProgress.all());
  });
}
