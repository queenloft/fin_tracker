import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../config/fleet_config.dart';

class FleetFcmService {
  static final FleetFcmService instance = FleetFcmService._();
  FleetFcmService._();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const String alertChannelId = 'machan_fleet_alerts';

  Future<void> initialize({String? uid, String? role}) async {
    if (!_initialized) {
      const androidChannel = AndroidNotificationChannel(
        alertChannelId,
        'Fleet Alerts & Trip Updates',
        description: 'Overspeeding, GPS offline, and trip status alerts',
        importance: Importance.high,
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(androidChannel);

      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _localNotifications.initialize(initSettings);

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final title = message.notification?.title ?? 'Machan Fleet Alert';
        final body = message.notification?.body ?? '';
        if (body.isNotEmpty) {
          showLocalAlert(title: title, body: body);
        }
      });

      _initialized = true;
    }

    if (uid != null && uid.isNotEmpty) {
      await _registerToken(uid: uid, role: role);
    }
  }

  Future<void> _registerToken({required String uid, String? role}) async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection(FleetConfig.colUsers)
            .doc(uid)
            .set({'fcmToken': token}, SetOptions(merge: true));
      }
      if (role == 'owner') {
        await messaging.subscribeToTopic('fleet_owners');
      } else if (role == 'driver') {
        await messaging.subscribeToTopic('fleet_drivers');
      }
    } catch (e) {
      debugPrint('FCM token registration skipped: $e');
    }
  }

  Future<void> showLocalAlert({
    required String title,
    required String body,
    int id = 1001,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        alertChannelId,
        'Fleet Alerts & Trip Updates',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _localNotifications.show(id, title, body, details);
  }
}
