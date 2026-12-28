import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/api_service.dart';
import '../../widgets/library_search_results.dart' show BookResultTile;
import '../brand/title_font.dart';
import 'book_dock_screen.dart';

/// Athenaeum: what the Library's search also finds in Book Dock.
class BookDockSearch extends ChangeNotifier {
  static const shown = 5;

  List<Map<String, dynamic>> items = const [];
  int total = 0;
  String query = '';
  int _gen = 0;
  bool _disposed = false;

  Future<void> search(ApiService api, String text) async {
    final gen = ++_gen;
    ({List<Map<String, dynamic>> items, int total})? found;
    if (api is BookOrbitApiService && await api.stacksBookDockAvailable()) {
      found = await api.stacksBookDockFiles(search: text, limit: shown);
    }
    if (gen == _gen) _set(found?.items ?? const [], found?.total ?? 0, text);
  }

  void clear() {
    _gen++;
    if (items.isNotEmpty) _set(const [], 0, '');
  }

  /// A file that was added to a library or removed.
  void remove(String id) {
    final left = [
      for (final i in items)
        if (i['id'] != id) i,
    ];
    if (left.length < items.length) _set(left, total - 1, query);
  }

  void _set(List<Map<String, dynamic>> to, int count, String text) {
    if (_disposed) return;
    items = to;
    total = count;
    query = text;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The "In Book Dock" part of the Library's search results.
class BookDockSearchSection extends StatelessWidget {
  final BookDockSearch search;
  final String? serverUrl;
  final String? token;
  const BookDockSearchSection({super.key, required this.search, required this.serverUrl, required this.token});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Row(
            children: [
              Icon(LucideIcons.packageOpen, size: 20, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                'In Book Dock',
                style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600, color: cs.onSurface),
              ),
            ],
          ),
        ),
        for (final item in search.items)
          BookResultTile(key: ValueKey(item['id']), item: item, serverUrl: serverUrl, token: token),
        if (search.total > search.items.length)
          TextButton(
            onPressed: () => BookDockScreen.open(context, query: search.query),
            child: Text('See all ${search.total}'),
          ),
      ],
    );
  }
}
