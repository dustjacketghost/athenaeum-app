part of 'api_service.dart';

/// Athenaeum: the books a "Book unavailable" notification names.
extension StacksUnavailableBooksApi on BookOrbitApiService {
  /// How each of [ids] is doing now, leaving out those no longer in the
  /// library. Null when the server could not say.
  Future<List<UnavailableBook>?> stacksUnavailableBooks(List<int> ids) async {
    try {
      final res = await _boGet('/maintenance/unavailable-books', {'ids': ids.join(',')});
      final items = res is Map ? res['items'] : null;
      if (items is! List) return null;
      return [for (final j in items.whereType<Map<String, dynamic>>()) ?UnavailableBook.fromJson(j)];
    } catch (e) {
      debugPrint('[Stacks] unavailable books: $e');
      return null;
    }
  }

  /// Removes those of [ids] that are still missing from disk. The server looks
  /// again first and keeps any it finds. Null when it could not.
  Future<({int removed, int stillOnDisk})?> stacksRemoveUnavailableBooks(List<int> ids) async {
    try {
      final res = await _boPost('/maintenance/missing-resources/books/clean', {'bookIds': ids});
      if (res is! Map) return null;
      return (
        removed: (res['cleaned'] as num?)?.toInt() ?? 0,
        stillOnDisk: (res['stillOnDisk'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      debugPrint('[Stacks] remove unavailable books: $e');
      return null;
    }
  }

  /// Drops what the app keeps about books that left the library.
  void stacksForgetBooks(Iterable<int> ids) {
    for (final id in ids) {
      final k = _key('$id');
      BookOrbitApiService._details.remove(k);
      BookOrbitApiService._detailAt.remove(k);
      BookOrbitApiService._manifests.remove(k);
      BookOrbitApiService._manifestAt.remove(k);
      SocketService().emitLocalItemRemoved({'id': '$id'});
    }
    BookOrbitApiService._recent.removeWhere((key, _) => key.startsWith('personalized:'));
  }
}
