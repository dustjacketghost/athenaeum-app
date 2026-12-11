// Athenaeum: the Widgets tab of Home's Customize sheet. The same drag and eye
// rows as the shelves list, for the dashboard widgets.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dashboard_prefs.dart';
import 'dashboard_tiles.dart';
import 'dashboard_widgets.dart';

/// The choices while the sheet is open; nothing is kept until [save].
class StacksWidgetDraft {
  final DashboardPrefs prefs;
  List<DashboardWidgetType> order;
  Set<DashboardWidgetType> hidden;

  StacksWidgetDraft([DashboardPrefs? prefs])
      : prefs = prefs ?? DashboardPrefs.instance,
        order = [...(prefs ?? DashboardPrefs.instance).order],
        hidden = {...(prefs ?? DashboardPrefs.instance).hidden};

  void reset() {
    order = [...dashboardDefaultOrder];
    hidden = {...dashboardDefaultHidden};
  }

  Future<void> save() => prefs.save(order, hidden);
}

class StacksCustomizeTabs extends StatelessWidget {
  /// 0 is Widgets, 1 is Shelves.
  final int tab;
  final ValueChanged<int> onChanged;
  const StacksCustomizeTabs({super.key, required this.tab, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget button(int index, String label) => Expanded(
          child: GestureDetector(
            key: Key('customize-tab-$index'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(index),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tab == index ? cs.primary.withValues(alpha: 0.2) : null, borderRadius: BorderRadius.circular(8)),
              child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tab == index ? cs.primary : cs.onSurfaceVariant)),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(10)),
      child: Row(children: [button(0, 'Widgets'), button(1, 'Shelves')]),
    );
  }
}

class StacksWidgetCustomizeList extends StatefulWidget {
  final StacksWidgetDraft draft;
  final ScrollController? scrollController;
  const StacksWidgetCustomizeList({super.key, required this.draft, this.scrollController});

  @override
  State<StacksWidgetCustomizeList> createState() => _StacksWidgetCustomizeListState();
}

class _StacksWidgetCustomizeListState extends State<StacksWidgetCustomizeList> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final draft = widget.draft;
    return ReorderableListView.builder(
      scrollController: widget.scrollController,
      buildDefaultDragHandles: false,
      padding: EdgeInsets.only(top: 8, bottom: MediaQuery.of(context).padding.bottom + 8),
      itemCount: draft.order.length,
      onReorderStart: (_) => HapticFeedback.mediumImpact(),
      onReorder: (oldIndex, newIndex) => setState(() {
        if (newIndex > oldIndex) newIndex--;
        draft.order.insert(newIndex, draft.order.removeAt(oldIndex));
      }),
      itemBuilder: (context, index) {
        final type = draft.order[index];
        final meta = dashboardWidgetMeta(type);
        final isHidden = draft.hidden.contains(type);
        final faded = cs.onSurfaceVariant.withValues(alpha: 0.3);
        return Container(
          key: ValueKey(type.id),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: isHidden ? 0.02 : 0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
          ),
          child: ListTile(
            dense: true,
            leading: Icon(meta.icon, size: 18, color: isHidden ? faded : cs.onSurfaceVariant),
            title: Text(meta.name,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: isHidden ? cs.onSurface.withValues(alpha: 0.35) : cs.onSurface)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              GestureDetector(
                key: Key('customize-widget-eye-${type.id}'),
                onTap: () => setState(() => isHidden ? draft.hidden.remove(type) : draft.hidden.add(type)),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(isHidden ? LucideIcons.eyeOff : LucideIcons.eye, size: 18, color: isHidden ? faded : cs.onSurfaceVariant),
                ),
              ),
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(LucideIcons.gripVertical, size: 18, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}
