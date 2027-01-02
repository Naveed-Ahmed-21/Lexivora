import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/notifications/application/notification_providers.dart';
import '../features/notifications/presentation/notification_rationale_dialog.dart';
import 'router.dart';
import 'theme/app_colors.dart';

/// Persistent navigation shell with **Today**, **Vocabulary**, and
/// **Practice** tabs.
///
/// Hosts the one-time post-onboarding notification permission rationale flow so
/// it never appears on the splash, auth, or onboarding screens and never
/// repeats on subsequent launches.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  bool _checkingPrompt = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeShowFirstLaunchNotificationPrompt());
    });
  }

  Future<void> _maybeShowFirstLaunchNotificationPrompt() async {
    if (!mounted || _checkingPrompt) return;
    // Avoid stacking a rationale dialog on top of a cold-start notification tap.
    if (ref.read(pendingNotificationRouteProvider) != null) return;

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      final config = router.routerDelegate.currentConfiguration;
      final currentPath = config.matches.isNotEmpty
          ? config.last.matchedLocation
          : config.uri.path;
      if (currentPath == AppRoutes.splash ||
          currentPath == AppRoutes.authEntry ||
          currentPath == AppRoutes.onboarding ||
          currentPath == AppRoutes.placementAssessment) {
        return;
      }
    }

    _checkingPrompt = true;
    try {
      final controller = ref.read(notificationControllerProvider.notifier);
      final action = await controller.evaluateFirstLaunchPrompt();
      if (action != FirstLaunchPromptAction.showRationale) return;

      if (!mounted) {
        await controller.cancelFirstLaunchPromptFlight();
        return;
      }

      final accepted = await showNotificationRationaleDialog(context);
      final result = await controller.finishFirstLaunchPrompt(
        accepted: accepted,
      );
      if (!mounted || result == null) return;

      if (result.isDeniedOrBlocked) {
        showNotificationBlockedSnackBar(
          context,
          onOpenSettings: () {
            unawaited(controller.openSystemSettings());
          },
        );
      }
    } finally {
      _checkingPrompt = false;
    }
  }

  void _onDestinationSelected(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: widget.navigationShell.currentIndex,
          onDestinationSelected: _onDestinationSelected,
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.primaryTint,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today_rounded, color: AppColors.primary),
              label: 'Today',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(
                Icons.menu_book_rounded,
                color: AppColors.primary,
              ),
              label: 'Vocabulary',
            ),
            NavigationDestination(
              icon: Icon(Icons.style_outlined),
              selectedIcon: Icon(Icons.style_rounded, color: AppColors.primary),
              label: 'Practice',
            ),
          ],
        ),
      ),
    );
  }
}
