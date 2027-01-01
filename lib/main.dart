import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/identity/app_identity.dart';
import 'core/identity/identity_providers.dart';
import 'core/services/firebase_initializer.dart';
import 'shared/providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );

  final sharedPreferences = await SharedPreferences.getInstance();
  final identityStore = AppIdentityStore(sharedPreferences);
  await LegacyDataMigrationService.migrateIfNeeded(
    prefs: sharedPreferences,
    identityStore: identityStore,
  );
  final firebaseStatus = await FirebaseInitializer.initialize();

  runApp(
    ProviderScope(
      overrides: [
        rawSharedPreferencesProvider.overrideWithValue(sharedPreferences),
        firebaseStatusProvider.overrideWithValue(firebaseStatus),
      ],
      child: const LexivoraApp(),
    ),
  );
}
