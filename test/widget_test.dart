import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import 'fakes/fake_services.dart';

void main() {
  testWidgets('Articulation app boots to splash screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
        child: const LexivoraApp(),
      ),
    );

    expect(find.text('Articulation'), findsOneWidget);
    expect(find.text('English Vocabulary & Speaking Practice'), findsOneWidget);

    // Flush the splash timer cleanly before ending the test.
    await tester.pump(AppMotion.splashDelay);
    await tester.pumpAndSettle();
  });
}
