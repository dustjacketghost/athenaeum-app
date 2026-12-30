import 'package:absorb/services/player_settings.dart';
import 'package:absorb/stacks/messages/screen_reader.dart';
import 'package:absorb/stacks/messages/top_message.dart';
import 'package:absorb/widgets/overlay_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BuildContext page;
  final theme = ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.red, brightness: Brightness.dark));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 917);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(top: 60);
    tester.view.padding = const FakeViewPadding(top: 60);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: Scaffold(body: Builder(builder: (c) {
        page = c;
        return const SizedBox.expand();
      })),
    ));
  }

  Future<void> settle(WidgetTester tester) => tester.pump(const Duration(milliseconds: 400));

  testWidgets('sits just under the status bar in the app font, then leaves', (tester) async {
    await open(tester);
    showOverlayToast(page, 'Bookmark added', icon: Icons.check_rounded);
    await tester.pump();
    await settle(tester);
    expect(tester.getTopLeft(find.byType(MessagePill)).dy, 68);
    final text = tester.renderObject<RenderBox>(find.text('Bookmark added'));
    expect(text.size.height, lessThan(30));
    final style = tester.widget<RichText>(
        find.descendant(of: find.text('Bookmark added'), matching: find.byType(RichText))).text.style!;
    expect(style.fontFamily, theme.textTheme.bodyMedium!.fontFamily);
    expect(style.decoration, isNot(TextDecoration.underline));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byType(MessagePill), findsNothing);
  });

  testWidgets('a problem gets the error color', (tester) async {
    await open(tester);
    showOverlayToast(page, 'Failed to update', icon: Icons.error_outline_rounded);
    await tester.pump();
    await settle(tester);
    expect(tester.widget<Icon>(find.byType(Icon)).color, theme.colorScheme.error);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('a newer message takes the place of the old one', (tester) async {
    await open(tester);
    showOverlayToast(page, 'One');
    await tester.pump();
    showOverlayToast(page, 'Two');
    await tester.pump();
    await settle(tester);
    expect(find.text('One'), findsNothing);
    expect(find.text('Two'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('Undo runs once and closes the message', (tester) async {
    await open(tester);
    var undone = 0;
    showOffer(Navigator.of(page), 'Moved your spot', action: 'Undo', onTap: () => undone++);
    await tester.pump();
    await settle(tester);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(undone, 1);
    expect(find.byType(MessagePill), findsNothing);
  });

  testWidgets('Undo still counts while the message is leaving', (tester) async {
    await open(tester);
    var undone = 0;
    showOffer(Navigator.of(page), 'Moved your spot', action: 'Undo', onTap: () => undone++);
    await tester.pump();
    await settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.byType(MessagePill), findsNothing);
  });

  /// The screen is being read; [reader] is what the phone says about a screen reader.
  void screenIsRead(WidgetTester tester, bool? Function() reader) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ScreenReader.channel, (_) async => reader());
    addTearDown(() => messenger.setMockMethodCallHandler(ScreenReader.channel, null));
  }

  testWidgets('an action waits for a screen reader, and where the phone cannot say', (tester) async {
    screenIsRead(tester, () => null);
    await open(tester);
    showOffer(Navigator.of(page), 'Moved your spot', action: 'Undo', onTap: () {});
    await tester.pump();
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.byType(MessagePill), findsNothing);
  });

  testWidgets('an action leaves by itself when only another app reads the screen', (tester) async {
    var reader = false;
    screenIsRead(tester, () => reader);
    await open(tester);

    Future<void> offer() async {
      showOffer(Navigator.of(page), 'Unfollowed Ada Lin', action: 'Undo', onTap: () {});
      await tester.pump();
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
    }

    await offer();
    expect(find.byType(MessagePill), findsNothing);
    reader = true;
    await offer();
    expect(find.byType(MessagePill), findsOneWidget);
  });

  testWidgets('swiping up puts it away without running its action', (tester) async {
    await open(tester);
    var opened = 0;
    showOverlayToast(page, 'Tap to open', onTap: () => opened++);
    await tester.pump();
    await settle(tester);
    await tester.fling(find.byType(MessagePill), const Offset(0, -40), 600);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byType(MessagePill), findsNothing);
    expect(opened, 0);
  });

  testWidgets('a long message wraps and stays up longer', (tester) async {
    await open(tester);
    final long = 'The server could not be reached. ' * 3;
    showOverlayToast(page, long, icon: Icons.error_outline_rounded);
    await tester.pump();
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(MessagePill)).width, lessThanOrEqualTo(380));
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(MessagePill), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byType(MessagePill), findsNothing);
  });

  testWidgets('a live message changes in place until dismissed', (tester) async {
    await open(tester);
    final live = LiveOverlayToast.show(page, '200')!;
    await tester.pump(const Duration(seconds: 9));
    live.update('250');
    await tester.pump();
    expect(find.text('250'), findsOneWidget);
    live.dismiss();
    await tester.pump();
    expect(find.byType(MessagePill), findsNothing);
  });

  testWidgets('e-ink shows it at once, outlined and flat', (tester) async {
    PlayerSettings.einkMode = true;
    addTearDown(() => PlayerSettings.einkMode = false);
    await open(tester);
    showOverlayToast(page, 'Saved');
    await tester.pump();
    expect(tester.getTopLeft(find.byType(MessagePill)).dy, 68);
    final box = tester.widget<Material>(
        find.descendant(of: find.byType(MessagePill), matching: find.byType(Material)));
    expect(box.elevation, 0);
    expect((box.shape! as RoundedRectangleBorder).side.color, theme.colorScheme.onSurface);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
