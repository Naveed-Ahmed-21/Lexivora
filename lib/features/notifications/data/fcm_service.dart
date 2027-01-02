import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../domain/notification_models.dart';

/// Top-level background handler required by `firebase_messaging`.
///
/// Must stay top-level and annotated with `@pragma('vm:entry-point')`.
/// Does not perform UI navigation or expose tokens.
@pragma('vm:entry-point')
Future<void> articulationFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  // Remote notification payloads with a `notification` block are displayed by
  // the OS automatically when backgrounded. Data-only handling belongs here
  // once a backend FCM v1 sender is configured.
}

/// Incoming remote push message normalized for app routing and display.
class IncomingPushMessage {
  const IncomingPushMessage({
    required this.messageId,
    required this.title,
    required this.body,
    required this.category,
    this.route,
  });

  final String messageId;
  final String title;
  final String body;
  final NotificationCategory category;
  final String? route;
}

/// Abstraction over optional Firebase Cloud Messaging (FCM) client lifecycle.
///
/// Never stores privileged credentials or service-account keys in the app.
abstract interface class PushMessagingService {
  /// Whether FCM is available in the current runtime (Firebase configured on
  /// Android or iOS).
  bool get isAvailable;

  /// Initializes foreground/background/tap handlers without prompting for OS
  /// permission or logging registration tokens.
  Future<void> initialize({
    required void Function(IncomingPushMessage message) onForegroundMessage,
    required void Function(String? route) onNotificationTap,
    required void Function(bool hasToken) onTokenStateChanged,
  });

  /// Retrieves a token when [enabled] is true and deletes it when false (or on
  /// logout / account switch) so old accounts never receive stray pushes.
  Future<bool> syncTokenForOptIn({required bool enabled});

  /// Deletes the current FCM registration token cleanly.
  Future<void> clearToken();

  Future<void> dispose();
}

/// Production [PushMessagingService] backed by `firebase_messaging`.
class FirebasePushMessagingService implements PushMessagingService {
  FirebasePushMessagingService({FirebaseMessaging? messaging})
    : _messagingOverride = messaging;

  final FirebaseMessaging? _messagingOverride;
  final Set<String> _seenMessageIds = {};
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedAppSub;
  StreamSubscription<String>? _onRegisteredSub;
  StreamSubscription<void>? _onUnregisteredSub;
  bool _initialized = false;
  bool _optInEnabled = false;
  bool _isRegistered = false;

  FirebaseMessaging? get _messaging {
    if (_messagingOverride != null) return _messagingOverride;
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return null;
    }
    if (Firebase.apps.isEmpty) return null;
    return FirebaseMessaging.instance;
  }

  @override
  bool get isAvailable => _messaging != null;

  @override
  Future<void> initialize({
    required void Function(IncomingPushMessage message) onForegroundMessage,
    required void Function(String? route) onNotificationTap,
    required void Function(bool hasToken) onTokenStateChanged,
  }) async {
    final messaging = _messaging;
    if (_initialized || messaging == null) return;
    _initialized = true;

    try {
      FirebaseMessaging.onBackgroundMessage(
        articulationFirebaseMessagingBackgroundHandler,
      );

      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        onNotificationTap(_extractSafeRoute(initial.data));
      }

      _onMessageSub = FirebaseMessaging.onMessage.listen((message) {
        if (!_optInEnabled) return;
        final id =
            message.messageId ?? '${message.sentTime?.millisecondsSinceEpoch}';
        if (!_seenMessageIds.add(id)) return;
        if (_seenMessageIds.length > 100) {
          _seenMessageIds.remove(_seenMessageIds.first);
        }

        final title =
            message.notification?.title ??
            (message.data['title'] as String?) ??
            'Articulation';
        final body =
            message.notification?.body ??
            (message.data['body'] as String?) ??
            '';
        if (body.trim().isEmpty && message.notification?.title == null) return;

        final category = NotificationCategory.fromChannelOrDefault(
          message.data['channelId'] as String?,
        );
        onForegroundMessage(
          IncomingPushMessage(
            messageId: id,
            title: title,
            body: body,
            category: category,
            route: _extractSafeRoute(message.data) ?? category.route,
          ),
        );
      });

      _onOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        onNotificationTap(_extractSafeRoute(message.data));
      });

      _onRegisteredSub = messaging.onRegistered.listen((token) {
        _isRegistered = token.trim().isNotEmpty;
        onTokenStateChanged(_isRegistered);
      });

      _onUnregisteredSub = messaging.onUnregistered.listen((_) {
        _isRegistered = false;
        onTokenStateChanged(false);
      });
    } catch (_) {
      // Fail safely when APNs / Play Services / Firebase config is unavailable.
    }
  }

  @override
  Future<bool> syncTokenForOptIn({required bool enabled}) async {
    _optInEnabled = enabled;
    final messaging = _messaging;
    if (messaging == null) return false;

    try {
      if (!enabled) {
        await messaging.unregister();
        _isRegistered = false;
        return false;
      }
      await messaging.register();
      return _isRegistered;
    } catch (_) {
      // Never log raw tokens or crash on missing APNs / Play Services.
      return false;
    }
  }

  @override
  Future<void> clearToken() async {
    _optInEnabled = false;
    final messaging = _messaging;
    if (messaging == null) return;
    try {
      await messaging.unregister();
      _isRegistered = false;
    } catch (_) {
      // Ignore cleanly on logout.
    }
  }

  String? _extractSafeRoute(Map<String, dynamic> data) {
    final raw = data['route'];
    if (raw is! String) return null;
    return NotificationCategory.safeRouteFromPayload(raw);
  }

  @override
  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onOpenedAppSub?.cancel();
    await _onRegisteredSub?.cancel();
    await _onUnregisteredSub?.cancel();
    _onMessageSub = null;
    _onOpenedAppSub = null;
    _onRegisteredSub = null;
    _onUnregisteredSub = null;
    _initialized = false;
  }
}
