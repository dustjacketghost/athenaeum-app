import 'package:flutter/material.dart';

import 'age_groups.dart';
import 'taxonomy_widgets.dart';

/// The editor's Age group field: one chip per age group plus None, like the
/// website's Age group box. Shows nothing until the list has loaded.
class AgeGroupChooser extends StatelessWidget {
  const AgeGroupChooser({super.key, required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return ValueListenableBuilder<List<AgeGroup>>(
      valueListenable: AgeGroupMemory.groups,
      builder: (context, groups, _) {
        if (groups.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Age group', style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final group in groups)
                ChoiceChip(
                  key: ValueKey('age-group-choice-${group.id}'),
                  avatar: TaxonomyIcon(
                    icon: group.icon,
                    size: 16,
                    color: value == group.id ? cs.onSecondaryContainer : cs.onSurfaceVariant,
                  ),
                  label: Text(group.ages == null || group.ages!.isEmpty ? group.name : '${group.name} (${group.ages})'),
                  selected: value == group.id,
                  showCheckmark: false,
                  onSelected: (on) => onChanged(on ? group.id : null),
                ),
              ChoiceChip(
                key: const ValueKey('age-group-choice-none'),
                label: const Text('None'),
                selected: value == null,
                showCheckmark: false,
                onSelected: (_) => onChanged(null),
              ),
            ]),
          ]),
        );
      },
    );
  }
}
