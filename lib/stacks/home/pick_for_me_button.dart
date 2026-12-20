// Athenaeum: the Library's Pick for Me button. It opens the same picks as the
// Home widget (the server's Pick for Me card) in a sheet, one book at a time.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import 'dashboard_prefs.dart';
import 'dashboard_tiles.dart';
import 'dashboard_view.dart';
import 'dashboard_widgets.dart';

/// Shown on a BookOrbit server only, for book libraries.
class StacksPickForMeButton extends StatelessWidget {
  const StacksPickForMeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final api = auth.apiService;
    if (api is! BookOrbitApiService) return const SizedBox.shrink();
    return IconButton(
      key: const Key('library-pick-for-me'),
      tooltip: 'Pick for Me',
      onPressed: () => showPickForMeSheet(context, DashboardSource.of(api, cacheScope: stacksHomeScope(auth))),
      icon: const Icon(LucideIcons.dices),
    );
  }
}

Future<void> showPickForMeSheet(BuildContext context, DashboardSource source) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: PickForMeSheet(
            source: source,
            onOpen: (bookId) {
              Navigator.of(sheet).pop();
              source.openBook?.call(context, bookId);
            },
            onStart: (book, prefer) {
              Navigator.of(sheet).pop();
              final start = source.startBook;
              start == null ? source.openBook?.call(context, book.book.bookId) : start(context, book, prefer: prefer);
            },
          ),
        ),
      ),
    );

class PickForMeSheet extends StatefulWidget {
  final DashboardSource source;
  final ValueChanged<int> onOpen;
  final void Function(PickForMeBook book, StartWay? prefer) onStart;
  const PickForMeSheet({super.key, required this.source, required this.onOpen, required this.onStart});

  @override
  State<PickForMeSheet> createState() => _PickForMeSheetState();
}

class _PickForMeSheetState extends State<PickForMeSheet> {
  late Future<DashboardWidgetResult?> _answer = _load();

  Future<DashboardWidgetResult?> _load() async {
    final answer = await widget.source.load(const ['pick-for-me']);
    return parseDashboardWidgets(answer)[DashboardWidgetType.pickForMe];
  }

  void _retry() {
    final next = _load();
    setState(() {
      _answer = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final meta = dashboardWidgetMeta(DashboardWidgetType.pickForMe);
    Widget note(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(text, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        );
    return Column(
      key: const Key('pick-for-me-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(meta.icon, size: 16, color: cs.primary),
          const SizedBox(width: 8),
          Text(meta.name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface)),
        ]),
        const SizedBox(height: 14),
        FutureBuilder<DashboardWidgetResult?>(
          future: _answer,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
            }
            final result = snap.data;
            if (result != null && result.unsupported) return note('Needs the latest website update');
            final data = result?.data;
            if (snap.hasError || result == null || result.failed || data is! PickForMeData) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                note('Could not load'),
                TextButton(onPressed: _retry, child: const Text('Try again')),
              ]);
            }
            if (data.books.isEmpty) return note('Nothing on your Want to Read list to pick from.');
            return PickForMeCard(
              source: widget.source,
              books: data.books,
              size: DashboardWidgetSize.large,
              onOpen: widget.onOpen,
              onStart: widget.onStart,
            );
          },
        ),
      ],
    );
  }
}
