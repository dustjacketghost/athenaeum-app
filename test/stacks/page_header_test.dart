import 'package:absorb/l10n/app_localizations.dart';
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

  testWidgets('the title starts at the top of the header, with no app name over it', (tester) async {
    await tester.pumpWidget(_app(AbsorbPageHeader(
      title: 'Library',
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search))],
    )));
    expect(find.descendant(of: find.byType(AbsorbPageHeader), matching: find.byType(Text)), findsOneWidget);
    expect(tester.getTopLeft(find.text('Library')).dy, lessThan(24));
  });

  testWidgets('a greeting takes the place of the title, beside the actions', (tester) async {
    await tester.pumpWidget(_app(AbsorbPageHeader(
      title: 'Home',
      titleWidget: const Text('Good morning, Hads'),
      trailing: const Icon(Icons.cloud_off),
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search))],
    )));
    expect(find.text('Home'), findsNothing);
    final greeting = tester.getRect(find.text('Good morning, Hads'));
    final status = tester.getRect(find.byIcon(Icons.cloud_off));
    final action = tester.getRect(find.byIcon(Icons.search));
    expect(greeting.center.dy, closeTo(action.center.dy, 1));
    expect(greeting.right, lessThanOrEqualTo(status.left));
    expect(status.right, lessThanOrEqualTo(action.left));
    expect(tester.takeException(), isNull);
  });
}
