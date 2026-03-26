import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/scheduler.dart' hide Priority;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/routes/app_router.dart';
import '../../features/home/presentation/services/approval_notifications_service.dart';
import '../../features/home/presentation/services/approval_notification_badge_service.dart';
import '../services/api_service.dart';

class FirebaseMessagingService {
  static FirebaseMessaging? _messaging;
  static FlutterLocalNotificationsPlugin? _localNotifications;
  static bool _isInitialized = false;
  // Store last received message for fallback navigation
  static RemoteMessage? _lastForegroundMessage;
  // Store pending navigation path for after login
  static String? _pendingNavigationPath;
  // Timestamp when pending navigation was set (to prevent stale navigation)
  static DateTime? _pendingNavigationTimestamp;
  // Track last navigation to prevent duplicate navigations
  static String? _lastNavigationPath;
  static DateTime? _lastNavigationTimestamp;
  // Flag to prevent navigation from notification launch AND tap handler
  static bool _isNavigatingFromNotification = false;
  // Track if we've already handled notification launch in this session
  // This prevents re-handling after hot restart/refresh
  static bool _hasHandledNotificationLaunch = false;
  static const String _prefsKeyLastNotificationLaunch = 'last_notification_launch_timestamp';
  static const String _prefsKeyLastNotificationShown = 'last_notification_shown_timestamp';
  // Store last notification payload for fallback detection
  static String? _lastNotificationPayload;
  static DateTime? _lastNotificationTimestamp;
  // Flag to prevent multiple fallback navigation attempts
  static bool _hasTriedFallbackNavigation = false;

