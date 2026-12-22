part of 'api_service.dart';

/// Athenaeum: what the library's website-style filter panel asks the server.
extension StacksFiltersApi on BookOrbitApiService {
  /// How many books of library [libraryId] [filter] matches, the live count
  /// the website shows while a filter is edited. Null when the server can't say.
  Future<int?> stacksLibraryMatchCount(String libraryId, Map<String, dynamic>? filter) async {
    try {
      final res = await _boPost('/libraries/$libraryId/books', {
        'pagination': {'page': 0, 'size': 1},
        'collapseLinked': true,
        'filter': ?filter,
      });
      return res is Map ? (res['total'] as num?)?.toInt() : null;
    } catch (e) {
      debugPrint('[BookOrbit] filter count: $e');
      return null;
    }
  }
}
