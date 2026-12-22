// Athenaeum: the Widgets tab of Home's Customize sheet. The same drag and eye
// rows as the shelves list, for the dashboard widgets, plus each one's size.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import 'dashboard_prefs.dart';
import 'dashboard_tiles.dart';
import 'dashboard_view.dart' show stacksHomeScope;
import 'dashboard_widgets.dart';

/// The choices while the sheet is open; nothing is kept until [save].
/// Until the first change it follows the saved choices, so a sheet opened
/// before they were read cannot write stale ones back over them.
class StacksWidgetDraft {
  final DashboardPrefs prefs;
  List<DashboardWidgetType>? _order;
  Set<DashboardWidgetType>? _hidden;
  Map<DashboardWidgetType, DashboardWidgetSize>? _sizes;

  StacksWidgetDraft([DashboardPrefs? prefs]) : prefs = prefs ?? DashboardPrefs.instance;

  bool get changed => _order != null;
  List<DashboardWidgetType> get order => List.unmodifiable(_order ?? prefs.order);
  Set<DashboardWidgetType> get hidden => Set.unmodifiable(_hidden ?? prefs.hidden);
  DashboardWidgetSize sizeOf(DashboardWidgetType type) =>
      _sizes == null ? prefs.sizeOf(type) : _sizes![type] ?? DashboardWidgetSize.small;

  void _begin() {
    _order ??= [...prefs.order];
    _hidden ??= {...prefs.hidden};
    _sizes ??= {...prefs.sizes};
  }

  void resize(DashboardWidgetType type, DashboardWidgetSize size) {
    _begin();
    _sizes![type] = size;
  }

  void move(int from, int to) {
    _begin();
    _order!.insert(to, _order!.removeAt(from));
  }

  void toggle(DashboardWidgetType type) {
    _begin();
    if (!_hidden!.remove(type)) _hidden!.add(type);
  }

  void reset() {
    _order = [...dashboardDefaultOrder];
    _hidden = {...dashboardDefaultHidden};
    _sizes = {};
  }

  Future<void> save() async {
    if (changed) await prefs.save(_order!, _hidden!, sizes: _sizes);
  }
}

class StacksCustomizeTabs extends StatelessWidget {
  /// 0 is Widgets, 1 is Shelves, 2 is Menu.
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
      child: Row(children: [button(0, 'Widgets'), button(1, 'Shelves'), button(2, 'Menu')]),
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
  void initState() {
    super.initState();
    final prefs = widget.draft.prefs;
    prefs.addListener(_onPrefs);
    // Home reads the choices only once its shelves have loaded; the sheet can open sooner.
    final auth = context.read<AuthProvider?>();
    final scope = auth == null ? null : stacksHomeScope(auth);
    if (scope != null) unawaited(prefs.load(scope));
  }

  @override
  void dispose() {
    widget.draft.prefs.removeListener(_onPrefs);
    super.dispose();
  }

  void _onPrefs() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return ReorderableListView.builder(
      scrollController: widget.scrollController,
      buildDefaultDragHandles: false,
      padding: EdgeInsets.only(top: 8, bottom: MediaQuery.of(context).padding.bottom + 8),
      itemCount: draft.order.length,
      onReorderStart: (_) => HapticFeedback.mediumImpact(),
      onReorder: (oldIndex, newIndex) => setState(() {
        if (newIndex > oldIndex) newIndex--;
        draft.move(oldIndex, newIndex);
      }),
      itemBuilder: (context, index) {
        final type = draft.order[index];
        final meta = dashboardWidgetMeta(type);
        final isHidden = draft.hidden.contains(type);
        return StacksCustomizeRow(
          key: ValueKey(type.id),
          index: index,
          icon: meta.icon,
          label: meta.name,
          hidden: isHidden,
          eyeKey: Key('customize-widget-eye-${type.id}'),
          onToggle: () => setState(() => draft.toggle(type)),
          extra: dashboardWidgetResizable(type)
              ? _SizeButton(
                  key: Key('customize-widget-size-${type.id}'),
                  size: draft.sizeOf(type),
                  faded: isHidden,
                  onChanged: (size) => setState(() => draft.resize(type, size)),
                )
              : null,
        );
      },
    );
  }
}

/// One entry of a Customize Home list: an eye to hide it, a handle to drag it.
class StacksCustomizeRow extends StatelessWidget {
  final int index;
  final IconData icon;
  final String label;
  final bool hidden;
  final Key eyeKey;
  final VoidCallback onToggle;
  final Widget? extra;
  const StacksCustomizeRow({
    super.key,
    required this.index,
    required this.icon,
    required this.label,
    required this.hidden,
    required this.eyeKey,
    required this.onToggle,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final iconColor = hidden ? cs.onSurfaceVariant.withValues(alpha: 0.3) : cs.onSurfaceVariant;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: hidden ? 0.02 : 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: ListTile(
        dense: true,
        leading: Icon(icon, size: 18, color: iconColor),
        title: Text(label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: hidden ? cs.onSurface.withValues(alpha: 0.35) : cs.onSurface)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          ?extra,
          GestureDetector(
            key: eyeKey,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(hidden ? LucideIcons.eyeOff : LucideIcons.eye, size: 18, color: iconColor),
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
  }
}

/// The row's size, as a small chip that opens the three choices.
class _SizeButton extends StatelessWidget {
  final DashboardWidgetSize size;
  final bool faded;
  final ValueChanged<DashboardWidgetSize> onChanged;
  const _SizeButton({super.key, required this.size, required this.faded, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopupMenuButton<DashboardWidgetSize>(
      tooltip: 'Widget size',
      initialValue: size,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final s in DashboardWidgetSize.values)
          PopupMenuItem(
            key: Key('customize-size-option-${s.id}'),
            value: s,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              Text(s.note, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
            ]),
          ),
      ],
      child: Container(
        margin: const EdgeInsets.only(right: 2),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: faded ? 0.05 : 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(size.label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.primary.withValues(alpha: faded ? 0.4 : 1))),
      ),
    );
  }
}
