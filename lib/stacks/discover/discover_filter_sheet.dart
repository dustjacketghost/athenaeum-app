import 'dart:async';

import 'package:flutter/material.dart';

import '../rating/cover_rating_pill.dart' show RatingMemory;
import 'discover.dart';
import 'discover_covers.dart' show SiteLogo;
import 'discover_env.dart';

/// "8.5+", or "Audible 8.5+, Goodreads 8.0+" with both sites on.
String ratingFilterLabel(DiscoverFilters filters, List<String> sources) {
  final scale = RatingMemory.scale.value;
  final least = filters.cutoffs(sources);
  if (least.isEmpty) return 'Any rating';
  return [
    for (final e in least.entries) '${sources.length > 1 ? '${discoverSourceName(e.key)} ' : ''}${scale.site(e.value)}+',
  ].join(', ');
}

/// The lowest rating to show, per site.
Future<void> showDiscoverRatingSheet(BuildContext context, DiscoverEnv env) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([env.store, RatingMemory.scale]),
        builder: (context, _) => _RatingSheet(env: env),
      ),
    );

class _RatingSheet extends StatelessWidget {
  final DiscoverEnv env;
  const _RatingSheet({required this.env});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = env.store;
    final filters = store.filters;
    final sources = store.sources;
    final scale = RatingMemory.scale.value;
    void set(DiscoverFilters next) => store.setFilters(next);
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        const DiscoverSheetTitle('Minimum rating'),
        for (final s in sources) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Row(children: [
              SiteLogo(s, icons: env.icons, size: 16),
              const SizedBox(width: 8),
              Expanded(child: Text(discoverSourceName(s), style: const TextStyle(fontWeight: FontWeight.w600))),
              Text((filters.minRatings[s] ?? 0) > 0 ? '${scale.site(filters.minRatings[s]!)}+' : 'Any',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(tickMarkShape: SliderTickMarkShape.noTickMark),
              child: Slider(
                max: 5,
                // A tenth of a point on the reader's own scale.
                divisions: scale.max * 10,
                value: (filters.minRatings[s] ?? 0).clamp(0, 5),
                semanticFormatterCallback: (v) => v == 0 ? 'Any rating' : '${scale.site(v)} and up',
                onChanged: (v) => set(filters.copyWith(minRatings: {...filters.minRatings, s: v})),
              ),
            ),
          ),
        ],
        if (sources.length > 1)
          RadioGroup<String>(
            groupValue: filters.match,
            onChanged: (v) => set(filters.copyWith(match: v)),
            child: Column(children: [
              for (final e in ratingMatchModes.entries)
                RadioListTile<String>(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    dense: true,
                    value: e.key,
                    title: Text(e.value, style: const TextStyle(fontSize: 14.5))),
            ]),
          ),
        const SizedBox(height: 12),
      ]),
    );
  }
}

Future<void> showDiscoverFormatSheet(BuildContext context, DiscoverEnv env) async {
  final now = env.store.filters.format;
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheet) => RadioGroup<String>(
      groupValue: now,
      onChanged: (v) => Navigator.pop(sheet, v),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const DiscoverSheetTitle('Format'),
        for (final e in discoverFormats.entries)
          RadioListTile<String>(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12), value: e.key, title: Text(e.value)),
        const SizedBox(height: 12),
      ]),
    ),
  );
  if (picked != null) env.store.setFilters(env.store.filters.copyWith(format: picked));
}

const discoverFormats = {'all': 'All formats', 'audio': 'Audiobooks', 'book': 'Books'};