  /// Initialize Firebase Messaging Service
  static Future<void> initialize() async {
    if (_isInitialized) {
      // If already initialized, don't re-handle notification launch
      // This prevents auto-redirect on hot restart/refresh
      print('ℹ️ Firebase Messaging Service already initialized, skipping notification launch check');
      return;
    }

    _messaging = FirebaseMessaging.instance;
    _localNotifications = FlutterLocalNotificationsPlugin();

    // Clear any pending navigation from previous session
    _pendingNavigationPath = null;
    _pendingNavigationTimestamp = null;
    // Reset notification launch handling flag for new session
    _hasHandledNotificationLaunch = false;
    // Clear stale notification launch timestamp on initialize
    // This prevents old notification launches from being treated as fresh
    final prefs = await SharedPreferences.getInstance();
    final lastLaunchTimestamp = prefs.getInt(_prefsKeyLastNotificationLaunch);
    if (lastLaunchTimestamp != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final timeSinceLastLaunch = (now - lastLaunchTimestamp) / 1000;
      // If timestamp is older than 1 hour, clear it to prevent stale launches
      if (timeSinceLastLaunch > 3600) {
        await prefs.remove(_prefsKeyLastNotificationLaunch);
        print('🗑️ Cleared stale notification launch timestamp (${(timeSinceLastLaunch / 60).toStringAsFixed(1)} minutes old)');
      }
    }

    // Initialize local notifications plugin
    await _initializeLocalNotifications();

    // Setup foreground message handler
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Setup notification tap handler (when app is opened from terminated state)
    // NOTE: Only handle if NOT already handled by getNotificationAppLaunchDetails
    // This prevents duplicate navigation when app is launched from local notification
    FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        // Only handle if we haven't already handled notification launch
        // getNotificationAppLaunchDetails handles local notification launches
        // getInitialMessage handles FCM direct launches (when no local notification was shown)
        if (!_isNavigatingFromNotification) {
          print('🔔 FCM initial message detected (not from local notification)');
          print('   Message data: ${message.data}');
          print('   Message ID: ${message.messageId}');
          // CRITICAL: For terminated state, use longer delay and retry mechanism
          _handleNotificationNavigationForTerminated(message);
        } else {
          print('⏭️ Skipping FCM initial message - already handling local notification launch');
        }
      } else {
        print('ℹ️ No FCM initial message (app not launched from terminated state notification)');
      }
    }).catchError((error) {
      print('❌ Error getting initial message: $error');
    });

    // Setup notification tap handler (when app is opened from background)
    // NOTE: This only fires for FCM messages, not local notifications
    // Local notifications are handled by onDidReceiveNotificationResponse
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      // Only handle if not already navigating from notification
      if (!_isNavigatingFromNotification) {
        print('🔔 FCM message opened app from background');
        _handleNotificationNavigation(message);
      } else {
        print('⏭️ Skipping FCM onMessageOpenedApp - already handling notification navigation');
      }
    });

    _isInitialized = true;
    print('✅ Firebase Messaging Service initialized');
  }

  /// Initialize local notifications plugin
  static Future<void> _initializeLocalNotifications() async {
    print('🔧 Initializing local notifications plugin...');
    
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    // Check if app was opened from notification
    // IMPORTANT: Only handle this if it's a truly fresh launch, not a refresh/restart
    final NotificationAppLaunchDetails? notificationAppLaunchDetails =
        await _localNotifications!.getNotificationAppLaunchDetails();
    
    if (notificationAppLaunchDetails?.didNotificationLaunchApp ?? false) {
      // Only handle if we haven't already handled it in this session
      // This prevents auto-redirect when app is refreshed (hot restart)
      if (_hasHandledNotificationLaunch) {
        print('⏭️ Skipping notification launch - already handled in this session (likely refresh/restart)');
        return;
      }
      
      // CRITICAL: Verify this is a truly fresh launch by checking if notification was shown recently
      // This prevents hot restart from triggering navigation from stale notification data
      final prefs = await SharedPreferences.getInstance();
      final lastShownTimestamp = prefs.getInt(_prefsKeyLastNotificationShown);
      final now = DateTime.now().millisecondsSinceEpoch;
      
      if (lastShownTimestamp == null) {
        // No notification was shown recently - this is likely a hot restart with stale data
        print('⏭️ Skipping notification launch - no recent notification shown (likely hot restart with stale data)');
        _hasHandledNotificationLaunch = true;
        return;
      }
      
      // Check if notification was shown within the last 10 seconds
      // If not, this is likely a hot restart with stale notification data
      final timeSinceLastShown = (now - lastShownTimestamp) / 1000; // Convert to seconds
      if (timeSinceLastShown > 10) {
        print('⏭️ Skipping notification launch - last notification shown ${timeSinceLastShown.toStringAsFixed(1)}s ago (likely hot restart with stale data)');
        _hasHandledNotificationLaunch = true;
        // Clear the stale shown timestamp
        await prefs.remove(_prefsKeyLastNotificationShown);
        return;
      }
      
      // Additional check: Verify this launch hasn't been handled recently
      final lastLaunchTimestamp = prefs.getInt(_prefsKeyLastNotificationLaunch);
      if (lastLaunchTimestamp != null) {
        final timeSinceLastLaunch = (now - lastLaunchTimestamp) / 1000; // Convert to seconds
        // Only handle if timestamp is VERY recent (within 10 seconds)
        // If it's older, it's likely from a previous session/hot restart
        if (timeSinceLastLaunch < 10) {
          print('⏭️ Skipping notification launch - handled ${timeSinceLastLaunch.toStringAsFixed(1)}s ago (likely duplicate or refresh/restart)');
          _hasHandledNotificationLaunch = true;
          return;
        }
      }
      
      // This looks like a truly fresh launch from a recent notification
      print('✅ Valid notification launch detected - notification shown ${timeSinceLastShown.toStringAsFixed(1)}s ago');
      
      final notificationResponse = notificationAppLaunchDetails!.notificationResponse;
      if (notificationResponse != null) {
        print('🔔 App launched from local notification');
        final payload = notificationResponse.payload;
        if (payload != null && payload.isNotEmpty) {
          print('   Payload from launch: $payload');
          
          // Save timestamp to prevent re-handling on refresh
          await prefs.setInt(_prefsKeyLastNotificationLaunch, now);
          
          // Mark that we've handled notification launch to prevent re-handling on refresh
          _hasHandledNotificationLaunch = true;
          
          // Set flag to prevent duplicate navigation from FCM handlers
          _isNavigatingFromNotification = true;
          // Mark that we've handled launch navigation to prevent getInitialMessage/onMessageOpenedApp from also handling
          _lastNavigationTimestamp = DateTime.now();
          // CRITICAL: For terminated state, use retry mechanism to ensure navigation
          // Router might not be ready immediately when app launches from terminated state
          int retryCount = 0;
          const maxRetries = 5;
          const retryDelay = Duration(milliseconds: 800);
          
          Future<void> attemptNavigationFromLaunch() async {
            retryCount++;
            print('🚀 Attempting navigation from local notification launch (attempt $retryCount/$maxRetries)...');
            
            try {
              // Check if router is ready
              final currentLocation = AppRouter.router.routerDelegate.currentConfiguration.uri.toString();
              print('   Router is ready, current location: $currentLocation');
              
              // Navigate immediately
              _navigateFromPayload(payload);
              print('✅ Navigation from local notification launch succeeded');
              
              // Reset flag after navigation
              Future.delayed(const Duration(seconds: 2), () {
                _isNavigatingFromNotification = false;
                print('✅ Reset _isNavigatingFromNotification flag after launch navigation');
              });
            } catch (e) {
              print('❌ Navigation attempt $retryCount failed: $e');
              
              if (retryCount < maxRetries) {
                print('🔄 Retrying navigation in ${retryDelay.inMilliseconds}ms...');
                Future.delayed(retryDelay, attemptNavigationFromLaunch);
              } else {
                print('❌ Max retries reached, navigation failed');
                _isNavigatingFromNotification = false;
                
                // Last resort: try direct navigation
                try {
                  print('🔄 Last resort: attempting direct navigation...');
                  _navigateFromPayload(payload);
                } catch (lastError) {
                  print('❌ Last resort navigation also failed: $lastError');
                }
              }
            }
          }
          
          // Start first attempt after initial delay to ensure app is fully initialized
          Future.delayed(const Duration(milliseconds: 2000), attemptNavigationFromLaunch);
        } else {
          print('⚠️ App launched from notification but payload is empty');
          // Still mark as handled to prevent re-checking
          _hasHandledNotificationLaunch = true;
          await prefs.setInt(_prefsKeyLastNotificationLaunch, now);
        }
      } else {
        print('⚠️ didNotificationLaunchApp is true but notificationResponse is null');
        // Mark as handled to prevent re-checking
        _hasHandledNotificationLaunch = true;
        await prefs.setInt(_prefsKeyLastNotificationLaunch, now);
      }
    } else {
      print('ℹ️ App not launched from local notification');
    }

    print('🔧 Registering notification response handler...');
    
    // CRITICAL: Register handler BEFORE initialize to ensure it's set up correctly
    final notificationResponseHandler = (NotificationResponse response) {
      // Handle notification tap when app is in foreground or background
      // NOTE: This is for LOCAL notifications (shown by flutter_local_notifications)
      // FCM notifications use getInitialMessage/onMessageOpenedApp
      print('🔔🔔🔔 NotificationResponse received - HANDLER CALLED!');
      print('🔔🔔🔔 THIS IS THE HANDLER - IF YOU SEE THIS, NOTIFICATION WAS TAPPED!');
      print('   Action ID: ${response.actionId}');
      print('   Payload: ${response.payload}');
      print('   Payload type: ${response.payload.runtimeType}');
      print('   Notification ID: ${response.id}');
      print('   Notification type: ${response.notificationResponseType}');
      
      // CRITICAL: For foreground notification taps, always allow navigation
      // Don't check _isNavigatingFromNotification flag - it might be set from previous actions
      // This ensures user can always tap notification and navigate, even after approve
      final now = DateTime.now();
      
      // Only check for very recent duplicate taps (within 500ms) to prevent double-tap
      if (_lastNavigationTimestamp != null && 
          _lastNavigationPath != null &&
          now.difference(_lastNavigationTimestamp!).inMilliseconds < 500 &&
          _lastNavigationPath == response.payload) {
        print('⏭️ Skipping very recent duplicate tap (${now.difference(_lastNavigationTimestamp!).inMilliseconds}ms ago)');
        return;
      }
      
      // CRITICAL: Always allow navigation from notification tap
      // Reset flag to ensure navigation happens
      _isNavigatingFromNotification = false; // Clear any stale flag
      _lastNavigationTimestamp = now;
      
      if (response.payload != null && response.payload!.isNotEmpty) {
        try {
          print('✅ Payload available, navigating...');
          // CRITICAL: Navigate immediately for better responsiveness
          // Execute navigation directly without delay to ensure it happens
          print('🔄 Executing navigation from handler (foreground notification)...');
          print('   Payload: ${response.payload}');
          _navigateFromPayload(response.payload!);
          // Reset flag after navigation completes (shorter delay to allow user to click again)
          Future.delayed(const Duration(seconds: 2), () {
            _isNavigatingFromNotification = false;
            print('✅ Reset _isNavigatingFromNotification flag after tap');
          });
        } catch (e, stackTrace) {
          print('❌ Error handling notification tap: $e');
          print('Stack trace: $stackTrace');
          _isNavigatingFromNotification = false;
        }
      } else {
        print('⚠️ Payload is null or empty');
        // Try to use last foreground message as fallback
        if (_lastForegroundMessage != null && _lastForegroundMessage!.data.isNotEmpty) {
          print('🔄 Using last foreground message data as fallback');
          print('   Last message data: ${_lastForegroundMessage!.data}');
          _navigateFromData(_lastForegroundMessage!.data);
          // Reset flag after navigation
          Future.delayed(const Duration(seconds: 2), () {
            _isNavigatingFromNotification = false;
          });
        } else {
          print('⚠️ No fallback data available, navigating to notifications');
          // Navigate to notifications screen
          SchedulerBinding.instance.addPostFrameCallback((_) {
            try {
              AppRouter.router.push('/notifications');
            } catch (e) {
              print('❌ Failed to navigate to notifications: $e');
            }
          });
          _isNavigatingFromNotification = false;
        }
      }
    };
    
    // CRITICAL: Register handler BEFORE initialize
    print('🔧 About to initialize local notifications with handler...');
    await _localNotifications!.initialize(
      initSettings,
      onDidReceiveNotificationResponse: notificationResponseHandler,
    );
    
    print('✅ Notification response handler registered successfully');
    print('🔍 Verification: Handler should be called when notification is tapped');
    print('🔍 If handler is not called, polling mechanism will detect the tap');

    // Create notification channel for Android
    const androidChannel = AndroidNotificationChannel(
      'push_notifications', // id
      'Push Notifications', // name
      description: 'Notifications for push messages',
      importance: Importance.high,
      // CRITICAL: Enable show badge and ensure channel is properly configured
      showBadge: true,
      // CRITICAL: Enable vibration and sound for better visibility
      enableVibration: true,
      playSound: true,
    );

    final androidImplementation = _localNotifications!
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    
    if (androidImplementation != null) {
      // CRITICAL: Create channel BEFORE showing notifications
      await androidImplementation.createNotificationChannel(androidChannel);
      print('✅ Android notification channel created');
      print('   Channel ID: push_notifications');
      print('   Channel Name: Push Notifications');
      print('   Importance: High');
      
      // CRITICAL: Request notification permission for Android 13+
      final granted = await androidImplementation.requestNotificationsPermission();
      final permissionStatus = granted == true ? "granted" : (granted == false ? "denied" : "unknown");
      print('📱 Android notification permission: $permissionStatus');
      
      // CRITICAL: Verify channel was created successfully
      final channelCreated = await androidImplementation.getNotificationChannels();
      final ourChannel = channelCreated?.firstWhere(
        (channel) => channel.id == 'push_notifications',
        orElse: () => throw Exception('Channel not found'),
      );
      if (ourChannel != null) {
        print('✅ Verified notification channel exists');
        print('   Channel importance: ${ourChannel.importance}');
      } else {
        print('⚠️ WARNING: Notification channel not found after creation!');
      }
    }
    
    print('✅ Local notifications plugin initialized');
    print('✅ Notification response handler registered');
    
    // CRITICAL: Verify handler is registered by checking if plugin is initialized
    final androidImpl = _localNotifications!.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      final isEnabled = await androidImpl.areNotificationsEnabled();
      print('📱 Android notifications enabled: ${isEnabled ?? "unknown"}');
    }
    
    // Additional verification: Test if handler callback is accessible
    // notificationResponseHandler is a local variable, so it's never null
    print('🔍 Handler verification: notificationResponseHandler is set');
    print('🔍 IMPORTANT: Handler will be called when notification is tapped');
    print('🔍 If handler is not called, the notification tap may not be registered properly');
  }

  /// Handle foreground messages (app is open)
  static Future<void> _handleForegroundMessage(RemoteMessage message) async {
    print('📨 Foreground message received: ${message.messageId}');
    print('   Title: ${message.notification?.title}');
    print('   Body: ${message.notification?.body}');
    print('   Data: ${message.data}');

    // Store message for potential fallback navigation
    _lastForegroundMessage = message;

    // Show local notification: foreground messages don't auto-display
    // Also handle data-only FCM (backend mungkin kirim tanpa notification payload)
    if (_localNotifications != null) {
      if (message.notification != null) {
        await _showLocalNotification(message);
      } else if (message.data.isNotEmpty) {
        // Data-only: extract title/body dari data agar notif tetap muncul (surat masuk, disposisi, dll)
        await _showLocalNotificationFromData(message);
      }
    }
  }

  /// Show local notification (for foreground messages)
  static Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification!;
    final androidDetails = AndroidNotificationDetails(
      'push_notifications', // MUST match channel ID
      'Push Notifications',
      channelDescription: 'Notifications for push messages',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
      // CRITICAL: Ensure notification is clickable and triggers handler
      autoCancel: true,
      // CRITICAL: Enable tap action to trigger onDidReceiveNotificationResponse
      enableLights: true,
      color: const Color.fromARGB(255, 0, 122, 255),
      // CRITICAL: Set category to ensure notification is interactive
      category: AndroidNotificationCategory.message,
      // CRITICAL: Set ticker to ensure notification is visible
      ticker: 'New notification',
      // CRITICAL: Set ongoing to false to ensure notification is dismissible and clickable
      ongoing: false,
      // CRITICAL: Set onlyAlertOnce to false to ensure notification can be clicked multiple times
      onlyAlertOnce: false,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    // Use data as payload for navigation - encode as JSON for easy parsing
    String payload = '';
    if (message.data.isNotEmpty) {
      payload = jsonEncode(message.data);
      print('📦 Storing payload for notification: $payload');
      // Store payload for fallback detection
      _lastNotificationPayload = payload;
      _lastNotificationTimestamp = DateTime.now();
      _hasTriedFallbackNavigation = false; // Reset flag for new notification
      print('💾 Stored payload for polling: $_lastNotificationPayload');
      print('💾 Stored timestamp: $_lastNotificationTimestamp');
      
      // CRITICAL: Save timestamp to SharedPreferences to verify fresh launches
      // This prevents hot restart from triggering navigation from stale notification data
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt(_prefsKeyLastNotificationShown, now);
      print('💾 Saved notification shown timestamp: $now');
    } else {
      print('⚠️ Message data is empty, no payload stored');
    }

    // Use a unique notification ID based on message ID or timestamp
    final notificationId = message.messageId?.hashCode ?? 
                           DateTime.now().millisecondsSinceEpoch ~/ 1000;
    
    print('📱 Showing notification with ID: $notificationId');
    print('📱 Payload to attach: $payload');
    
    await _localNotifications!.show(
      notificationId,
      notification.title,
      notification.body,
      notificationDetails,
      payload: payload,
    );
    
    print('✅ Local notification shown');
    print('   Notification ID: $notificationId');
    print('   Payload length: ${payload.length}');
    print('   Payload: $payload');
    print('   ⚠️ IMPORTANT: When user taps this notification, onDidReceiveNotificationResponse should be called');
    print('   ⚠️ If handler is not called, check Android notification channel configuration');
    print('   ⚠️ Polling will start immediately to detect tap if handler fails');
    
    // CRITICAL: Set up aggressive polling to detect notification tap
    // This is a fallback in case onDidReceiveNotificationResponse doesn't fire
    // Start polling immediately (no delay) to catch notification taps as quickly as possible
    _startNotificationTapPolling();
  }

  /// Show local notification for data-only FCM (tanpa notification payload).
  /// Backend send-by-nik mungkin kirim data-only; agar surat masuk/disposisi tetap muncul.
  static Future<void> _showLocalNotificationFromData(RemoteMessage message) async {
    final data = message.data;
    // Extract title/body dari data (bisa di root atau di data.data)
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
    if (title.isEmpty || body.isEmpty) {
      title = title.isEmpty ? _defaultTitleForType(type) : title;
      body = body.isEmpty ? 'Anda memiliki notifikasi baru.' : body;
    }

    const androidDetails = AndroidNotificationDetails(
      'push_notifications',
      'Push Notifications',
      channelDescription: 'Notifications for push messages',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
      autoCancel: true,
      enableLights: true,
      color: Color.fromARGB(255, 0, 122, 255),
      category: AndroidNotificationCategory.message,
      ticker: 'New notification',
      ongoing: false,
      onlyAlertOnce: false,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode(data);
    _lastNotificationPayload = payload;
    _lastNotificationTimestamp = DateTime.now();
    _hasTriedFallbackNavigation = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsKeyLastNotificationShown, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}

    final notificationId = message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _localNotifications!.show(
      notificationId,
      title,
      body,
      notificationDetails,
      payload: payload,
    );
    print('✅ Local notification shown (data-only): $title');
    _startNotificationTapPolling();
  }

  static String _defaultTitleForType(String type) {
    switch (type) {
      case 'surat_masuk': return 'Surat Masuk';
      case 'disposisi': return 'Disposisi';
      case 'surat_keluar': return 'Surat Keluar';
      case 'koreksi_surat': return 'Koreksi Surat';
      default: return 'Notifikasi';
    }
  }

  /// Handle notification navigation (when user taps notification)
  /// This is called when app is opened from background or terminated state
  static void _handleNotificationNavigation(RemoteMessage message) {
    print('🔔 Notification tapped: ${message.messageId}');
    print('   Data: ${message.data}');
    
    // Prevent duplicate navigation if we're already navigating from notification launch
    if (_isNavigatingFromNotification) {
      print('⏭️ Skipping _handleNotificationNavigation - already navigating from notification launch');
      return;
    }
    
    // Check if this is a duplicate navigation (within 1 second)
    // Reduced from 2 seconds to allow user to click notification more quickly
    final now = DateTime.now();
    if (_lastNavigationTimestamp != null && 
        now.difference(_lastNavigationTimestamp!).inSeconds < 1) {
      print('⏭️ Skipping duplicate navigation (last navigation was ${now.difference(_lastNavigationTimestamp!).inMilliseconds}ms ago)');
      return;
    }
    
    _isNavigatingFromNotification = true;
    _lastNavigationTimestamp = now;
    
    // CRITICAL: Add delay for terminated state to ensure router is ready
    // When app is terminated, router might not be initialized yet
    Future.delayed(const Duration(milliseconds: 1500), () {
      print('🚀 Executing navigation from terminated/background state...');
      _navigateFromData(message.data);
      
      // Reset flag after navigation (shorter delay to allow user to click again)
      Future.delayed(const Duration(seconds: 2), () {
        _isNavigatingFromNotification = false;
        print('✅ Reset _isNavigatingFromNotification flag after terminated/background navigation');
      });
    });
  }

  /// Handle notification navigation specifically for terminated state
  /// Uses retry mechanism to ensure navigation happens even if router is not ready
  static void _handleNotificationNavigationForTerminated(RemoteMessage message) {
    print('🔔 FCM notification from terminated state: ${message.messageId}');
    print('   Data: ${message.data}');
    
    // Prevent duplicate navigation
    if (_isNavigatingFromNotification) {
      print('⏭️ Skipping terminated navigation - already navigating');
      return;
    }
    
    final now = DateTime.now();
    if (_lastNavigationTimestamp != null && 
        now.difference(_lastNavigationTimestamp!).inSeconds < 1) {
      print('⏭️ Skipping duplicate terminated navigation');
      return;
    }
    
    _isNavigatingFromNotification = true;
    _lastNavigationTimestamp = now;
    
    // CRITICAL: For terminated state, use retry mechanism with multiple attempts
    // Router might not be ready immediately when app launches from terminated state
    int retryCount = 0;
    const maxRetries = 5;
    const retryDelay = Duration(milliseconds: 800);
    
    Future<void> attemptNavigation() async {
      retryCount++;
      print('🚀 Attempting navigation from terminated state (attempt $retryCount/$maxRetries)...');
      
      try {
        // Check if router is ready by trying to get current location
        final currentLocation = AppRouter.router.routerDelegate.currentConfiguration.uri.toString();
        print('   Router is ready, current location: $currentLocation');
        
        // Navigate immediately
        _navigateFromData(message.data);
        print('✅ Navigation from terminated state succeeded');
        
        // Reset flag after navigation
        Future.delayed(const Duration(seconds: 2), () {
          _isNavigatingFromNotification = false;
          print('✅ Reset _isNavigatingFromNotification flag after terminated navigation');
        });
      } catch (e) {
        print('❌ Navigation attempt $retryCount failed: $e');
        
        if (retryCount < maxRetries) {
          print('🔄 Retrying navigation in ${retryDelay.inMilliseconds}ms...');
          Future.delayed(retryDelay, attemptNavigation);
        } else {
          print('❌ Max retries reached, navigation failed');
          _isNavigatingFromNotification = false;
          
          // Last resort: try direct navigation without router check
          try {
            print('🔄 Last resort: attempting direct navigation...');
            _navigateFromData(message.data);
          } catch (lastError) {
            print('❌ Last resort navigation also failed: $lastError');
          }
        }
      }
    }
    
    // Start first attempt after initial delay to ensure app is fully initialized
    Future.delayed(const Duration(milliseconds: 2000), attemptNavigation);
  }

  /// Perform navigation with multiple fallback strategies.
  /// Nusareka detail: go('/home') lalu push(path) agar back ke home (bukan blank).
  static void _performNavigation(String navigationPath) {
    try {
      print('🔄 Attempting navigation to: $navigationPath');
      
      // Nusareka detail: go('/home') dulu, lalu push detail, agar back ke home (bukan blank)
      final isNusarekaDetail = navigationPath.startsWith('/nusareka/surat-masuk/') ||
          navigationPath.startsWith('/nusareka/surat-keluar/');
      if (isNusarekaDetail) {
        AppRouter.router.go('/home');
        SchedulerBinding.instance.addPostFrameCallback((_) {
          try {
            AppRouter.router.push(navigationPath);
            print('✅ Nusareka: home -> detail executed');
          } catch (e) {
            print('❌ Nusareka push failed: $e, falling back to go()');
            AppRouter.router.go(navigationPath);
          }
        });
        return;
      }
      
      // Lainnya: go() ke path
      print('🚀 Executing router.go() to: $navigationPath');
      AppRouter.router.go(navigationPath);
      print('✅ Navigation with go() executed to: $navigationPath');
      
      // Verify navigation succeeded by checking current location after a delay
      Future.delayed(const Duration(milliseconds: 500), () {
        try {
          final currentLocation = AppRouter.router.routerDelegate.currentConfiguration.uri.toString();
          print('🔍 Verifying navigation: expected=$navigationPath, actual=$currentLocation');
          if (currentLocation == navigationPath || currentLocation.startsWith(navigationPath.split('?').first)) {
            print('✅ Navigation verified: current location = $currentLocation');
          } else {
            print('⚠️ Navigation may have failed: expected $navigationPath, got $currentLocation');
            print('⚠️ Attempting navigation again with go()...');
            // Try navigation again
            try {
              AppRouter.router.go(navigationPath);
              print('✅ Retry navigation executed');
            } catch (retryError) {
              print('❌ Retry navigation failed: $retryError');
            }
          }
        } catch (e) {
          print('⚠️ Could not verify navigation: $e');
        }
      });
    } catch (navError) {
      print('❌ Navigation with go() failed: $navError');
      print('   Error type: ${navError.runtimeType}');
      print('   Error message: $navError');
      // Try with push as fallback (but this should rarely happen)
      try {
        print('🔄 Trying navigation with push() as fallback...');
        AppRouter.router.push(navigationPath);
        print('✅ Navigation with push() executed as fallback');
      } catch (pushError) {
        print('❌ Navigation with push() also failed: $pushError');
        // Last resort: try to navigate to home first, then to target
        try {
          print('🔄 Trying navigation via home as last resort...');
          AppRouter.router.go('/home');
          Future.delayed(const Duration(milliseconds: 500), () {
            try {
              AppRouter.router.go(navigationPath);
              print('✅ Navigation after home executed');
            } catch (e) {
              print('❌ Navigation after home failed: $e');
            }
          });
        } catch (homeError) {
          print('❌ Navigation to home also failed: $homeError');
        }
      }
    }
  }

  /// Navigate based on notification data
  static void _navigateFromData(Map<String, dynamic> data) async {
    try {
      print('🔔 _navigateFromData called with data: $data');
      
      // Handle nested data: some backends put data inside a "data" key as JSON string
      Map<String, dynamic> resolvedData = data;
      if (data['data'] != null) {
        final inner = data['data'];
        if (inner is String) {
          try {
            resolvedData = jsonDecode(inner) as Map<String, dynamic>;
          } catch (_) {}
        } else if (inner is Map<String, dynamic>) {
          resolvedData = inner;
        }
      }

      // Check if there's a type field in data
      final type = resolvedData['type']?.toString().toLowerCase();
      final id = resolvedData['id']?.toString();
      final serviceType = resolvedData['serviceType']?.toString().toLowerCase();

      print('🔔 Parsed: type=$type, id=$id, serviceType=$serviceType');

      // Support multiple key names for document ID. Untuk surat masuk/disposisi prioritas sm_id,
      // untuk surat keluar/koreksi prioritas sk_id, agar redirect ke surat yang sesuai id-nya.
      final smIdRaw = (resolvedData['sm_id'] ?? resolvedData['smId'])?.toString().trim() ?? '';
      final skIdRaw = (resolvedData['sk_id'] ?? resolvedData['skId'])?.toString().trim() ?? '';
      final docIdRaw = (resolvedData['document_id'] ?? resolvedData['documentId'])?.toString().trim() ?? '';
      final idRaw = (id ?? '').toString().trim();
      final isSuratMasukOrDisposisi = type == 'surat_masuk' || type == 'disposisi' || type == 'nusareka';
      String? effectiveId;
      if (isSuratMasukOrDisposisi) {
        effectiveId = smIdRaw.isNotEmpty ? smIdRaw : (idRaw.isNotEmpty ? idRaw : (docIdRaw.isNotEmpty ? docIdRaw : null));
      } else {
        effectiveId = skIdRaw.isNotEmpty ? skIdRaw : (idRaw.isNotEmpty ? idRaw : (docIdRaw.isNotEmpty ? docIdRaw : null));
      }
      if (type == null || effectiveId == null || effectiveId.isEmpty) {
        print('⚠️ Missing type or id in notification data. Type: $type, ID: $effectiveId');
        // Navigate to notifications screen instead of doing nothing
        SchedulerBinding.instance.addPostFrameCallback((_) {
          try {
            AppRouter.router.push('/notifications');
          } catch (e) {
            print('❌ Failed to navigate to notifications: $e');
          }
        });
        return;
      }
      
      // Build navigation path early to check for duplicates
      String navigationPath;
      switch (type) {
        case 'hps_approval':
        case 'hps':
          navigationPath = '/approval?serviceKey=hps&pushId=$id';
          break;

        case 'ppab_approval':
        case 'ppab':
        case 'pr_approval':
        case 'pr':
          navigationPath = '/approval?serviceKey=ppab&pushId=$id';
          break;

        case 'spp_approval':
        case 'spp':
          navigationPath = '/approval?serviceKey=spp&pushId=$id';
          break;

        case 'voucher_approval':
        case 'voucher':
          navigationPath = '/approval?serviceKey=voucher&pushId=$id';
          break;

        case 'surat_masuk':
        case 'disposisi':
        case 'nusareka':
        case 'surat_keluar':
        case 'koreksi_surat':
          // Nusareka: navigasi ke detail bila ada id. type=disposisi → detail disposisi (fromDisposisiList).
          // type=surat_masuk/nusareka → Surat Masuk; type=surat_keluar/koreksi_surat → Surat Keluar
          final docId = effectiveId;
          if (docId.isNotEmpty) {
            final isSuratKeluar = type == 'surat_keluar' || type == 'koreksi_surat';
            // Jika notif surat_masuk tapi payload id = sk_id (fallback kirim tanpa sm_id), redirect ke surat keluar agar surat yang dibuka sesuai
            final bool suratMasukPayloadUsesSkId = (type == 'surat_masuk' || type == 'nusareka') &&
                skIdRaw.isNotEmpty &&
                (smIdRaw == skIdRaw || idRaw == skIdRaw || docId == skIdRaw);
            if (isSuratKeluar || suratMasukPayloadUsesSkId) {
              final idForNav = suratMasukPayloadUsesSkId ? skIdRaw : docId;
              final subMod = (resolvedData['sub_module'] ?? resolvedData['subModule'] ?? '').toString().toLowerCase();
              final title = (resolvedData['title'] ?? resolvedData['notification_title'] ?? '').toString().toLowerCase();
              final body = (resolvedData['body'] ?? resolvedData['message'] ?? resolvedData['notification_body'] ?? '').toString().toLowerCase();
              final fromKoreksi = type == 'koreksi_surat' ||
                  subMod.contains('koreksi') ||
                  title.contains('koreksi') ||
                  body.contains('koreksi') ||
                  body.contains('periksa') ||
                  body.contains('draft') ||
                  suratMasukPayloadUsesSkId;
              navigationPath = (fromKoreksi || type == 'surat_keluar' || type == 'nusareka' || suratMasukPayloadUsesSkId)
                  ? '/nusareka/surat-keluar/$idForNav?fromKoreksi=true&fromPushNotif=true'
                  : '/nusareka/surat-keluar/$idForNav?fromPushNotif=true';
            } else {
              // disposisi → buka detail disposisi (fromDisposisi=true)
              final fromDisposisi = type == 'disposisi';
              navigationPath = fromDisposisi
                  ? '/nusareka/surat-masuk/$docId?fromDisposisi=true&fromPushNotif=true'
                  : '/nusareka/surat-masuk/$docId?fromPushNotif=true';
            }
          } else {
            navigationPath = '/notifications?tab=riwayat';
          }
          break;

        default:
          print('⚠️ Unknown notification type: $type');
          // Navigate to notifications screen for unknown types
          SchedulerBinding.instance.addPostFrameCallback((_) {
            try {
              AppRouter.router.push('/notifications');
            } catch (e) {
              print('❌ Failed to navigate to notifications: $e');
            }
          });
          return;
      }
      
      // CRITICAL: For notification navigation, always allow it
      // Don't block navigation based on previous navigation state
      // This ensures notification taps always work, even after approve actions
      final now = DateTime.now();
      
      // Only prevent very recent duplicate navigations (within 500ms) to prevent double-tap
      if (_lastNavigationPath == navigationPath && 
          _lastNavigationTimestamp != null &&
          now.difference(_lastNavigationTimestamp!).inMilliseconds < 500) {
        print('⏭️ Skipping very recent duplicate navigation (${now.difference(_lastNavigationTimestamp!).inMilliseconds}ms ago)');
        return;
      }
      
      // CRITICAL: Always allow navigation from notification
      // Clear any stale flags that might block navigation
      _isNavigatingFromNotification = false; // Clear to ensure navigation happens
      
      // Update last navigation tracking BEFORE async operations
      _lastNavigationPath = navigationPath;
      _lastNavigationTimestamp = now;
      print('📍 Navigation tracking updated: $navigationPath at ${now.millisecondsSinceEpoch}');
      
      // Set flag AFTER updating tracking to prevent immediate duplicate
      _isNavigatingFromNotification = true;

      // Mark as read immediately. Untuk Nusareka gunakan format nusareka:SubModule:docId
      // agar history di tab Riwayat ikut dibaca. Untuk type nusareka, tandai keduanya.
      try {
        if (type == 'surat_masuk' || type == 'disposisi' || type == 'nusareka' ||
            type == 'surat_keluar' || type == 'koreksi_surat') {
          if (type == 'surat_masuk' || type == 'disposisi' || type == 'nusareka') {
            final sub = type == 'surat_masuk' ? 'Surat Masuk' : (type == 'disposisi' ? 'Disposisi' : null);
            if (sub != null) {
              await ApprovalNotificationsService.markSeen('nusareka:$sub:$effectiveId');
            } else {
              await ApprovalNotificationsService.markSeen('nusareka:Surat Masuk:$effectiveId');
              await ApprovalNotificationsService.markSeen('nusareka:Disposisi:$effectiveId');
            }
          } else {
            final sub = type == 'surat_keluar' ? 'Surat Keluar' : 'Koreksi Surat';
            await ApprovalNotificationsService.markSeen('nusareka:$sub:$effectiveId');
          }
          print('✅ Marked Nusareka notification as read');
        } else {
          final serviceTypeStr = serviceType?.isNotEmpty == true
              ? serviceType!
              : (type.contains('_') ? type.split('_').first : type);
          await ApprovalNotificationsService.markSeen('$serviceTypeStr:$effectiveId');
          print('✅ Marked notification as read: $serviceTypeStr:$effectiveId');
        }
      } catch (e) {
        print('⚠️ Failed to mark notification as read: $e');
      }

      // Update badge counter real-time (async, don't wait)
      ApprovalNotificationBadgeService.refreshBadgeCount().then((_) {
        print('📊 Badge count updated real-time');
      }).catchError((e) {
        print('⚠️ Failed to update badge counter: $e');
      });

      print('🚀 Navigating to: $navigationPath');
      
      // CRITICAL: Navigate immediately FIRST, then check auth
      // This ensures navigation happens even if there's an error in auth check
      print('🔄 Executing navigation immediately (foreground notification)...');
      print('   Navigation path: $navigationPath');
      print('   Current _isNavigatingFromNotification: $_isNavigatingFromNotification');
      
      try {
        // CRITICAL: Always execute navigation - don't let any flags block it
        _isNavigatingFromNotification = false;
        
        print('🚀 Calling _performNavigation with path: $navigationPath');
        _performNavigation(navigationPath);
        print('✅ Navigation executed successfully');
        
        // Set flag after navigation to prevent immediate duplicate
        _isNavigatingFromNotification = true;
      } catch (e, stackTrace) {
        print('❌ Navigation failed: $e');
        print('Stack trace: $stackTrace');
        // Try again with push as fallback
        try {
          print('🔄 Trying navigation with push() as fallback...');
          AppRouter.router.push(navigationPath);
          print('✅ Navigation with push() succeeded as fallback');
          _isNavigatingFromNotification = true;
        } catch (pushError) {
          print('❌ Navigation with push() also failed: $pushError');
          // Last resort: try go() directly
          try {
            print('🔄 Trying navigation with go() directly...');
            AppRouter.router.go(navigationPath);
            print('✅ Navigation with go() succeeded as last resort');
            _isNavigatingFromNotification = true;
          } catch (goError) {
            print('❌ Navigation with go() also failed: $goError');
            _isNavigatingFromNotification = false;
          }
        }
      }
      
      // Check if user is authenticated (has SPP token) after navigation
      // This is just for logging, navigation already happened
      print('🔍 Loading token after navigation (for verification)...');
      try {
        await ApiService.loadToken();
        print('✅ Token loaded successfully');
      } catch (e) {
        print('⚠️ Error loading token: $e');
      }
      
      // Reset flag after navigation completes (with delay to prevent immediate duplicate)
      Future.delayed(const Duration(seconds: 2), () {
        _isNavigatingFromNotification = false;
        print('✅ Reset _isNavigatingFromNotification flag after _navigateFromData');
      });
    } catch (e, stackTrace) {
      print('❌ Error navigating from notification: $e');
      print('Stack trace: $stackTrace');
      // Fallback: try to navigate directly even if there's an error
      try {
        print('🔄 Attempting direct navigation as fallback...');
        final type = data['type']?.toString().toLowerCase();
        final id = data['id']?.toString();
        final smId = (data['sm_id'] ?? data['smId'])?.toString();
        final docId = (data['document_id'] ?? data['documentId'])?.toString();
        final effectiveIdFallback = (id != null && id.isNotEmpty)
            ? id
            : ((smId != null && smId.isNotEmpty) ? smId : ((docId != null && docId.isNotEmpty) ? docId : null));
        if (type != null && effectiveIdFallback != null) {
          String? fallbackPath;
          if (type.contains('ppab') || type.contains('pr')) {
            fallbackPath = '/approval?serviceKey=ppab&pushId=$effectiveIdFallback';
          } else if (type.contains('spp')) {
            fallbackPath = '/approval?serviceKey=spp&pushId=$effectiveIdFallback';
          } else if (type.contains('hps')) {
            fallbackPath = '/approval?serviceKey=hps&pushId=$effectiveIdFallback';
          } else if (type.contains('voucher')) {
            fallbackPath = '/approval?serviceKey=voucher&pushId=$effectiveIdFallback';
          } else if (type.contains('surat_masuk') || type.contains('disposisi') || type.contains('nusareka') ||
              type.contains('surat_keluar') || type.contains('koreksi_surat')) {
            final isSuratKeluar = type.contains('surat_keluar') || type.contains('koreksi_surat');
            final skId = (data['sk_id'] ?? data['skId'])?.toString().trim() ?? '';
            final smIdVal = (data['sm_id'] ?? data['smId'])?.toString().trim() ?? '';
            final suratMasukUsesSkId = (type.contains('surat_masuk') || type.contains('nusareka')) &&
                skId.isNotEmpty &&
                (smIdVal == skId || (id ?? '') == skId || effectiveIdFallback == skId);
            if (isSuratKeluar || suratMasukUsesSkId) {
              final idNav = suratMasukUsesSkId ? skId : effectiveIdFallback;
              fallbackPath = '/nusareka/surat-keluar/$idNav?fromKoreksi=true&fromPushNotif=true';
            } else {
              final fromDisp = type.contains('disposisi');
              fallbackPath = fromDisp
                  ? '/nusareka/surat-masuk/$effectiveIdFallback?fromDisposisi=true&fromPushNotif=true'
                  : '/nusareka/surat-masuk/$effectiveIdFallback?fromPushNotif=true';
            }
          }
          
          if (fallbackPath != null) {
            print('🚀 Attempting fallback navigation to: $fallbackPath');
            _performNavigation(fallbackPath);
            print('✅ Fallback navigation executed');
            return;
          }
        }
      } catch (fallbackError) {
        print('❌ Fallback navigation also failed: $fallbackError');
      }
      
      // Last resort: navigate to notifications screen
      SchedulerBinding.instance.addPostFrameCallback((_) {
        try {
          print('⚠️ Falling back to notifications screen');
          AppRouter.router.push('/notifications');
        } catch (finalError) {
          print('❌ Final fallback navigation also failed: $finalError');
        }
      });
    }
  }


  /// Navigate from payload string (for foreground notifications)
  static void _navigateFromPayload(String payload) {
    try {
      print('🔔 Notification tapped from foreground');
      print('   Payload: $payload');
      print('   Payload type: ${payload.runtimeType}');
      print('   Payload length: ${payload.length}');
      
      // Parse JSON payload
      if (payload.isEmpty) {
        print('⚠️ Payload is empty');
        // Try to use last foreground message as fallback
        if (_lastForegroundMessage != null && _lastForegroundMessage!.data.isNotEmpty) {
          print('🔄 Using last foreground message data as fallback');
          print('   Last message data: ${_lastForegroundMessage!.data}');
          _navigateFromData(_lastForegroundMessage!.data);
          return;
        }
        print('⚠️ No fallback data, navigating to notifications');
        SchedulerBinding.instance.addPostFrameCallback((_) {
          try {
            AppRouter.router.push('/notifications');
          } catch (e) {
            print('❌ Failed to navigate: $e');
          }
        });
        return;
      }

      // Try to parse as JSON
      Map<String, dynamic>? data;
      try {
        data = jsonDecode(payload) as Map<String, dynamic>;
        print('✅ Successfully parsed JSON payload: $data');
      } catch (e) {
        // If JSON parsing fails, try to parse string representation like "{key: value}"
        print('⚠️ Failed to parse JSON: $e');
        print('   Attempting to parse as string representation...');
        
        // Try to extract data from string like "{serviceType: ppab, id: 12230, type: ppab_approval}"
        try {
          // Remove curly braces and split by comma
          final cleaned = payload.replaceAll('{', '').replaceAll('}', '').trim();
          final Map<String, dynamic> parsedData = {};
          
          for (final part in cleaned.split(',')) {
            final trimmed = part.trim();
            if (trimmed.contains(':')) {
              final keyValue = trimmed.split(':');
              if (keyValue.length == 2) {
                final key = keyValue[0].trim();
                final value = keyValue[1].trim();
                parsedData[key] = value;
              }
            }
          }
          
          if (parsedData.isNotEmpty) {
            print('✅ Parsed from string representation: $parsedData');
            data = parsedData;
          } else {
            throw Exception('Could not parse string representation');
          }
        } catch (parseError) {
          print('❌ Failed to parse string representation: $parseError');
          // Try to use last foreground message as fallback
          if (_lastForegroundMessage != null && _lastForegroundMessage!.data.isNotEmpty) {
            print('🔄 Using last foreground message data as fallback after parse error');
            print('   Last message data: ${_lastForegroundMessage!.data}');
            SchedulerBinding.instance.addPostFrameCallback((_) {
              _navigateFromData(_lastForegroundMessage!.data);
            });
            return;
          }
          // Fallback: navigate to notifications
          SchedulerBinding.instance.addPostFrameCallback((_) {
            try {
              AppRouter.router.push('/notifications');
            } catch (e) {
              print('❌ Failed to navigate: $e');
            }
          });
          return;
        }
      }

      // CRITICAL: Navigate immediately using parsed data
      // Execute navigation directly without delay to ensure it happens
      print('🔄 Executing navigation from parsed payload (foreground notification)...');
      print('   Parsed data: $data');
      // Execute navigation immediately without SchedulerBinding
      // This ensures navigation happens even if app is restarting
      _navigateFromData(data);
    } catch (e, stackTrace) {
      print('❌ Error navigating from payload: $e');
      print('Stack trace: $stackTrace');
      // Fallback to notifications screen
      SchedulerBinding.instance.addPostFrameCallback((_) {
        try {
          AppRouter.router.push('/notifications');
        } catch (_) {
          // Ignore navigation errors
        }
      });
    }
  }

  /// Start polling for notification taps (fallback mechanism)
  /// This polls getNotificationAppLaunchDetails to detect notification taps
  /// when onDidReceiveNotificationResponse doesn't fire
  static void _startNotificationTapPolling() {
    if (_localNotifications == null) {
      print('⚠️ Cannot start polling - _localNotifications is null');
      return;
    }
    
    print('🔄 Starting notification tap polling...');
    print('   Last payload: $_lastNotificationPayload');
    print('   Last timestamp: $_lastNotificationTimestamp');
    
    int pollCount = 0;
    const maxPolls = 30; // Poll for 15 seconds (30 * 500ms) - increased for better detection
    const pollInterval = 300; // Poll every 300ms for faster detection
    
    Timer.periodic(const Duration(milliseconds: pollInterval), (timer) {
      pollCount++;
      
      if (pollCount > maxPolls) {
        print('⏹️ Polling stopped after $maxPolls attempts (${maxPolls * pollInterval / 1000}s)');
        timer.cancel();
        return;
      }
      
      // Only check if we have a recent notification
      if (_lastNotificationPayload != null && _lastNotificationTimestamp != null) {
        final timeSinceNotification = DateTime.now().difference(_lastNotificationTimestamp!);
        
        // Only check notifications from the last 30 seconds (increased window)
        if (timeSinceNotification.inSeconds < 30) {
          _localNotifications!.getNotificationAppLaunchDetails().then((launchDetails) {
            if (launchDetails?.didNotificationLaunchApp ?? false) {
              final response = launchDetails!.notificationResponse;
              if (response != null && 
                  response.payload != null && 
                  response.payload!.isNotEmpty) {
                // CRITICAL: Use the response payload directly instead of matching
                // This handles cases where payload might be slightly different but still valid
                // Also check if this is a recent notification tap (within 30 seconds)
                if (timeSinceNotification.inSeconds < 30 && !_isNavigatingFromNotification) {
                  // Parse the payload to extract ID and verify it's a valid notification
                  try {
                    final payloadData = jsonDecode(response.payload!);
                    final payloadId = payloadData['id']?.toString();
                    final payloadServiceType = payloadData['serviceType']?.toString();
                    final payloadType = payloadData['type']?.toString();
                    
                    // Verify it's a supported notification (approval or nusareka/disposisi)
                    final isApproval = payloadType == 'ppab_approval' || payloadType == 'pr_approval' ||
                        payloadType == 'hps_approval' || payloadType == 'spp_approval' || payloadType == 'voucher_approval';
                    final isNusareka = payloadType == 'disposisi' || payloadType == 'surat_masuk' ||
                        payloadType == 'surat_keluar' || payloadType == 'koreksi_surat' || payloadType == 'nusareka';
                    if (isApproval || isNusareka) {
                      print('🔄 POLLING: Detected notification tap via getNotificationAppLaunchDetails');
                      print('   Payload: ${response.payload}');
                      print('   ID: $payloadId, ServiceType: $payloadServiceType, Type: $payloadType');
                      print('   Time since notification: ${timeSinceNotification.inSeconds}s');
                      print('   Poll count: $pollCount');
                      
                      // Navigate using the payload from response (not stored payload)
                      _isNavigatingFromNotification = true;
                      _lastNavigationTimestamp = DateTime.now();
                      _navigateFromPayload(response.payload!);
                      
                      // Cancel polling since we found the tap
                      timer.cancel();
                      
                      // Reset flag after navigation
                      Future.delayed(const Duration(seconds: 2), () {
                        _isNavigatingFromNotification = false;
                        print('✅ Reset _isNavigatingFromNotification flag after polling navigation');
                      });
                      return; // Exit early
                    } else {
                      if (pollCount % 5 == 0) {
                        print('⚠️ Polling: Invalid notification type (poll count: $pollCount)');
                        print('   Got: ${response.payload}');
                      }
                    }
                  } catch (e) {
                    // If parsing fails, still try to navigate if payload looks valid
                    if (response.payload!.contains('"id"') && response.payload!.contains('"type"')) {
                      print('🔄 POLLING: Detected notification tap (fallback - parse error: $e)');
                      print('   Payload: ${response.payload}');
                      print('   Time since notification: ${timeSinceNotification.inSeconds}s');
                      print('   Poll count: $pollCount');
                      
                      _isNavigatingFromNotification = true;
                      _lastNavigationTimestamp = DateTime.now();
                      _navigateFromPayload(response.payload!);
                      
                      timer.cancel();
                      Future.delayed(const Duration(seconds: 2), () {
                        _isNavigatingFromNotification = false;
                        print('✅ Reset _isNavigatingFromNotification flag after polling navigation');
                      });
                      return;
                    } else if (pollCount % 5 == 0) {
                      print('⚠️ Polling: Cannot parse payload (poll count: $pollCount): $e');
                    }
                  }
                } else if (timeSinceNotification.inSeconds >= 30) {
                  print('⏭️ Polling: Notification too old (${timeSinceNotification.inSeconds}s)');
                  timer.cancel();
                } else if (_isNavigatingFromNotification) {
                  if (pollCount % 5 == 0) {
                    print('⏭️ Polling: Already navigating (poll count: $pollCount)');
                  }
                }
            } else {
              if (pollCount % 5 == 0) { // Log every 5 polls to reduce spam
                print('🔄 Polling: No valid response yet (poll count: $pollCount)');
              }
            }
          } else {
            // CRITICAL: didNotificationLaunchApp is false - this means app is in foreground
            // For foreground notifications, onDidReceiveNotificationResponse should handle it
            // But if it doesn't fire, we need a fallback mechanism
            // Try to detect tap by checking if notification was recently shown and user might have tapped it
            if (pollCount % 10 == 0) { // Check every 3 seconds (10 * 300ms)
              print('🔄 Polling: didNotificationLaunchApp is false (foreground) - poll count: $pollCount');
              print('   ⚠️ Handler onDidReceiveNotificationResponse should handle foreground taps');
              print('   ⚠️ If handler doesn\'t fire, notification tap may not be detected');
              
              // FALLBACK: If notification is very recent (< 3 seconds) and handler didn't fire,
              // and we're not already navigating, try to use stored payload as fallback
              // This handles cases where handler doesn't fire but notification was actually tapped
              if (timeSinceNotification.inSeconds < 3 && 
                  !_isNavigatingFromNotification && 
                  _lastNotificationPayload != null && 
                  _lastNotificationPayload!.isNotEmpty) {
                print('🔄 FALLBACK: Attempting navigation using stored payload (handler may not have fired)');
                print('   Time since notification: ${timeSinceNotification.inSeconds}s');
                print('   Payload: $_lastNotificationPayload');
                
                // Only do this once per notification (check if we've already tried)
                // Use a flag to prevent multiple attempts
                if (!_hasTriedFallbackNavigation) {
                  _hasTriedFallbackNavigation = true;
                  _isNavigatingFromNotification = true;
                  _lastNavigationTimestamp = DateTime.now();
                  
                  SchedulerBinding.instance.addPostFrameCallback((_) {
                    _navigateFromPayload(_lastNotificationPayload!);
                  });
                  
                  timer.cancel();
                  Future.delayed(const Duration(seconds: 2), () {
                    _isNavigatingFromNotification = false;
                    _hasTriedFallbackNavigation = false;
                    print('✅ Reset flags after fallback navigation');
                  });
                  return;
                }
              }
            }
          }
          }).catchError((error) {
            print('❌ Error in polling: $error');
          });
        } else {
          // Notification is too old, cancel polling
          print('⏹️ Polling stopped - notification too old (${timeSinceNotification.inSeconds}s)');
          timer.cancel();
        }
      } else {
        // No recent notification, cancel polling
        print('⏹️ Polling stopped - no recent notification');
        timer.cancel();
      }
    });
  }

  /// Get current FCM token
  static Future<String?> getToken() async {
    if (_messaging == null) {
      await initialize();
    }
    return await _messaging?.getToken();
  }

  /// Check if there was a recent navigation from notification to an approval screen.
  /// Used by SplashScreen to avoid overriding deep-link navigation with a late redirect to home.
  static bool hasRecentApprovalNavigation({Duration maxAge = const Duration(seconds: 10)}) {
    try {
      if (_lastNavigationPath == null ||
          _lastNavigationTimestamp == null) {
        return false;
      }
      // Only care about navigation that went to approval screens
      if (!_lastNavigationPath!.startsWith('/approval')) {
        return false;
      }
      final age = DateTime.now().difference(_lastNavigationTimestamp!);
      if (age > maxAge) {
        return false;
      }
      print('✅ Detected recent approval navigation from notification: '
          'path=$_lastNavigationPath, age=${age.inMilliseconds}ms');
      return true;
    } catch (e) {
      // Be defensive – never let this helper throw
      print('⚠️ hasRecentApprovalNavigation error: $e');
      return false;
    }
  }

  /// Check if there's a pending navigation (and it's still valid, not stale)
  static bool hasPendingNavigation() {
    if (_pendingNavigationPath == null || _pendingNavigationPath!.isEmpty) {
      return false;
    }
    
    // Check if pending navigation is not stale (set within last 2 minutes)
    // This ensures only very recent notification clicks trigger redirect
    if (_pendingNavigationTimestamp != null) {
      final age = DateTime.now().difference(_pendingNavigationTimestamp!);
      if (age.inMinutes > 2) {
        print('⚠️ Pending navigation is stale (${age.inMinutes} minutes old), clearing...');
        _pendingNavigationPath = null;
        _pendingNavigationTimestamp = null;
        return false;
      }
      print('✅ Pending navigation exists (${age.inSeconds} seconds old)');
    } else {
      // If no timestamp, it's likely from old session, clear it
      print('⚠️ Pending navigation has no timestamp, clearing stale data...');
      _pendingNavigationPath = null;
      return false;
    }
    
    return true;
  }

  /// Check if pending navigation is very recent (within 30 seconds)
  /// This is used to determine if login is from notification click
  static bool isPendingNavigationVeryRecent() {
    if (_pendingNavigationPath == null || _pendingNavigationPath!.isEmpty) {
      return false;
    }
    
    if (_pendingNavigationTimestamp != null) {
      final age = DateTime.now().difference(_pendingNavigationTimestamp!);
      if (age.inSeconds <= 30) {
        print('✅ Pending navigation is very recent (${age.inSeconds} seconds old)');
        return true;
      } else {
        print('⚠️ Pending navigation is not very recent (${age.inSeconds} seconds old, > 30s)');
        return false;
      }
    }
    
    return false;
  }

  /// Check and execute pending navigation after login
  /// This should be called after successful login
  /// Only executes if pending navigation is very recent (within 30 seconds)
  static void checkPendingNavigation() {
    if (!hasPendingNavigation()) {
      print('ℹ️ No valid pending navigation to execute');
      return;
    }
    
    // Double check: only execute if very recent (within 30 seconds)
    if (!isPendingNavigationVeryRecent()) {
      print('⚠️ Pending navigation is not very recent, clearing instead of executing');
      clearPendingNavigation();
      return;
    }
    
    print('🔄 Executing pending navigation: $_pendingNavigationPath');
    final path = _pendingNavigationPath!;
    _pendingNavigationPath = null; // Clear after use
    _pendingNavigationTimestamp = null;
    
    // Wait a bit for login screen to finish navigation
    Future.delayed(const Duration(milliseconds: 500), () {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _performNavigation(path);
      });
    });
  }

  /// Clear pending navigation (e.g., if user cancels login or login normally)
  static void clearPendingNavigation() {
    _pendingNavigationPath = null;
    _pendingNavigationTimestamp = null;
    print('🗑️ Cleared pending navigation');
  }
}
