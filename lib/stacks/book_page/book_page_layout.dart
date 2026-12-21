import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which book page a phone shows: the poster with the big cover over the
/// ratings strip and toolbar, the tabbed one with the cover beside the
/// title, or the classic page with the big centred cover.
enum BookPageLayout {
  poster('poster', 'Poster'),
  tabs('tabs', 'Tabs'),
  classic('classic', 'Classic');

  const BookPageLayout(this.key, this.label);
  final String key;
  final String label;

  static BookPageLayout parse(String? key) =>
      values.firstWhere((layout) => layout.key == key, orElse: () => poster);
}

/// The phone's book page layout setting (Settings > Appearance).
class BookPageLayoutPrefs {
  BookPageLayoutPrefs._();

  static const key = 'stacks_book_page_layout';

  static final ValueNotifier<BookPageLayout> layout = ValueNotifier(BookPageLayout.poster);
  static Future<void>? _loading;

  static Future<void> ensureLoaded() => _loading ??= _load();

  static Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    layout.value = BookPageLayout.parse(prefs.getString(key));
  }

  static Future<void> set(BookPageLayout value) async {
    layout.value = value;
    await (await SharedPreferences.getInstance()).setString(key, value.key);
  }

  @visibleForTesting
  static void reset([BookPageLayout value = BookPageLayout.poster]) {
    layout.value = value;
    _loading = Future.value();
  }
}

class BookPageLayoutSettingTile extends StatefulWidget {
  const BookPageLayoutSettingTile({super.key});

  @override
  State<BookPageLayoutSettingTile> createState() => _BookPageLayoutSettingTileState();
}

class _BookPageLayoutSettingTileState extends State<BookPageLayoutSettingTile> {
  @override
  void initState() {
    super.initState();
    BookPageLayoutPrefs.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _pick(Set<BookPageLayout> selected) => BookPageLayoutPrefs.set(selected.first);

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Book page layout', style: tt.titleSmall),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ValueListenableBuilder<BookPageLayout>(
              valueListenable: BookPageLayoutPrefs.layout,
              builder: (context, layout, _) => SegmentedButton<BookPageLayout>(
                key: const ValueKey('book-page-layout'),
                showSelectedIcon: false,
                segments: [
                  for (final option in BookPageLayout.values)
                    ButtonSegment(value: option, label: Text(option.label, maxLines: 1)),
                ],
                selected: {layout},
                onSelectionChanged: _pick,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
