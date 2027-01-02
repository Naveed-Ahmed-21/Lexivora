import '../../../core/services/preferences_service.dart';
import '../domain/notification_models.dart';
import '../domain/notification_repository.dart';

/// [PreferencesService]-backed repository isolating notification preferences
/// per active account/guest identity.
class LocalNotificationRepository implements NotificationRepository {
  LocalNotificationRepository({required this._preferencesService});

  final PreferencesService _preferencesService;

  @override
  NotificationPreferences readPreferencesSync() {
    return NotificationPreferences.tryFromJson(
      _preferencesService.getNotificationPreferencesJson(),
    );
  }

  @override
  Future<void> savePreferences(NotificationPreferences preferences) async {
    await _preferencesService.saveNotificationPreferencesJson(
      preferences.toJson(),
    );
  }
}
