import 'notification_models.dart';

/// Persistence contract for user-configurable local notification preferences.
abstract interface class NotificationRepository {
  NotificationPreferences readPreferencesSync();
  Future<void> savePreferences(NotificationPreferences preferences);
}
