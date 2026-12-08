import 'package:shared_preferences/shared_preferences.dart';

import 'constellations.dart';

/// Where the listener is in a book: the EPUB section, or why it isn't known.
typedef ListeningSection = ({int? section, String? problem});

/// Dawson's Stacks: lets Constellations follow the listener's spot in the
/// audiobook instead of a chapter picked by hand.
class ListeningFollow {
  /// Finds the section being heard in the EPUB the guide was built from.
  final Future<ListeningSection> Function(int guideFileId) find;
  final Future<bool> Function() isOn;
  final Future<void> Function(bool on) setOn;

  const ListeningFollow({required this.find, required this.isOn, required this.setOn});

  /// Following kept per book on the phone.
  factory ListeningFollow.prefs(int bookId, Future<ListeningSection> Function(int guideFileId) find) {
    final key = 'stacks_constellations_follow_$bookId';
    return ListeningFollow(
      find: find,
      isOn: () async => (await SharedPreferences.getInstance()).getBool(key) ?? false,
      setOn: (on) async {
        final prefs = await SharedPreferences.getInstance();
        on ? await prefs.setBool(key, true) : await prefs.remove(key);
      },
    );
  }
}

/// The last chapter finished before [section], the one being heard: the
/// chapter in progress isn't counted, so nothing in it is given away. Null
/// while still in the first chapter.
ChapterOption? lastFinishedBefore(List<ChapterOption> options, int section) {
  ChapterOption? last;
  for (final o in options) {
    if (o.s < section) last = o;
  }
  return last;
}
