import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

class BiometricAuthService {
  static final LocalAuthentication _auth = LocalAuthentication();

  /// Mengecek apakah device mendukung biometric authentication
  Future<bool> isBiometricAvailable() async {
    try {
      final isAvailable = await _auth.canCheckBiometrics;
      final isDeviceSupported = await _auth.isDeviceSupported();
      return isAvailable || isDeviceSupported;
    } catch (e) {
      print('Error checking biometric availability: $e');
      return false;
    }
  }

  /// Mengambil daftar jenis biometric yang tersedia
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (e) {
      print('Error getting available biometrics: $e');
      return [];
    }
  }

  /// Mengautentikasi dengan biometric (fingerprint, Face ID, PIN)
  Future<bool> authenticate({
    String reason = 'Verifikasi identitas Anda untuk login',
    bool useErrorDialogs = true,
    bool stickyAuth = true,
  }) async {
    try {
      // Cek apakah biometric tersedia
      final isAvailable = await isBiometricAvailable();
      if (!isAvailable) {
        print('Biometric tidak tersedia di device ini');
        return false;
      }

      // Lakukan autentikasi. sensitiveTransaction: false agar setelah wajah/sidik jari terverifikasi langsung lanjut (tanpa dialog konfirmasi tambahan di Android).
      final authenticated = await _auth.authenticate(
        localizedReason: reason,
        options: AuthenticationOptions(
          useErrorDialogs: useErrorDialogs,
          stickyAuth: stickyAuth,
          biometricOnly: false, // Allow PIN/password as fallback
          sensitiveTransaction: false,
        ),
      );

      return authenticated;
    } on PlatformException catch (e) {
      print('Platform exception during biometric auth: $e');
      return false;
    } catch (e) {
      print('Error during biometric authentication: $e');
      return false;
    }
  }

  /// Mendapatkan pesan yang sesuai untuk jenis biometric
  String getBiometricReason() {
    return 'Verifikasi identitas Anda untuk login menggunakan biometrik atau PIN device';
  }

  /// Pesan verifikasi saat user memilih login dengan sidik jari
  String getReasonForFingerprint() {
    return 'Verifikasi sidik jari Anda untuk login';
  }

  /// Pesan verifikasi saat user memilih login dengan wajah
  String getReasonForFace() {
    return 'Verifikasi wajah Anda untuk login';
  }

  /// Mengecek apakah user sudah melakukan autentikasi di sistem device
  Future<bool> stopAuthentication() async {
    try {
      return await _auth.stopAuthentication();
    } catch (e) {
      print('Error stopping authentication: $e');
      return false;
    }
  }
}
