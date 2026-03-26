import 'dart:convert';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/auth/domain/entities/user.dart';
import '../services/api_service.dart';
import '../constants/api_constants.dart';

class DeviceRegistrationService {
  static const String _deviceTokenKey = 'fcm_device_token';
  static FirebaseMessaging? _messaging;

  /// Initialize Firebase Messaging
  static Future<void> initialize() async {
    _messaging = FirebaseMessaging.instance;
    
    // Request permission (especially important for iOS)
    NotificationSettings settings = await _messaging!.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      print('✅ User granted permission for notifications');
    } else if (settings.authorizationStatus == AuthorizationStatus.provisional) {
      print('⚠️ User granted provisional permission');
    } else {
      print('❌ User declined or has not accepted permission');
    }

    // Listen for token refresh
    _messaging!.onTokenRefresh.listen((newToken) {
      print('🔄 FCM Token refreshed: $newToken');
      _handleTokenRefresh(newToken);
    });
  }

  /// Get current FCM token
  static Future<String?> getToken() async {
    if (_messaging == null) {
      await initialize();
    }
    
    try {
      String? token = await _messaging!.getToken();
      if (token != null) {
        await _saveTokenToStorage(token);
        print('✅ FCM Token obtained: ${token.substring(0, 20)}...');
      } else {
        print('⚠️ FCM Token is null');
      }
      return token;
    } catch (e) {
      print('❌ Error getting FCM token: $e');
      return null;
    }
  }

  /// Get device info (type, name)
  static Future<Map<String, String>> _getDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    
    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        return {
          'device_type': 'android',
          'device_name': '${androidInfo.manufacturer} ${androidInfo.model}',
        };
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        return {
          'device_type': 'ios',
          'device_name': iosInfo.name,
        };
      } else {
        return {
          'device_type': 'unknown',
          'device_name': 'Unknown Device',
        };
      }
    } catch (e) {
      print('❌ Error getting device info: $e');
      return {
        'device_type': Platform.isAndroid ? 'android' : (Platform.isIOS ? 'ios' : 'unknown'),
        'device_name': 'Unknown Device',
      };
    }
  }

  /// Register device to backend
  static Future<bool> registerDevice(User user) async {
    try {
      // Get FCM token
      String? token = await getToken();
      if (token == null || token.isEmpty) {
        print('⚠️ Cannot register device: FCM token is null or empty');
        return false;
      }

      // Validate required user data
      if (user.idKar == null || user.idKar!.isEmpty) {
        print('❌ Cannot register device: id_kar is null or empty');
        return false;
      }

      if (user.nik == null || user.nik!.isEmpty) {
        print('⚠️ Warning: nik is null or empty, but continuing...');
      }

      // Get device info
      final deviceInfo = await _getDeviceInfo();

      // Prepare request body
      final requestBody = {
        'nik': user.nik ?? user.idKar ?? '',
        'id_kar': user.idKar!,
        'device_token': token,
        'device_type': deviceInfo['device_type']!,
        'device_name': deviceInfo['device_name']!,
        'nama': user.fullName.isNotEmpty ? user.fullName : (user.nik ?? ''),
      };

      print('📱 Registering device...');
      print('   id_kar: ${requestBody['id_kar']}');
      print('   nik: ${requestBody['nik']}');
      print('   device_type: ${requestBody['device_type']}');
      print('   device_name: ${requestBody['device_name']}');

      // Call backend API (using deviceBaseUrl: localhost:8080)
      final response = await ApiService.postDevice(
        ApiConstants.deviceRegisterEndpoint,
        requestBody,
      );

      if (response['success'] == true || response['status'] == 200 || response['status'] == 'success') {
        print('✅ Device registered successfully');
        await _saveTokenToStorage(token);
        return true;
      } else {
        print('❌ Device registration failed: ${response['message'] ?? 'Unknown error'}');
        return false;
      }
    } catch (e) {
      print('❌ Error registering device: $e');
      // Don't throw error - device registration failure shouldn't block login
      return false;
    }
  }

  /// Deactivate device - HANYA dipanggil pada logout MANUAL (tombol logout).
  /// Tidak dipanggil pada force logout (token expired ~8 jam) agar user tetap
  /// menerima push notifikasi.
  static Future<bool> deactivateDevice() async {
    try {
      // Get current token from storage
      String? token = await _getTokenFromStorage();
      
      if (token == null || token.isEmpty) {
        print('⚠️ Cannot deactivate device: No token found in storage');
        return false;
      }

      // Get user data to retrieve id_kar (required by API)
      String? idKar;
      try {
        final prefs = await SharedPreferences.getInstance();
        final userData = prefs.getString('user_data');
        
        if (userData != null) {
          final Map<String, dynamic> userJson = json.decode(userData);
          idKar = userJson['idKar']?.toString();
        }
      } catch (e) {
        print('⚠️ Warning: Could not get id_kar from stored user data: $e');
      }

      if (idKar == null || idKar.isEmpty) {
        print('⚠️ Cannot deactivate device: id_kar is null or empty');
        // Still try to deactivate with just token, but log warning
      }

      print('📱 Deactivating device...');

      // Prepare request body with required fields
      final requestBody = <String, dynamic>{
        'device_token': token,
      };
      
      // Add id_kar if available (required by API)
      if (idKar != null && idKar.isNotEmpty) {
        requestBody['id_kar'] = idKar;
      }

      // Call backend API (using deviceBaseUrl)
      final response = await ApiService.postDevice(
        ApiConstants.deviceDeactivateEndpoint,
        requestBody,
      );

      // Check for success response (various formats)
      final status = response['status'];
      final success = response['success'];
      final error = response['error'];
      
      if (success == true || 
          status == 200 || 
          status == 'success' ||
          (status is int && status >= 200 && status < 300)) {
        print('✅ Device deactivated successfully');
        await _clearTokenFromStorage();
        return true;
      } else {
        // Extract error message from various response formats
        String errorMessage = 'Unknown error';
        if (response['messages'] != null && response['messages'] is Map) {
          final messages = response['messages'] as Map;
          errorMessage = messages['error']?.toString() ?? 
                        messages['message']?.toString() ?? 
                        errorMessage;
        } else if (response['message'] != null) {
          errorMessage = response['message'].toString();
        } else if (error != null) {
          errorMessage = error.toString();
        }
        
        print('⚠️ Device deactivation failed: $errorMessage');
        // Still clear token from storage even if API call fails
        await _clearTokenFromStorage();
        return false;
      }
    } catch (e) {
      print('❌ Error deactivating device: $e');
      // Still clear token from storage even if API call fails
      await _clearTokenFromStorage();
      return false;
    }
  }

  /// Handle token refresh
  static Future<void> _handleTokenRefresh(String newToken) async {
    try {
      print('🔄 Handling token refresh...');
      
      // Save new token
      await _saveTokenToStorage(newToken);

      // If user is logged in, re-register device with new token
      if (ApiService.token != null && ApiService.token!.isNotEmpty) {
        // Get user data from storage to re-register with new token
        final prefs = await SharedPreferences.getInstance();
        final userData = prefs.getString('user_data');
        
        if (userData != null) {
          try {
            // Parse user data JSON
            final Map<String, dynamic> userJson = json.decode(userData);
            
            // Recreate User object from stored data
            final user = User(
              id: userJson['id'] ?? '',
              username: userJson['username'] ?? '',
              email: userJson['email'] ?? '',
              fullName: userJson['fullName'] ?? '',
              nik: userJson['nik'],
              jabFung: userJson['jabFung'],
              jabStruk: userJson['jabStruk'],
              puslit: userJson['puslit'],
              foto: userJson['foto'],
              idKar: userJson['idKar'],
              noHp: userJson['noHp'],
              kepakaran: userJson['kepakaran'],
              type: userJson['type'],
              lastFung: userJson['lastFung'] != null 
                  ? LastFung.fromJson(userJson['lastFung']) 
                  : null,
              lastGol: userJson['lastGol'] != null 
                  ? LastGol.fromJson(userJson['lastGol']) 
                  : null,
              jmlHki: userJson['jmlHki'],
              jmlGSchoolar: userJson['jmlGSchoolar'],
              jmlPublikasi: userJson['jmlPublikasi'],
              loginSppOrbid: userJson['loginSppOrbid'] != null 
                  ? Map<String, dynamic>.from(userJson['loginSppOrbid']) 
                  : null,
              createdAt: DateTime.parse(userJson['createdAt']),
              updatedAt: DateTime.parse(userJson['updatedAt']),
            );

            // Re-register device with new token (backend will update existing device)
            await registerDevice(user);
            print('✅ Device re-registered with new token');
          } catch (e) {
            print('⚠️ Could not auto re-register device after token refresh: $e');
            print('   Token refreshed but device may need manual re-registration on next login');
          }
        }
      }
    } catch (e) {
      print('❌ Error handling token refresh: $e');
    }
  }

  /// Save token to local storage
  static Future<void> _saveTokenToStorage(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_deviceTokenKey, token);
    } catch (e) {
      print('⚠️ Error saving token to storage: $e');
    }
  }

  /// Get token from local storage
  static Future<String?> _getTokenFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_deviceTokenKey);
    } catch (e) {
      print('⚠️ Error getting token from storage: $e');
      return null;
    }
  }

  /// Clear token from local storage
  static Future<void> _clearTokenFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_deviceTokenKey);
    } catch (e) {
      print('⚠️ Error clearing token from storage: $e');
    }
  }
}
