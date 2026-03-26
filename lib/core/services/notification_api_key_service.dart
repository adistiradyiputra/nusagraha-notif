import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class NotificationApiKeyService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(),
  );

  // Static API key untuk notification (tidak akan berubah)
  static const String _staticApiKey = '9f3c1a8d2b764e1f9a4c7e3b5d6082f1c9a7d4b3e6f1a2c8d9b4e7f3c1a8d2b';
  static const String _apiKeyStorageKey = 'notification_api_key';

  /// Inisialisasi API key statis (dipanggil saat app start)
  /// API key ini akan tersimpan secara persistent dan tidak akan dihapus saat logout
  static Future<void> initialize() async {
    try {
      // Cek apakah API key sudah tersimpan
      final existingKey = await _storage.read(key: _apiKeyStorageKey);
      
      if (existingKey == null || existingKey.isEmpty) {
        // Simpan API key statis jika belum ada
        await _storage.write(key: _apiKeyStorageKey, value: _staticApiKey);
        print('✅ Notification API Key berhasil disimpan secara persistent');
      } else if (existingKey != _staticApiKey) {
        // Update jika berbeda (untuk maintenance)
        await _storage.write(key: _apiKeyStorageKey, value: _staticApiKey);
        print('✅ Notification API Key berhasil diupdate');
      } else {
        print('✅ Notification API Key sudah tersimpan dan valid');
      }
    } catch (e) {
      print('❌ Error initializing Notification API Key: $e');
      // Jangan throw error, gunakan static value sebagai fallback
    }
  }

  /// Mengambil API key untuk notification
  /// API key ini statis dan tidak akan berubah, tidak akan dihapus saat logout
  static Future<String> getApiKey() async {
    try {
      final apiKey = await _storage.read(key: _apiKeyStorageKey);
      
      // Jika tidak ada di storage, gunakan static value dan simpan
      if (apiKey == null || apiKey.isEmpty) {
        await _storage.write(key: _apiKeyStorageKey, value: _staticApiKey);
        return _staticApiKey;
      }
      
      return apiKey;
    } catch (e) {
      print('⚠️ Error reading Notification API Key: $e');
      // Fallback ke static value jika error
      return _staticApiKey;
    }
  }

  /// Get API key synchronously (menggunakan static value sebagai fallback)
  /// Gunakan ini jika tidak bisa async
  static String getStaticApiKey() {
    return _staticApiKey;
  }

  /// Memastikan API key tersimpan (dipanggil saat app start)
  /// Method ini dipanggil untuk memastikan API key sudah tersimpan
  /// Tidak akan menghapus API key yang sudah ada
  static Future<void> ensureApiKeySaved() async {
    try {
      final existingKey = await _storage.read(key: _apiKeyStorageKey);
      
      if (existingKey == null || existingKey.isEmpty) {
        await _storage.write(key: _apiKeyStorageKey, value: _staticApiKey);
      }
    } catch (e) {
      print('⚠️ Error ensuring Notification API Key saved: $e');
      // Silent fail - akan menggunakan static value sebagai fallback
    }
  }
}
