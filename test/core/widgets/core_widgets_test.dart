import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/widgets/lexivora_button.dart';
import 'package:lexivora/core/widgets/lexivora_card.dart';
import 'package:lexivora/core/widgets/lexivora_progress_indicator.dart';
import 'package:lexivora/core/widgets/lexivora_text_field.dart';
import 'package:lexivora/core/widgets/state_views.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: child),
  );
}

void main() {
  group('Core reusable widgets', () {
    testWidgets(
      'LexivoraPrimaryButton triggers onPressed and disables while loading',
      (tester) async {
        var taps = 0;

        await tester.pumpWidget(
          _wrap(
            Column(
              children: [
                LexivoraPrimaryButton(
                  label: 'Continue',
                  onPressed: () => taps++,
                ),
                LexivoraPrimaryButton(
                  label: 'Saving',
                  isLoading: true,
                  onPressed: () => taps++,
                ),
              ],
            ),
          ),
        );

        await tester.tap(find.text('Continue'));
        await tester.pump();
        expect(taps, 1);

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.tap(find.byType(ElevatedButton).last);
        await tester.pump();
        expect(taps, 1);
      },
    );

    testWidgets('LexivoraSecondaryButton triggers callback', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          LexivoraSecondaryButton(
            label: 'Back',
            onPressed: () => tapped = true,
          ),
        ),
      );

      await tester.tap(find.text('Back'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('LexivoraTextField renders label and validation error', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const LexivoraTextField(
            label: 'Display name',
            hintText: 'Your first name',
            errorText: 'Enter at least 2 characters',
          ),
        ),
      );

      expect(find.text('Display name'), findsOneWidget);
      expect(find.text('Your first name'), findsOneWidget);
      expect(find.text('Enter at least 2 characters'), findsOneWidget);
    });

    testWidgets('LexivoraCard only reacts when onTap is provided', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              const LexivoraCard(child: Text('Static')),
              LexivoraCard(
                onTap: () => tapped = true,
                child: const Text('Tappable'),
              ),
            ],
          ),
        ),
      );

      expect(find.byType(InkWell), findsOneWidget);
      await tester.tap(find.text('Tappable'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('LexivoraProgressBar clamps out-of-range values', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const LexivoraProgressBar(value: 1.5)));

      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, 1.0);
    });

    testWidgets('State views render loading, empty, and error messages', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const AppLoadingView(message: 'Loading words')),
      );
      expect(find.text('Loading words'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const AppEmptyView(
            title: 'No results',
            message: 'Try another search term.',
          ),
        ),
      );
      expect(find.text('No results'), findsOneWidget);

      var retried = false;
      await tester.pumpWidget(
        _wrap(
          AppErrorView(
            message: 'Unable to load right now.',
            onRetry: () => retried = true,
          ),
        ),
      );
      expect(find.text('Unable to load right now.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(retried, isTrue);
    });
  });
}
