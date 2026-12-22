// Athenaeum: the Menu tab of Home's Customize sheet.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import 'dashboard_view.dart' show stacksHomeScope;
import 'home_menu_prefs.dart';
import 'widget_customize.dart' show StacksCustomizeRow;

class HomeMenuCustomizeList extends StatefulWidget {
  final HomeMenuDraft draft;
  final ScrollController? scrollController;
  const HomeMenuCustomizeList({super.key, required this.draft, this.scrollController});

  @override
  State<HomeMenuCustomizeList> createState() => _HomeMenuCustomizeListState();
}

class _HomeMenuCustomizeListState extends State<HomeMenuCustomizeList> {
  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider?>();
    final scope = auth == null ? null : stacksHomeScope(auth);
    if (scope != null) unawaited(widget.draft.prefs.load(scope));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.draft.prefs,
        builder: (context, _) {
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
              final entry = draft.order[index];
              return StacksCustomizeRow(
                key: ValueKey(entry.id),
                index: index,
                icon: entry.icon,
                label: entry.label,
                hidden: draft.hidden.contains(entry),
                eyeKey: Key('customize-menu-eye-${entry.id}'),
                onToggle: () => setState(() => draft.toggle(entry)),
              );
            },
          );
        },
      );
}
