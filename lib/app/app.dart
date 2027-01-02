import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/services/tts_service.dart';
import '../features/notifications/application/notification_providers.dart';
import '../features/sync/application/auto_sync_controller.dart';
import '../shared/providers/app_providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// Root widget for the Lexivora application.
class LexivoraApp extends ConsumerStatefulWidget {
  const LexivoraApp({super.key});

  @override
  ConsumerState<LexivoraApp> createState() => _LexivoraAppState();
}

class _LexivoraAppState extends ConsumerState<LexivoraApp>
    with WidgetsBindingObserver {
  GoRouter? _observedRouter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Pre-initialize TTS and local notification reconciliation in the
    // background after the first frame without blocking startup or prompting
    // for notification permissions on launch.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tts = ref.read(ttsServiceProvider);
      if (tts is FlutterTtsService) {
        unawaited(tts.warmUp());
      }
      unawaited(
        ref
            .read(notificationControllerProvider.notifier)
            .initializeAndReconcile(),
      );
      _tryNavigatePendingNotification();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        ref
            .read(notificationControllerProvider.notifier)
            .refreshPermissionAndReconcile(),
      );
      unawaited(ref.read(autoSyncProvider.notifier).syncOnResume());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(ref.read(autoSyncProvider.notifier).flushPendingSync());
    }
  }

  void _onRouterChanged() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tryNavigatePendingNotification();
    });
  }

  void _tryNavigatePendingNotification() {
    if (!mounted) return;
    final pendingRoute = ref.read(pendingNotificationRouteProvider);
    if (pendingRoute == null) return;

    final router = ref.read(appRouterProvider);
    final config = router.routerDelegate.currentConfiguration;
    final currentPath = config.matches.isNotEmpty
        ? config.last.matchedLocation
        : config.uri.path;
    // Wait until splash/auth/onboarding completes before routing a cold-start
    // notification tap so the user is never dropped past onboarding or auth.
    if (currentPath == AppRoutes.splash ||
        currentPath == AppRoutes.authEntry ||
        currentPath == AppRoutes.onboarding) {
      return;
    }

    ref.read(pendingNotificationRouteProvider.notifier).clear();
    if (currentPath == pendingRoute && !router.canPop()) return;

    if (pendingRoute == AppRoutes.today ||
        pendingRoute == AppRoutes.vocabulary ||
        pendingRoute == AppRoutes.practice) {
      router.go(pendingRoute);
    } else {
      router.push(pendingRoute);
    }
  }

  @override
  void dispose() {
    _observedRouter?.routerDelegate.removeListener(_onRouterChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    if (!identical(_observedRouter, router)) {
      _observedRouter?.routerDelegate.removeListener(_onRouterChanged);
      _observedRouter = router;
      router.routerDelegate.addListener(_onRouterChanged);
    }

    ref.listen<String?>(pendingNotificationRouteProvider, (_, next) {
      if (next != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryNavigatePendingNotification();
        });
      }
    });
    // Keep authenticated background cloud sync alive across tab navigation
    // without rebuilding MaterialApp.router on sync status transitions.
    ref.listen<AutoSyncState>(autoSyncProvider, (_, _) {});

    return MaterialApp.router(
      title: 'Articulation',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: router,
    );
  }
}
