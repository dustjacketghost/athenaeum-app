import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/stacks/brand/brand_line.dart';
import 'package:absorb/widgets/absorb_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: ListView(children: [child])),
    );

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(400, 800);
    view.devicePixelRatio = 1;
  });
  tearDown(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('on a phone the app name sits over the page title', (tester) async {
    await tester.pumpWidget(_app(AbsorbPageHeader(
      title: 'Library',
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search))],
    )));
    expect(find.byType(StacksBrandLine), findsOneWidget);
    final brand = tester.getRect(find.byType(StacksBrandLine));
    final title = tester.getRect(find.text('Library'));
    expect(brand.bottom, lessThanOrEqualTo(title.top));
    expect(brand.left, title.left);
  });

  testWidgets('with a greeting the app name sits beside the actions', (tester) async {
    await tester.pumpWidget(_app(AbsorbPageHeader(
      title: 'Home',
      titleWidget: const Text('Good morning, Hads'),
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search))],
    )));
    expect(find.byType(StacksBrandLine), findsOneWidget);
    expect(find.text('Home'), findsNothing);
    final brand = tester.getRect(find.byType(StacksBrandLine));
    final greeting = tester.getRect(find.text('Good morning, Hads'));
    final action = tester.getRect(find.byIcon(Icons.search));
    expect(brand.bottom, lessThanOrEqualTo(greeting.top));
    expect(brand.right, lessThan(action.left));
    expect(tester.takeException(), isNull);
  });
}
