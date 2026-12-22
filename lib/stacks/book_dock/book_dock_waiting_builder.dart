import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import 'book_dock_waiting.dart';

/// Athenaeum: draws a way into Book Dock with the number of files waiting,
/// null until the server has said. Takes no room for an account without Book
/// Dock. Asks again whenever it comes on screen, such as on a change of tab.
class BookDockWaitingBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, int? count) builder;
  const BookDockWaitingBuilder({super.key, required this.builder});

  @override
  State<BookDockWaitingBuilder> createState() => _BookDockWaitingBuilderState();
}

class _BookDockWaitingBuilderState extends State<BookDockWaitingBuilder> {
  Object? _askedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = context.watch<AuthProvider>().apiService;
    final asking = Visibility.of(context) ? api : null;
    if (identical(asking, _askedFor)) return;
    _askedFor = asking;
    if (asking == null) return;
    // The answer can come at once, and this is the middle of a build.
    WidgetsBinding.instance.addPostFrameCallback((_) => BookDockWaiting.refresh(asking));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: BookDockWaiting.state,
    builder: (context, state, _) => state.available ? widget.builder(context, state.count) : const SizedBox.shrink(),
  );
}

/// "12 waiting", "Nothing waiting", or empty until the count is known.
String bookDockWaitingText(int? count) => switch (count) {
  null => '',
  0 => 'Nothing waiting',
  _ => '$count waiting',
};
