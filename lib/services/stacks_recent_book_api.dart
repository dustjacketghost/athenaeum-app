part of 'api_service.dart';

/// Athenaeum: the book the account read or listened to last.
extension StacksRecentBookApi on BookOrbitApiService {
  /// That book, finished or not, in any library, or null for none. Opening an
  /// ebook, listening and a session added by hand all count.
  Future<RecentBook?> stacksRecentBook() async {
    final res =
        await _boPost('/books/query', {
              'sort': [
                {'field': 'lastReadAt', 'dir': 'desc'},
              ],
              'pagination': {'page': 0, 'size': 1},
            })
            as Map<String, dynamic>;
    final card = (res['items'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().firstOrNull;
    return card == null ? null : RecentBook.fromItem(_cardItem(card), BookOrbitMapper.cardProgress(card));
  }
}
