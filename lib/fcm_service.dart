import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uts_api_mobile/firebase_options.dart';

const _prefKey = 'notifications_enabled';

final FlutterLocalNotificationsPlugin _localNotifications =
    FlutterLocalNotificationsPlugin();

const AndroidNotificationChannel _channel = AndroidNotificationChannel(
  'uts_cargo_global_channel',
  'Muhim bildirishnomalar',
  description: 'UTS Cargo yuk holati haqida bildirishnomalar',
  importance: Importance.high,
);

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static String? cachedToken;

  Future<void> initialize() async {
    await _initLocalNotifications();

    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_prefKey) ?? true;
    if (!enabled) return;

    await requestAndCacheToken();
    _setupListeners();
  }

  Future<void> _initLocalNotifications() async {
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_channel);
    await androidPlugin?.requestNotificationsPermission();

    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  Future<bool> requestAndCacheToken() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    final granted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
    if (!granted) {
      debugPrint('FCM ruxsat berilmadi: ${settings.authorizationStatus}');
      return false;
    }

    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final apns = await _messaging.getAPNSToken();
        if (apns == null) {
          debugPrint('APNs token yo\'q (simulator bo\'lishi mumkin)');
        }
      }
      cachedToken = await _messaging.getToken();
      debugPrint('FCM token: ${cachedToken != null ? 'ok' : 'null'}');
    } catch (e) {
      debugPrint('FCM token xato: $e');
      return false;
    }

    _messaging.onTokenRefresh.listen((token) {
      cachedToken = token;
    });
    return cachedToken != null && cachedToken!.isNotEmpty;
  }

  void _setupListeners() {
    FirebaseMessaging.onMessage.listen(_showLocalNotification);
    FirebaseMessaging.onMessageOpenedApp.listen((_) {});
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();
    if (title == null && body == null) return;

    await _localNotifications.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
  }

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_prefKey) ?? true;
    final settings = await _messaging.getNotificationSettings();
    final granted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
    return saved && granted;
  }

  Future<bool> enable() async {
    final ok = await requestAndCacheToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, ok);
    if (ok) _setupListeners();
    return ok;
  }

  Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, false);
    try {
      await _messaging.deleteToken();
    } catch (_) {}
    cachedToken = null;
  }

  Future<String?> getToken() async {
    if (cachedToken != null && cachedToken!.isNotEmpty) return cachedToken;
    try {
      cachedToken = await _messaging.getToken();
    } catch (_) {}
    return cachedToken;
  }
}
