import 'dart:async';

import '../../services/api_service.dart';
import '../taxonomy/age_groups.dart';
import 'filter_fields.dart';

/// What the filter panel needs from the server, behind one face so tests can
/// answer it without one.
abstract class FilterPanelData {
  /// Names matching [query] for a list field ([source] as in GET /metadata/<source>).
  Future<List<String>> search(String source, String query);

  /// Books the filter matches; null when it can't be counted.
  Future<int?> matchCount(Map<String, dynamic>? group);

  Future<List<CustomFilterField>> customFields();
  Future<bool> cawpileEnabled();
  Future<List<String>> libraryNames();

  /// Makes sure the age group names are known (AgeGroupMemory).
  Future<void> loadAgeGroups();
}

class BookOrbitFilterData implements FilterPanelData {
  BookOrbitFilterData(this.api, this.libraryId);

  final BookOrbitApiService api;
  final String? libraryId;

  @override
  Future<List<String>> search(String source, String query) => api.metadataSuggestions(source, query);

  @override
  Future<int?> matchCount(Map<String, dynamic>? group) async {
    final id = libraryId;
    if (id == null) return null;
    return api.stacksLibraryMatchCount(id, group);
  }

  @override
  Future<List<CustomFilterField>> customFields() async => [
        for (final f in await api.customMetadataFields())
          CustomFilterField(f['key'] ?? '', f['label'] ?? '', f['type'] ?? 'text'),
      ];

  @override
  Future<bool> cawpileEnabled() async {
    try {
      return await api.stacksCawpileEnabled();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<String>> libraryNames() => api.libraryNames();

  @override
  Future<void> loadAgeGroups() => AgeGroupMemory.ensureLoaded(api);
}
