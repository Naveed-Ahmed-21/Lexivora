import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/services/firebase_initializer.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/auth/domain/auth_repository.dart';
import 'package:lexivora/features/settings/domain/app_info.dart';
import 'package:lexivora/features/settings/presentation/about_screen.dart';
import 'package:lexivora/features/settings/presentation/privacy_policy_screen.dart';
import 'package:lexivora/features/settings/presentation/profile_screen.dart';
import 'package:lexivora/features/settings/presentation/settings_screen.dart';
import 'package:lexivora/features/settings/presentation/terms_screen.dart';
import 'package:lexivora/features/sync/application/sync_providers.dart';
import 'package:lexivora/features/sync/data/firestore_sync_repository.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _TestAuthRepository implements AuthRepository {
  _TestAuthRepository({this.initialUser}) : _user = initialUser;

  final AuthUserProfile? initialUser;
  AuthUserProfile? _user;
  final _controller = StreamController<AuthUserProfile?>.broadcast();
  String? updatedName;
  int signOutCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => _controller.stream;

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthUserProfile(uid: 'secret_internal_uid_999', email: email);
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async => signInWithEmail(email: email, password: password);

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _user = null;
    _controller.add(null);
  }

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async {
    updatedName = displayName;
    if (_user == null) return null;
    _user = AuthUserProfile(
      uid: _user!.uid,
      email: _user!.email,
      displayName: displayName,
    );
    _controller.add(_user);
    return _user;
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => null;

  Future<void> dispose() => _controller.close();
}

GoRouter _settingsRouter() {
  return GoRouter(
    initialLocation: AppRoutes.settings,
    routes: [
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (_, _) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacyPolicy,
        builder: (_, _) => const PrivacyPolicyScreen(),
      ),
      GoRoute(path: AppRoutes.terms, builder: (_, _) => const TermsScreen()),
      GoRoute(path: AppRoutes.about, builder: (_, _) => const AboutScreen()),
      GoRoute(
        path: AppRoutes.account,
        builder: (_, _) => const Scaffold(body: Text('Account stub')),
      ),
    ],
  );
}

void main() {
  group('SettingsScreen', () {
    testWidgets('renders real sections in guest mode without fake toggles', (
      tester,
    ) async {
      final router = _settingsRouter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            firebaseStatusProvider.overrideWithValue(
              FirebaseInitStatus.missingConfig,
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Account & cloud sync'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('About Articulation'), 200);
      await tester.pumpAndSettle();

      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Terms and Conditions'), findsOneWidget);
      expect(find.text('Open-source licenses'), findsNothing);
      expect(find.text('AI practice settings'), findsNothing);
      expect(find.text('Speaking practice'), findsNothing);
      expect(find.text('Legal notices'), findsOneWidget);
      expect(find.text('About Articulation'), findsOneWidget);
      expect(find.text(AppInfo.versionLabel), findsOneWidget);

      // Must not display unimplemented fake switches.
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('navigates to Privacy, Terms, About, Licenses, and back', (
      tester,
    ) async {
      final router = _settingsRouter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Profile and go back
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Learning summary'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);

      // Open Privacy Policy and go back
      await tester.scrollUntilVisible(find.text('Privacy Policy'), 200);
      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('1. Overview'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Cloudflare Workers'),
        250,
      );
      expect(find.textContaining('Cloudflare Workers'), findsOneWidget);
      expect(find.textContaining('Groq'), findsOneWidget);
      expect(find.textContaining('Raw audio is not uploaded'), findsOneWidget);
      expect(find.textContaining('AI_ENABLED=false'), findsNothing);
      expect(find.textContaining('OpenAI'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      // Open Terms and Conditions and go back
      await tester.tap(find.text('Terms and Conditions'));
      await tester.pumpAndSettle();
      expect(find.text('1. Notice'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Naveed Ahmed K'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('Naveed Ahmed K'), findsOneWidget);
      expect(find.textContaining('naveedahmedk06@gmail.com'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      // Open About and go back
      await tester.tap(find.text('About Articulation'));
      await tester.pumpAndSettle();
      expect(find.text(AppInfo.tagline), findsOneWidget);
      expect(find.textContaining('Source repository'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      // Open native Legal notices page and go back
      await tester.tap(find.text('Legal notices'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
    });
  });

  group('ProfileScreen', () {
    testWidgets(
      'hides internal Firebase UID, edits display name, persists locally and remotely',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Old Name',
        );
        final authRepo = _TestAuthRepository(
          initialUser: const AuthUserProfile(
            uid: 'secret_internal_uid_999',
            email: 'learner@example.com',
            displayName: 'Old Name',
          ),
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
              firebaseStatusProvider.overrideWithValue(
                const FirebaseInitStatus(state: FirebaseInitState.configured),
              ),
              authRepositoryProvider.overrideWithValue(authRepo),
              cloudSyncRepositoryProvider.overrideWithValue(
                const UnconfiguredCloudSyncRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Old Name'), findsOneWidget);
        expect(find.text('learner@example.com'), findsOneWidget);
        expect(find.textContaining('secret_internal_uid_999'), findsNothing);

        // Edit display name
        await tester.tap(find.byTooltip('Edit display name'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField), 'Aisha Khan');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Aisha Khan'), findsOneWidget);
        expect(prefs.displayName, 'Aisha Khan');
        expect(authRepo.updatedName, 'Aisha Khan');
      },
    );

    testWidgets('shows honest empty state in guest mode on compact screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            speechRecognitionServiceProvider.overrideWithValue(
              FakeSpeechRecognitionService(),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.3),
            ),
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const ProfileScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Guest learner'), findsOneWidget);
      expect(
        find.textContaining('No learning activity recorded yet'),
        findsOneWidget,
      );
    });
  });

  group('Legal & About compact layout', () {
    testWidgets('renders Privacy, Terms, and About cleanly at 360x640', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final screen in const [
        PrivacyPolicyScreen(),
        TermsScreen(),
        AboutScreen(),
      ]) {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.light(), home: screen),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
