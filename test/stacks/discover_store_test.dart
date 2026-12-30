import 'dart:async';

import 'package:absorb/stacks/discover/discover.dart';
import 'package:absorb/stacks/discover/discover_client.dart';
import 'package:absorb/stacks/discover/discover_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'discover_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final book = DiscoverBook.fromJson(suggestion('a', 'Glass Harbour'));
  final other = DiscoverBook.fromJson(suggestion('b', 'Salt Road'));

  Future<(DiscoverStore, FakeDiscover)> open({List<String>? formats, bool locked = false}) async {
    SharedPreferences.setMockInitialValues({});
    final fake = FakeDiscover(
        allowed: DiscoverAccess(
            suggestions: true,
            sources: const ['audible'],
            canRequest: true,
            acknowledged: true,
            defaultFormats: formats,
            formatLocked: locked));
    final store = DiscoverStore(fake);
    addTearDown(store.dispose);
    await store.start();
    await pumpEventQueue();
    return (store, fake);
  }

  test('a second tap on Save waits, so a refused save leaves the book unsaved', () async {
    final (store, fake) = await open();
    fake
      ..failPut = true
      ..holdPut = Completer();
    final first = store.toggleSaved(book);
    final second = store.toggleSaved(book);
    fake.holdPut!.complete();
    expect(await first, isFalse);
    await second;
    expect(store.isSaved(book), isFalse);
    expect(store.savedCount, 0);
    expect(fake.calls.where((c) => c.startsWith('put saved')), hasLength(1));
  });

  test('the saved count is read after a save still on its way', () async {
    final (store, fake) = await open();
    fake.holdPut = Completer();
    final saving = store.toggleSaved(book);
    await store.loadSavedCount();
    expect(store.savedCount, 1);
    fake.savedBooks = [suggestion('a', 'Glass Harbour')];
    fake.holdPut!.complete();
    await saving;
    await pumpEventQueue();
    expect(store.savedCount, 1);
  });

  test('a cancel that fails keeps the marks, and one that works leaves other books alone', () async {
    final (store, fake) = await open();
    fake.askedFor = {'Glass Harbour'};
    await store.request(book);
    fake.requestAnswer = {'outcome': 'requested', 'requested': ['ebook'], 'requestIds': [9]};
    await store.request(other);
    fake.failCancel = true;
    expect(await store.cancel([1, 2]), isFalse);
    await pumpEventQueue();
    expect(store.requested, contains(book.workKey));
    fake
      ..failCancel = false
      ..askedFor = {};
    await store.cancel([5]);
    await pumpEventQueue();
    expect(store.requested, {other.workKey});
    expect(store.requestedFormats(other), {'ebook'});
  });

  test('an answer from before a cancel does not mark the book again', () async {
    final (store, fake) = await open();
    fake.askedFor = {'Glass Harbour'};
    await store.checkRequests([book]);
    expect(store.requestedFormats(book), {'ebook', 'audiobook'});
    final held = fake.holdAvailability = Completer();
    final late = store.checkRequests([book], again: true);
    fake
      ..askedFor = {}
      ..holdAvailability = null;
    await store.cancel([5]);
    held.complete();
    await late;
    await pumpEventQueue();
    expect(store.requested, isEmpty);
    expect(store.requestedFormats(book), isEmpty);
  });

  test('a locked format leaves nothing more to ask for once it is requested', () async {
    final (store, fake) = await open(formats: ['ebook'], locked: true);
    expect(store.canAskFor(book), isTrue);
    fake.requestAnswer = {'outcome': 'requested', 'requested': ['ebook'], 'requestIds': [1]};
    await store.request(book);
    expect(store.canAskFor(book), isFalse);
    final (open2, fake2) = await open(formats: ['ebook']);
    fake2.requestAnswer = fake.requestAnswer;
    await open2.request(book);
    expect(open2.formatsToRequest(book), ['audiobook']);
    expect(open2.canAskFor(book), isTrue);
  });

  test('hiding a Coming soon book takes it off Saved as well', () async {
    final (store, fake) = await open();
    fake.releases.answer = overview([release(1, 'Lost Lights', '2026-12-29', ebook: '2026-12-29')]);
    await store.loadOverview();
    final soon = store.comingSoon.single;
    await store.toggleSaved(soon);
    expect(store.savedCount, 1);
    await store.hide(soon);
    expect(store.isSaved(soon), isFalse);
    expect(store.savedCount, 0);
  });

  test('showing a hidden book again reads Coming soon again', () async {
    final (store, fake) = await open();
    await store.loadOverview();
    final before = fake.releases.calls.length;
    store.noteShown('work-1');
    await pumpEventQueue();
    expect(fake.releases.calls, hasLength(before + 1));
  });
}
