import 'package:flutter/material.dart';

import '../../widgets/adaptive_modal.dart';
import '../brand/title_font.dart';
import 'timeline_models.dart';

/// Narrows the Timeline. Every choice applies at once, behind the sheet.
Future<void> showTimelineFilters(
  BuildContext context, {
  required TimelineFilters filters,
  required Map<int, String> libraries,
  required ValueChanged<TimelineFilters> onChanged,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _FilterSheet(filters: filters, libraries: libraries, onChanged: onChanged),
);

class _FilterSheet extends StatefulWidget {
  final TimelineFilters filters;
  final Map<int, String> libraries;
  final ValueChanged<TimelineFilters> onChanged;
  const _FilterSheet({required this.filters, required this.libraries, required this.onChanged});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TimelineFilters _filters = widget.filters;

  void _set(TimelineFilters next) {
    setState(() => _filters = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final f = _filters;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
    );
    Widget chip(String text, bool on, VoidCallback pick) =>
        ChoiceChip(label: Text(text), selected: on, onSelected: (_) => pick());
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Filters', style: TextStyle(fontFamily: stacksTitleFont, fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                // Keeps its height, so the sheet doesn't jump.
                Visibility.maintain(
                  visible: f.active > 0,
                  child: TextButton(
                    onPressed: () => _set(f.copyWith(libraryId: () => null, medium: () => null, device: () => null)),
                    child: const Text('Clear filters'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: '', label: Text('All')),
                ButtonSegment(value: 'reading', label: Text('Read')),
                ButtonSegment(value: 'listening', label: Text('Listened')),
              ],
              selected: {f.medium ?? ''},
              onSelectionChanged: (v) => _set(f.copyWith(medium: () => v.first.isEmpty ? null : v.first)),
            ),
            if (widget.libraries.length > 1) ...[
              label('Library'),
              Wrap(
                spacing: 8,
                children: [
                  chip('All libraries', f.libraryId == null, () => _set(f.copyWith(libraryId: () => null))),
                  for (final MapEntry(:key, :value) in widget.libraries.entries)
                    chip(value, f.libraryId == key, () => _set(f.copyWith(libraryId: () => key))),
                ],
              ),
            ],
            label('Device'),
            Wrap(
              spacing: 8,
              children: [
                chip('All devices', f.device == null, () => _set(f.copyWith(device: () => null))),
                for (final MapEntry(:key, :value) in timelineDevices.entries)
                  chip(value, f.device == key, () => _set(f.copyWith(device: () => key))),
              ],
            ),
            label('Order'),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Newest first')),
                ButtonSegment(value: true, label: Text('Oldest first')),
              ],
              selected: {f.oldestFirst},
              onSelectionChanged: (v) => _set(f.copyWith(oldestFirst: v.first)),
            ),
          ],
        ),
      ),
    );
  }
}
