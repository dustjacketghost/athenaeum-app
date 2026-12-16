import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/stacks/layout/measured_height.dart';
import 'package:absorb/widgets/absorb_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Library header's shape: a SliverAppBar whose content is the page
/// header and a search bar, sized from what it measures.
class _Header extends StatefulWidget {
  const _Header();

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  double? _height;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          primary: false,
          automaticallyImplyLeading: false,
          toolbarHeight: _height?.ceilToDouble() ?? 112,
          flexibleSpace: ClipRect(
            key: const ValueKey('bar'),
            child: Stack(
              fit: StackFit.expand,
              children: [
                StacksMeasuredHeight(
                  onHeight: (h) => setState(() => _height = h),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AbsorbPageHeader(
                        title: 'Library',
                        actions: [
                          IconButton(
                            onPressed: () {},
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: SearchBar(key: ValueKey('search')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 2000)),
      ],
    );
  }
}

Widget _app(double textScale) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: const Scaffold(body: _Header()),
);

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(411, 900);
    view.devicePixelRatio = 1;
  });
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('the whole search bar shows at text size $scale', (
      tester,
    ) async {
      await tester.pumpWidget(_app(scale));
      await tester.pump();
      final bar = tester.getRect(find.byKey(const ValueKey('bar')));
      final search = tester.getRect(find.byKey(const ValueKey('search')));
      expect(search.height, greaterThan(0));
      expect(search.bottom, lessThanOrEqualTo(bar.bottom));
      expect(bar.bottom - search.bottom, lessThan(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reports nothing without a listener and keeps the given size', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            height: 40,
            width: 100,
            child: StacksMeasuredHeight(
              key: ValueKey('m'),
              onHeight: null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [SizedBox(height: 70)],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('m'))).height, 40);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sizes to nothing without a child', (tester) async {
    await tester.pumpWidget(
      const Center(
        child: StacksMeasuredHeight(key: ValueKey('m'), onHeight: null),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('m'))), Size.zero);
  });

  testWidgets('a new listener hears the height again', (tester) async {
    final first = <double>[];
    final second = <double>[];
    Widget build(ValueChanged<double> onHeight) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topCenter,
        child: StacksMeasuredHeight(
          onHeight: onHeight,
          child: const SizedBox(height: 70, width: 10),
        ),
      ),
    );
    await tester.pumpWidget(build(first.add));
    await tester.pump();
    expect(first, [70]);
    await tester.pumpWidget(build(second.add));
    await tester.pump();
    expect(second, [70]);
    expect(first, [70]);
  });

  test('heights are kept apart for searching and browsing', () {
    var changes = 0;
    final heights = StacksHeaderHeights(onChange: () => changes++);
    final searching = heights.listenerFor(searching: true);
    final browsing = heights.listenerFor(searching: false);
    expect(heights.listenerFor(searching: true), same(searching));
    expect(heights.toolbarHeight(searching: true, filtered: false), 112);
    expect(heights.toolbarHeight(searching: false, filtered: false), 148);
    expect(heights.toolbarHeight(searching: false, filtered: true), 160);
    searching(135.4);
    searching(135.4);
    expect(changes, 1);
    expect(heights.toolbarHeight(searching: true, filtered: false), 136);
    expect(heights.toolbarHeight(searching: false, filtered: false), 148);
    browsing(171);
    expect(changes, 2);
    expect(heights.toolbarHeight(searching: false, filtered: true), 171);
    expect(heights.toolbarHeight(searching: true, filtered: false), 136);
  });
}
