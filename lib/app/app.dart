import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/tts_service.dart';
import '../shared/providers/app_providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// Root widget for the Lexivora application.
class LexivoraApp extends ConsumerStatefulWidget {
  const LexivoraApp({super.key});

  @override
  ConsumerState<LexivoraApp> createState() => _LexivoraAppState();
}

class _LexivoraAppState extends ConsumerState<LexivoraApp> {
  @override
  void initState() {
    super.initState();
    // Pre-initialize the real device TTS engine in the background after the
    // first frame so the learner's first tap speaks promptly without blocking
    // startup or affecting tests that inject fakes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tts = ref.read(ttsServiceProvider);
      if (tts is FlutterTtsService) {
        unawaited(tts.warmUp());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Articulation',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: router,
    );
  }
}
