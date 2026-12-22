import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/screens/smart_scope_editor_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart' show RatingMemory;
import 'package:absorb/stacks/rating/personal_rating.dart' show RatingScale;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthProvider {
  @override
  final ApiService apiService = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient(
        (_) async => http.Response('[]', 200, headers: {'content-type': 'application/json'})),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the rule builder takes a site rating out of 10 and hands it back out of 5', (tester) async {
    addTearDown(RatingMemory.reset);
    RatingMemory.rememberScale(RatingScale.tenPoint);
    late BuildContext ctx;
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _SignedIn(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ),
    ));
    final edited = SmartScopeEditorScreen.editFilter(ctx, {
      'type': 'group',
      'join': 'AND',
      'rules': [
        {'type': 'rule', 'field': 'communityRating', 'operator': 'gte', 'value': 4, 'provider': 'any'},
      ],
    });
    await tester.pumpAndSettle();

    final box = find.widgetWithText(TextFormField, '8');
    expect(box, findsOneWidget);
    expect(find.text('/10'), findsOneWidget);
    await tester.enterText(box, '7.5');
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    final rules = (await edited)!['rules'] as List;
    expect((rules.single as Map)['value'], 3.75);
  });
}
