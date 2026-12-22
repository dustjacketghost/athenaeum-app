part of 'api_service.dart';

/// Athenaeum: Book Dock as a page of its own rather than one more library.
extension StacksBookDockApi on BookOrbitApiService {
  /// Whether this account may open Book Dock. Sorting incoming files is phone
  /// work; a TV only plays.
  Future<bool> stacksBookDockAvailable() async => !AppPlatform.isTv && await _can('book_dock_access');

  Future<BookDockCounts?> stacksBookDockCounts() async {
    try {
      final res = await _boGet('/book-dock/summary');
      return res is Map<String, dynamic> ? BookDockCounts.fromSummary(res) : null;
    } catch (e) {
      debugPrint('[Stacks] book dock counts: $e');
      return null;
    }
  }

  /// One page of Book Dock, the files that need someone first, as on the
  /// website. The server's search covers file names, titles, authors and
  /// series. [page] counts from 1. Null when the server could not say.
  Future<({List<Map<String, dynamic>> items, int total})?> stacksBookDockFiles({
    BookDockView view = BookDockView.all,
    String search = '',
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final res = await _boGet('/book-dock/files', {
        'page': page,
        'limit': limit,
        'sort': 'attention',
        'order': 'desc',
        ...view.filter,
        if (search.trim().isNotEmpty) 'search': search.trim(),
      });
      if (res is! Map) return null;
      final items = <Map<String, dynamic>>[];
      for (final file in (res['items'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>()) {
        _rememberDockFile(file);
        items.add(BookOrbitMapper.dockItem(file));
      }
      return (items: items, total: (res['total'] as num?)?.toInt() ?? items.length);
    } catch (e) {
      debugPrint('[Stacks] book dock files: $e');
      return null;
    }
  }
}
