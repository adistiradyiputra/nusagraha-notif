import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';
import 'notification_api_key_service.dart';

class ApiService {
  static String? _token;
  static const String _tokenKey = 'auth_token';
  
  static String? _sppToken;
  static const String _sppTokenKey = 'spp_auth_token';

  static String? _eofficeToken;
  static const String _eofficeTokenKey = 'eoffice_auth_token';

  static String? get token => _token;
  static String? get sppToken => _sppToken;
  static String? get eofficeToken => _eofficeToken;

  /// Broadcast event ketika session dipaksa logout (mis. token SPP/Orbid expired).
  /// UI layer bisa listen dan redirect ke /login.
  static final StreamController<String> _forceLogoutController =
      StreamController<String>.broadcast();
  static Stream<String> get forceLogoutStream => _forceLogoutController.stream;
  static bool _forceLogoutInProgress = false;

  /// Session timeout: setelah 8 jam sejak login, user harus login ulang.
  static const Duration sessionTimeoutDuration = Duration(hours: 8);
  static const String _loginTimestampKey = 'login_timestamp';

  /// Simpan waktu login (dipanggil setelah login berhasil).
  static Future<void> saveLoginTimestamp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_loginTimestampKey, DateTime.now().millisecondsSinceEpoch);
      print('Session: login timestamp disimpan (timeout ${sessionTimeoutDuration.inHours} jam)');
    } catch (e) {
      print('Warning: gagal menyimpan login timestamp: $e');
    }
  }

  /// Hapus waktu login (dipanggil saat logout / clearAllTokens).
  static Future<void> _clearLoginTimestamp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_loginTimestampKey);
    } catch (e) {
      print('Warning: gagal menghapus login timestamp: $e');
    }
  }

  /// Cek apakah session sudah melebihi 8 jam sejak login.
  /// Return true jika harus force logout (expired atau tidak ada token).
  static Future<bool> isSessionExpired() async {
    if (_token == null || _token!.isEmpty) return false; // Belum login
    try {
      final prefs = await SharedPreferences.getInstance();
      final ts = prefs.getInt(_loginTimestampKey);
      if (ts == null) return true; // Login lama tanpa timestamp, anggap expired
      final loginTime = DateTime.fromMillisecondsSinceEpoch(ts);
      final elapsed = DateTime.now().difference(loginTime);
      if (elapsed >= sessionTimeoutDuration) {
        print('Session: expired setelah ${elapsed.inHours} jam (limit ${sessionTimeoutDuration.inHours} jam)');
        return true;
      }
      return false;
    } catch (e) {
      print('Warning: cek session error: $e');
      return false;
    }
  }

  /// Force logout (mis. SPP/Orbid token expired ~8 jam). SENGaja tidak memanggil
  /// DeviceRegistrationService.deactivateDevice() agar device ID tetap terdaftar
  /// dan user tetap menerima push notifikasi setelah login ulang.
  static Future<void> forceLogout({String reason = 'Session expired'}) async {
    if (_forceLogoutInProgress) return;
    _forceLogoutInProgress = true;
    try {
      await clearAllTokens();
      // Also clear stored user data to avoid stale session state
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('user_data');
      } catch (e) {
        print('Warning: gagal menghapus user_data saat force logout: $e');
      }
    } finally {
      // Notify listeners (UI will redirect)
      _forceLogoutController.add(reason);
      _forceLogoutInProgress = false;
    }
  }
  
  /// Menyimpan token dengan verifikasi dan retry mechanism
  static Future<void> setToken(String token) async {
    if (token.isEmpty) {
      throw Exception('Token tidak boleh kosong');
    }
    
    // Set token di memory terlebih dahulu
    _token = token;
    
    // Simpan ke SharedPreferences dengan retry mechanism
    bool saved = false;
    int retryCount = 0;
    const maxRetries = 3;
    
    while (!saved && retryCount < maxRetries) {
      try {
        final prefs = await SharedPreferences.getInstance();
        
        // Simpan token
        final success = await prefs.setString(_tokenKey, token);
        
        if (success) {
          // Verifikasi bahwa token benar-benar tersimpan
          final savedToken = prefs.getString(_tokenKey);
          if (savedToken == token) {
            saved = true;
            print('Token berhasil disimpan (attempt ${retryCount + 1})');
          } else {
            print('Verifikasi gagal: token tersimpan tidak sesuai');
            retryCount++;
            if (retryCount < maxRetries) {
              await Future.delayed(Duration(milliseconds: 100 * retryCount));
            }
          }
        } else {
          print('SharedPreferences.setString() returned false');
          retryCount++;
          if (retryCount < maxRetries) {
            await Future.delayed(Duration(milliseconds: 100 * retryCount));
          }
        }
      } catch (e) {
        print('Error saat menyimpan token (attempt ${retryCount + 1}): $e');
        retryCount++;
        if (retryCount < maxRetries) {
          await Future.delayed(Duration(milliseconds: 100 * retryCount));
        }
      }
    }
    
    if (!saved) {
      // Token tetap di memory, tapi gagal disimpan ke persistent storage
      print('WARNING: Token hanya tersimpan di memory, tidak di persistent storage');
      throw Exception('Gagal menyimpan token setelah $maxRetries percobaan');
    }
  }
  
  /// Menghapus token dengan verifikasi
  static Future<void> clearToken() async {
    // Hapus dari memory
    _token = null;
    
    // Hapus dari SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      
      // Verifikasi token benar-benar terhapus
      final checkToken = prefs.getString(_tokenKey);
      if (checkToken != null) {
        print('WARNING: Token masih ada setelah dihapus, mencoba lagi...');
        await prefs.remove(_tokenKey);
      } else {
        print('Token berhasil dihapus');
      }
    } catch (e) {
      print('Error saat menghapus token: $e');
      // Tetap clear dari memory meskipun gagal dari storage
    }
  }
  
  /// Clear semua token (termasuk SPP dan eOffice token)
  static Future<void> clearAllTokens() async {
    await clearToken();
    await clearSppToken();
    await clearEofficeToken();
    await _clearLoginTimestamp();
  }
  
  /// Memuat token dari SharedPreferences (dipanggil saat app startup, splash, atau sebelum request Nusareka)
  /// Token akan tetap tersimpan meskipun app ditutup, HP restart, atau project reload.
  static Future<void> loadToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      
      // Load main token
      _token = prefs.getString(_tokenKey);
      if (_token != null && _token!.isNotEmpty) {
        print('✅ Main Token berhasil dimuat dari persistent storage (${_token!.length} karakter)');
      } else {
        print('ℹ️ Tidak ada main token tersimpan');
      }
      
      // Load SPP token (penting: token ini akan tetap tersimpan meskipun app restart)
      _sppToken = prefs.getString(_sppTokenKey);
      if (_sppToken != null && _sppToken!.isNotEmpty) {
        print('✅ SPP Token berhasil dimuat dari persistent storage (${_sppToken!.length} karakter)');
        print('✅ User dapat langsung mengakses menu SPP tanpa login ulang');
      } else {
        print('ℹ️ Tidak ada SPP token tersimpan - user perlu login untuk mendapatkan token SPP');
      }

      await _loadEofficeTokenFromStorage();
    } catch (e) {
      print('❌ Error saat memuat token dari storage: $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        _token = prefs.getString(_tokenKey);
        _sppToken = prefs.getString(_sppTokenKey);
        await _loadEofficeTokenFromStorage();
      } catch (e2) {
        print('❌ Error kedua saat memuat token: $e2');
        _token = null;
        _sppToken = null;
        _eofficeToken = null;
      }
    }
  }

  /// Memuat hanya eOffice token dari SharedPreferences ke memory.
  /// Dipanggil dari loadToken() dan dari getNusareka() sebagai fallback (setelah restart/keluar app).
  static Future<void> _loadEofficeTokenFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_eofficeTokenKey);
      _eofficeToken = (stored != null && stored.isNotEmpty) ? stored : null;
      if (_eofficeToken != null) {
        print('✅ eOffice Token berhasil dimuat dari persistent storage (${_eofficeToken!.length} karakter)');
      } else {
        print('ℹ️ Tidak ada eOffice token tersimpan');
      }
    } catch (e) {
      print('❌ Error memuat eOffice token dari storage: $e');
      _eofficeToken = null;
    }
  }
  
  /// Menyimpan SPP token dengan verifikasi dan retry mechanism
  /// Token akan tersimpan secara persisten di SharedPreferences
  /// Token akan tetap tersimpan meskipun app ditutup, HP restart, dll
  static Future<void> setSppToken(String token) async {
    if (token.isEmpty) {
      throw Exception('SPP Token tidak boleh kosong');
    }
    
    print('💾 Menyimpan SPP Token ke persistent storage...');
    
    // Set token di memory terlebih dahulu
    _sppToken = token;
    
    // Simpan ke SharedPreferences dengan retry mechanism
    bool saved = false;
    int retryCount = 0;
    const maxRetries = 3;
    
    while (!saved && retryCount < maxRetries) {
      try {
        final prefs = await SharedPreferences.getInstance();
        
        // Simpan token
        final success = await prefs.setString(_sppTokenKey, token);
        
        if (success) {
          // Verifikasi bahwa token benar-benar tersimpan
          final savedToken = prefs.getString(_sppTokenKey);
          if (savedToken == token) {
            saved = true;
            print('✅ SPP Token berhasil disimpan ke persistent storage (attempt ${retryCount + 1})');
            print('✅ Token akan tetap tersimpan meskipun app ditutup atau HP restart');
            print('✅ User dapat langsung mengakses menu SPP setelah restart tanpa login ulang');
          } else {
            print('⚠️ Verifikasi gagal: SPP token tersimpan tidak sesuai');
            retryCount++;
            if (retryCount < maxRetries) {
              await Future.delayed(Duration(milliseconds: 100 * retryCount));
            }
          }
        } else {
          print('⚠️ SharedPreferences.setString() returned false untuk SPP token');
          retryCount++;
          if (retryCount < maxRetries) {
            await Future.delayed(Duration(milliseconds: 100 * retryCount));
          }
        }
      } catch (e) {
        print('❌ Error saat menyimpan SPP token (attempt ${retryCount + 1}): $e');
        retryCount++;
        if (retryCount < maxRetries) {
          await Future.delayed(Duration(milliseconds: 100 * retryCount));
        }
      }
    }
    
    if (!saved) {
      // Token tetap di memory, tapi gagal disimpan ke persistent storage
      print('❌ WARNING: SPP Token hanya tersimpan di memory, tidak di persistent storage');
      print('❌ Token akan hilang saat app ditutup atau HP restart');
      throw Exception('Gagal menyimpan SPP token setelah $maxRetries percobaan');
    }
  }
  
  /// Menghapus SPP token dengan verifikasi
  /// Dipanggil saat logout - token akan dihapus dari persistent storage
  static Future<void> clearSppToken() async {
    print('🗑️ Menghapus SPP Token dari persistent storage...');
    
    // Hapus dari memory
    _sppToken = null;
    
    // Hapus dari SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sppTokenKey);
      
      // Verifikasi token benar-benar terhapus
      final checkToken = prefs.getString(_sppTokenKey);
      if (checkToken != null) {
        print('⚠️ WARNING: SPP Token masih ada setelah dihapus, mencoba lagi...');
        await prefs.remove(_sppTokenKey);
        // Verifikasi lagi
        final checkToken2 = prefs.getString(_sppTokenKey);
        if (checkToken2 == null) {
          print('✅ SPP Token berhasil dihapus setelah retry');
        } else {
          print('❌ ERROR: SPP Token masih ada setelah 2x percobaan');
        }
      } else {
        print('✅ SPP Token berhasil dihapus dari persistent storage');
        print('✅ User perlu login ulang untuk mendapatkan token SPP baru');
      }
    } catch (e) {
      print('❌ Error saat menghapus SPP token: $e');
      // Tetap clear dari memory meskipun gagal dari storage
    }
  }

  /// Menyimpan eOffice (Nusareka) token ke persistent storage.
  /// Token akan tetap tersimpan meskipun app ditutup, HP restart, atau halaman di-refresh.
  /// Hanya dihapus saat logout (clearAllTokens).
  static Future<void> setEofficeToken(String token) async {
    if (token.isEmpty) {
      throw Exception('eOffice Token tidak boleh kosong');
    }

    print('💾 Menyimpan eOffice Token ke persistent storage...');
    _eofficeToken = token;

    bool saved = false;
    int retryCount = 0;
    const maxRetries = 3;

    while (!saved && retryCount < maxRetries) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final success = await prefs.setString(_eofficeTokenKey, token);
        if (success) {
          final savedToken = prefs.getString(_eofficeTokenKey);
          if (savedToken == token) {
            saved = true;
            print('✅ eOffice Token berhasil disimpan ke persistent storage (attempt ${retryCount + 1})');
            print('✅ Token akan tetap tersimpan meskipun app ditutup, HP restart, atau refresh halaman');
            print('✅ User dapat mengakses Surat Masuk/Keluar tanpa login ulang');
          } else {
            print('⚠️ Verifikasi gagal: eOffice token tersimpan tidak sesuai');
            retryCount++;
            if (retryCount < maxRetries) {
              await Future.delayed(Duration(milliseconds: 100 * retryCount));
            }
          }
        } else {
          print('⚠️ SharedPreferences.setString() returned false untuk eOffice token');
          retryCount++;
          if (retryCount < maxRetries) {
            await Future.delayed(Duration(milliseconds: 100 * retryCount));
          }
        }
      } catch (e) {
        print('❌ Error saat menyimpan eOffice token (attempt ${retryCount + 1}): $e');
        retryCount++;
        if (retryCount < maxRetries) {
          await Future.delayed(Duration(milliseconds: 100 * retryCount));
        }
      }
    }

    if (!saved) {
      print('❌ WARNING: eOffice Token hanya tersimpan di memory, tidak di persistent storage');
      throw Exception('Gagal menyimpan eOffice token setelah $maxRetries percobaan');
    }
  }

  /// Menghapus eOffice token (hanya dipanggil saat logout)
  static Future<void> clearEofficeToken() async {
    print('🗑️ Menghapus eOffice Token dari persistent storage...');
    _eofficeToken = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_eofficeTokenKey);
      final checkToken = prefs.getString(_eofficeTokenKey);
      if (checkToken != null) {
        print('⚠️ WARNING: eOffice Token masih ada setelah dihapus, mencoba lagi...');
        await prefs.remove(_eofficeTokenKey);
        if (prefs.getString(_eofficeTokenKey) == null) {
          print('✅ eOffice Token berhasil dihapus setelah retry');
        }
      } else {
        print('✅ eOffice Token berhasil dihapus dari persistent storage');
      }
    } catch (e) {
      print('❌ Error saat menghapus eOffice token: $e');
    }
  }

  /// Headers untuk API Nusareka (Bearer token dari data_login_eoffice)
  static Map<String, String> getEofficeHeaders() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (_eofficeToken != null && _eofficeToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_eofficeToken';
    } else {
      print('WARNING: eOffice Token tidak ada saat membuat request Nusareka');
    }
    return headers;
  }

  /// GET request untuk Nusareka API (surat masuk, dll) dengan eOffice token.
  /// Token di-load dari persistent storage jika belum ada di memory (setelah restart HP/keluar app/reload project).
  static Future<Map<String, dynamic>> getNusareka(String endpoint) async {
    if (_eofficeToken == null || _eofficeToken!.isEmpty) {
      await loadToken();
    }
    if (_eofficeToken == null || _eofficeToken!.isEmpty) {
      await _loadEofficeTokenFromStorage();
    }
    if (_eofficeToken == null || _eofficeToken!.isEmpty) {
      throw Exception('Token eOffice tidak tersedia. Silakan login ulang.');
    }
    final url = Uri.parse('${ApiConstants.nusarekaBaseUrl}$endpoint');
    try {
      final response = await http.get(
        url,
        headers: getEofficeHeaders(),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data is Map<String, dynamic> ? data : {'data': data};
      }
      throw Exception(_parseErrorDetail(response.statusCode, response.body));
    } catch (e) {
      _rethrowOrWrap(e);
    }
  }

  /// POST request untuk Nusareka API (surat masuk disposisi, dll) dengan eOffice token.
  static Future<Map<String, dynamic>> postNusareka(String endpoint, Map<String, dynamic> body) async {
    if (_eofficeToken == null || _eofficeToken!.isEmpty) {
      await loadToken();
    }
    if (_eofficeToken == null || _eofficeToken!.isEmpty) {
      await _loadEofficeTokenFromStorage();
    }
    if (_eofficeToken == null || _eofficeToken!.isEmpty) {
      throw Exception('Token eOffice tidak tersedia. Silakan login ulang.');
    }
    final url = Uri.parse('${ApiConstants.nusarekaBaseUrl}$endpoint');
    try {
      final response = await http.post(
        url,
        headers: getEofficeHeaders(),
        body: json.encode(body),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data is Map<String, dynamic> ? data : {'data': data};
      }
      try {
        final data = json.decode(response.body);
        if (data is Map && data['msg'] != null) {
          throw Exception(data['msg'].toString());
        }
      } catch (e) {
        if (e is Exception) rethrow;
      }
      throw Exception(_parseErrorDetail(response.statusCode, response.body));
    } catch (e) {
      _rethrowOrWrap(e);
    }
  }

  /// Parse error response: ekstrak message/msg dari JSON (CodeIgniter/dll) biar dev enak debug.
  static String _parseErrorDetail(int statusCode, String body) {
    try {
      final obj = json.decode(body) as Map<String, dynamic>?;
      if (obj != null) {
        final msg = obj['message']?.toString() ?? obj['msg']?.toString();
        if (msg != null && msg.isNotEmpty) {
          return 'HTTP $statusCode: $msg';
        }
      }
    } catch (_) {}
    final truncate = body.length > 300 ? '${body.substring(0, 300)}...' : body;
    return 'HTTP $statusCode: $truncate';
  }

  static Never _rethrowOrWrap(Object e) {
    final m = e.toString().toLowerCase();
    if (m.contains('socketexception') || m.contains('timeoutexception') ||
        m.contains('connection refused') || m.contains('connection reset') ||
        m.contains('failed host lookup') || m.contains('handshake') ||
        m.contains('network is unreachable')) {
      throw Exception('Gagal terhubung. Periksa koneksi internet Anda.');
    }
    throw e;
  }
  
  /// Get headers dengan SPP token untuk API SPP
  static Map<String, String> getSppHeaders() {
    final headers = Map<String, String>.from(ApiConstants.defaultHeaders);
    if (_sppToken != null && _sppToken!.isNotEmpty) {
      headers['Authorization'] = 'bearer $_sppToken';
    } else {
      print('WARNING: SPP Token tidak ada atau kosong saat membuat request');
    }
    return headers;
  }
  
  static Map<String, String> get _headers {
    final headers = Map<String, String>.from(ApiConstants.defaultHeaders);
    if (_token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }
  
  static Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    
    try {
      final response = await http.post(
        url,
        headers: _headers,
        body: json.encode(body),
      );
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data;
      } else {
        throw Exception(_parseErrorDetail(response.statusCode, response.body));
      }
    } catch (e) {
      _rethrowOrWrap(e);
    }
  }
  
  static Future<Map<String, dynamic>> get(String endpoint) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    
    try {
      final response = await http.get(
        url,
        headers: _headers,
      );
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data;
      } else {
        throw Exception(_parseErrorDetail(response.statusCode, response.body));
      }
    } catch (e) {
      _rethrowOrWrap(e);
    }
  }

  static Future<Map<String, dynamic>> put(String endpoint, Map<String, dynamic> body) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    
    try {
      final response = await http.put(
        url,
        headers: _headers,
        body: json.encode(body),
      );
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data;
      } else {
        throw Exception(_parseErrorDetail(response.statusCode, response.body));
      }
    } catch (e) {
      _rethrowOrWrap(e);
    }
  }
  
  /// Get headers untuk Device/Notification API dengan Notification API Key
  static Future<Map<String, String>> getDeviceHeaders() async {
    try {
      // Ambil Notification API Key dari storage
      final notificationApiKey = await NotificationApiKeyService.getApiKey();
      
      return {
        'Content-Type': 'application/json',
        'X-API-Key': notificationApiKey, // Menggunakan API key statis untuk notification
      };
    } catch (e) {
      print('⚠️ Error getting device headers, using static API key: $e');
      // Fallback ke static API key jika error
      return {
        'Content-Type': 'application/json',
        'X-API-Key': NotificationApiKeyService.getStaticApiKey(),
      };
    }
  }
  
  /// POST request untuk Device/Notification API dengan baseUrl khusus
  /// Menggunakan Notification API Key statis yang tidak akan dihapus saat logout
  static Future<Map<String, dynamic>> postDevice(String endpoint, Map<String, dynamic> body) async {
    final url = Uri.parse('${ApiConstants.deviceBaseUrl}$endpoint');
    
    try {
      // Get headers dengan Notification API Key
      final headers = await getDeviceHeaders();
      
      print('📱 Device API Request: $url');
      print('📱 Device API Body: ${json.encode(body)}');
      print('📱 Device API Headers: X-API-Key = ${headers['X-API-Key']?.substring(0, 20)}...');
      
      final response = await http.post(
        url,
        headers: headers,
        body: json.encode(body),
      );
      
      print('📱 Device API Response Status: ${response.statusCode}');
      print('📱 Device API Response Body: ${response.body}');
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        return data;
      } else if (response.statusCode == 404) {
        print('❌ Endpoint tidak ditemukan (404)');
        print('   URL yang dicoba: $url');
        print('   Pastikan:');
        print('   1. Server berjalan di ${ApiConstants.deviceBaseUrl}');
        print('   2. Endpoint path benar: $endpoint');
        print('   3. Test endpoint di Postman untuk memastikan path-nya benar');
        throw Exception('HTTP 404: Endpoint tidak ditemukan. Pastikan server running dan endpoint path benar. URL: $url');
      } else {
        throw Exception(_parseErrorDetail(response.statusCode, response.body));
      }
    } catch (e) {
      print('❌ Device API Network Error: $e');
      if (e.toString().contains('Endpoint tidak ditemukan')) rethrow;
      _rethrowOrWrap(e);
    }
  }
  
  /// GET request untuk SPP API dengan SPP token
  static Future<Map<String, dynamic>> getSpp(String endpoint) async {
    final url = Uri.parse('${ApiConstants.sppBaseUrl}$endpoint');
    
    // Check if SPP token exists
    if (_sppToken == null || _sppToken!.isEmpty) {
      throw Exception('SPP Token tidak tersedia. Silakan login ulang.');
    }
    
    try {
      final headers = getSppHeaders();
      print('SPP API Request: $url');
      print('SPP Token available: ${_sppToken != null && _sppToken!.isNotEmpty}');
      
      final response = await http.get(
        url,
        headers: headers,
      );
      
      print('SPP API Response Status: ${response.statusCode}');
      
      // Handle unauthorized/expired tokens (Orbid token expires every ~8 hours)
      if (_isSppUnauthorizedResponse(response)) {
        print('SPP Token expired/unauthorized detected. Forcing logout...');
        await forceLogout(reason: 'Session SPP/Orbid sudah expired. Silakan login ulang.');
        throw Exception('Session expired. Silakan login ulang.');
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        // Some backends return 200 with status=401/403 in body
        if (_isSppUnauthorizedBody(data)) {
          print('SPP unauthorized detected from body status/message. Forcing logout...');
          await forceLogout(reason: 'Session SPP/Orbid sudah expired. Silakan login ulang.');
          throw Exception('Session expired. Silakan login ulang.');
        }
        return data;
      }

      print('SPP API Error Response: ${response.body}');
      throw Exception(_parseErrorDetail(response.statusCode, response.body));
    } catch (e) {
      print('SPP API Network Error: $e');
      if (e.toString().contains('SPP Token tidak tersedia') ||
          e.toString().contains('Session expired')) rethrow;
      _rethrowOrWrap(e);
    }
  }
  
  /// POST request untuk SPP API dengan SPP token
  static Future<Map<String, dynamic>> postSpp(String endpoint, Map<String, dynamic> body) async {
    final url = Uri.parse('${ApiConstants.sppBaseUrl}$endpoint');
    
    // Check if SPP token exists
    if (_sppToken == null || _sppToken!.isEmpty) {
      throw Exception('SPP Token tidak tersedia. Silakan login ulang.');
    }
    
    try {
      final headers = getSppHeaders();
      print('SPP API POST Request: $url');
      print('SPP API POST Body: ${json.encode(body)}');
      print('SPP Token available: ${_sppToken != null && _sppToken!.isNotEmpty}');
      
      final response = await http.post(
        url,
        headers: headers,
        body: json.encode(body),
      );
      
      print('SPP API POST Response Status: ${response.statusCode}');
      print('SPP API POST Response Body: ${response.body}');
      
      // Handle unauthorized/expired tokens
      if (_isSppUnauthorizedResponse(response)) {
        print('SPP Token expired/unauthorized detected (POST). Forcing logout...');
        await forceLogout(reason: 'Session SPP/Orbid sudah expired. Silakan login ulang.');
        throw Exception('Session expired. Silakan login ulang.');
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (_isSppUnauthorizedBody(data)) {
          print('SPP unauthorized detected from body status/message (POST). Forcing logout...');
          await forceLogout(reason: 'Session SPP/Orbid sudah expired. Silakan login ulang.');
          throw Exception('Session expired. Silakan login ulang.');
        }
        return data;
      }

      print('SPP API POST Error Response: ${response.body}');
      throw Exception(_parseErrorDetail(response.statusCode, response.body));
    } catch (e) {
      print('SPP API POST Network Error: $e');
      if (e.toString().contains('SPP Token tidak tersedia') ||
          e.toString().contains('Session expired')) rethrow;
      _rethrowOrWrap(e);
    }
  }

  static bool _isSppUnauthorizedResponse(http.Response response) {
    if (response.statusCode == 401 || response.statusCode == 403) return true;
    // Sometimes the backend returns HTML/text when unauthorized
    final bodyLower = response.body.toLowerCase();
    if (bodyLower.contains('unauthorized') || bodyLower.contains('token')) {
      if (bodyLower.contains('expired') || bodyLower.contains('invalid')) return true;
    }
    return false;
  }

  static bool _isSppUnauthorizedBody(dynamic decoded) {
    try {
      if (decoded is! Map) return false;
      final status = decoded['status'];
      final message = decoded['message']?.toString().toLowerCase() ?? '';

      final statusInt = status is int ? status : int.tryParse(status?.toString() ?? '');
      if (statusInt == 401 || statusInt == 403) return true;

      if (message.contains('unauthorized')) return true;
      if (message.contains('token') && (message.contains('expired') || message.contains('kadaluarsa'))) {
        return true;
      }
      if (message.contains('expired') || message.contains('kadaluarsa')) return true;
      return false;
    } catch (_) {
      return false;
    }
  }

  /// POST request untuk Orbid API dengan SPP token
  static Future<Map<String, dynamic>> postOrbid(String endpoint, Map<String, dynamic> body) async {
    final url = Uri.parse('${ApiConstants.orbidBaseUrl}$endpoint');
    
    // Check if SPP token exists
    if (_sppToken == null || _sppToken!.isEmpty) {
      throw Exception('SPP Token tidak tersedia. Silakan login ulang.');
    }
    
    try {
      final headers = getSppHeaders();
      print('Orbid API POST Request: $url');
      print('Orbid API POST Body: ${json.encode(body)}');
      print('SPP Token available: ${_sppToken != null && _sppToken!.isNotEmpty}');
      
      final response = await http.post(
        url,
        headers: headers,
        body: json.encode(body),
      );
      
      print('Orbid API POST Response Status: ${response.statusCode}');
      print('Orbid API POST Response Body: ${response.body}');
      
      // Handle unauthorized/expired tokens
      if (_isSppUnauthorizedResponse(response)) {
        print('SPP Token expired/unauthorized detected (Orbid POST). Forcing logout...');
        await forceLogout(reason: 'Session SPP/Orbid sudah expired. Silakan login ulang.');
        throw Exception('Session expired. Silakan login ulang.');
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (_isSppUnauthorizedBody(data)) {
          print('SPP unauthorized detected from body status/message (Orbid POST). Forcing logout...');
          await forceLogout(reason: 'Session SPP/Orbid sudah expired. Silakan login ulang.');
          throw Exception('Session expired. Silakan login ulang.');
        }
        return data;
      }

      print('Orbid API POST Error Response: ${response.body}');
      throw Exception(_parseErrorDetail(response.statusCode, response.body));
    } catch (e) {
      print('Orbid API POST Network Error: $e');
      if (e.toString().contains('SPP Token tidak tersedia') ||
          e.toString().contains('Session expired')) rethrow;
      _rethrowOrWrap(e);
    }
  }
}
