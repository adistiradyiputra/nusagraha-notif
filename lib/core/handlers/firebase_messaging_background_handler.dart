import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../firebase_options.dart';

/// Background message handler
/// Runs in separate isolate - must be top-level with @pragma
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  print('📨 Background message received: ${message.messageId}');
  print('   Title: ${message.notification?.title}');
  print('   Body: ${message.notification?.body}');
  print('   Data: ${message.data}');

  // Jika backend kirim data-only (tanpa notification payload), tampilkan local notification
  // agar surat masuk, disposisi, koreksi surat tetap muncul di background/terminated
  if (message.notification == null && message.data.isNotEmpty) {
    await _showBackgroundNotification(message);
  }
}

/// Tampilkan local notification untuk data-only FCM di background isolate
Future<void> _showBackgroundNotification(RemoteMessage message) async {
  try {
    const androidDetails = AndroidNotificationDetails(
      'push_notifications',
      'Push Notifications',
      channelDescription: 'Notifications for push messages',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final data = message.data;
    Map<String, dynamic> resolved = data;
    if (data['data'] != null) {
      final inner = data['data'];
      if (inner is String) {
        try { resolved = jsonDecode(inner) as Map<String, dynamic>; } catch (_) {}
      } else if (inner is Map<String, dynamic>) {
        resolved = {...data, ...inner};
      }
    }
    String title = (resolved['title'] ?? resolved['notification_title'] ?? data['title'] ?? '')?.toString().trim() ?? '';
    String body = (resolved['body'] ?? resolved['message'] ?? resolved['notification_body'] ?? data['body'] ?? '')?.toString().trim() ?? '';
    final type = (resolved['type'] ?? data['type'] ?? '')?.toString().toLowerCase() ?? '';
    if (title.isEmpty) title = _defaultTitleForType(type);
    if (body.isEmpty) body = 'Anda memiliki notifikasi baru.';

    final plugin = FlutterLocalNotificationsPlugin();
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
    );
    await plugin.initialize(initSettings);

    final androidImpl = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      const channel = AndroidNotificationChannel(
        'push_notifications',
        'Push Notifications',
        description: 'Notifications for push messages',
        importance: Importance.high,
      );
      await androidImpl.createNotificationChannel(channel);
    }

    final notificationId = message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final payload = jsonEncode(data);
    await plugin.show(
      notificationId,
      title,
      body,
      notificationDetails,
      payload: payload,
    );
    print('✅ Background notification shown (data-only): $title');
  } catch (e) {
    print('❌ Error showing background notification: $e');
  }
}

String _defaultTitleForType(String type) {
  switch (type) {
    case 'surat_masuk': return 'Surat Masuk';
    case 'disposisi': return 'Disposisi';
    case 'surat_keluar': return 'Surat Keluar';
    case 'koreksi_surat': return 'Koreksi Surat';
    default: return 'Notifikasi';
  }
}
