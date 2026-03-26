import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class CredentialStorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(),
  );

  // Keys untuk storage
  static const String _usernameKey = 'saved_username';
  static const String _passwordKey = 'saved_password';
  static const String _rememberMeKey = 'remember_me_enabled';

  /// Menyimpan username dan password secara aman
  Future<void> saveCredentials({
    required String username,
    required String password,
  }) async {
    try {
      await Future.wait([
        _storage.write(key: _usernameKey, value: username),
        _storage.write(key: _passwordKey, value: password),
        _storage.write(key: _rememberMeKey, value: 'true'),
      ]);
    } catch (e) {
      throw Exception('Gagal menyimpan kredensial: $e');
    }
  }

  /// Mengambil username yang tersimpan
  Future<String?> getSavedUsername() async {
    try {
      return await _storage.read(key: _usernameKey);
    } catch (e) {
      print('Error membaca username: $e');
      return null;
    }
  }

  /// Mengambil password yang tersimpan
  Future<String?> getSavedPassword() async {
    try {
      return await _storage.read(key: _passwordKey);
    } catch (e) {
      print('Error membaca password: $e');
      return null;
    }
  }

  /// Mengecek apakah remember me aktif
  Future<bool> isRememberMeEnabled() async {
    try {
      final value = await _storage.read(key: _rememberMeKey);
      return value == 'true';
    } catch (e) {
      return false;
    }
  }

  /// Mengecek apakah ada kredensial tersimpan (untuk tombol login fingerprint)
  Future<bool> hasStoredCredentials() async {
    try {
      if (!await isRememberMeEnabled()) return false;
      final username = await getSavedUsername();
      return username != null && username.trim().isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Mengambil semua kredensial yang tersimpan
  Future<Map<String, String?>> getSavedCredentials() async {
    try {
      final username = await getSavedUsername();
      final password = await getSavedPassword();
      final rememberMe = await isRememberMeEnabled();

      if (rememberMe && username != null && password != null) {
        return {
          'username': username,
          'password': password,
        };
      }
      return {};
    } catch (e) {
      print('Error membaca kredensial: $e');
      return {};
    }
  }

  /// Menghapus semua kredensial yang tersimpan
  Future<void> clearCredentials() async {
    try {
      await Future.wait([
        _storage.delete(key: _usernameKey),
        _storage.delete(key: _passwordKey),
        _storage.delete(key: _rememberMeKey),
      ]);
    } catch (e) {
      print('Error menghapus kredensial: $e');
    }
  }
}
