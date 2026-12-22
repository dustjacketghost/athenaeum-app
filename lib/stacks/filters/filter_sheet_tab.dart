import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import 'filter_data.dart';
import 'filter_panel.dart';
import 'filter_rules.dart';

/// What the library's Sort and Filter sheet hands the BookOrbit filter panel.
class StacksFilterTabArgs {
  const StacksFilterTabArgs({
    required this.libraryId,
    required this.currentFilter,
    required this.onRulesChanged,
    required this.onDone,
    this.genre,
    this.tag,
    this.filterValue,
    this.filterValueLabel,
    this.missingMetadata,
    this.onAdvanced,
    this.showExplicit = true,
    this.showDownloaded = true,
    this.suggestions = const {},
  });

  final String? libraryId;

  /// The library's filter as its enum name ('rules' for the panel's own).
  final String currentFilter;
  final String? genre;
  final String? tag;
  final String? filterValue;
  final String? filterValueLabel;
  final String? missingMetadata;

  /// The filter as JSON, or null once it is cleared.
  final ValueChanged<String?> onRulesChanged;
  final VoidCallback onDone;
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic>? group)? onAdvanced;
  final bool showExplicit;
  final bool showDownloaded;
  final Map<String, List<String>> suggestions;

  /// The filter the panel starts from: the panel's own, or the rules a
  /// filter picked elsewhere (a genre chip, a series) stands for.
  Map<String, dynamic>? get initialGroup {
    if (currentFilter == 'rules') return decodeFilterGroup(filterValue);
    final rules = legacyFilterRules(
      filter: currentFilter,
      genre: genre,
      tag: tag,
      value: filterValue,
      label: filterValueLabel,
      missing: missingMetadata,
    );
    return rules.isEmpty ? null : {...emptyGroup(), 'rules': rules};
  }
}

Widget buildStacksFilterTab(BuildContext context, StacksFilterTabArgs args) {
  final api = context.read<AuthProvider>().apiService;
  return StacksFilterPanel(
    initialGroup: args.initialGroup,
    data: api is BookOrbitApiService ? BookOrbitFilterData(api, args.libraryId) : null,
    onChanged: (group) => args.onRulesChanged(encodeFilterGroup(group)),
    onDone: args.onDone,
    onAdvanced: args.onAdvanced,
    showExplicit: args.showExplicit,
    showDownloaded: args.showDownloaded,
    suggestions: args.suggestions,
  );
}
