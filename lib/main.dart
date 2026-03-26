import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'core/routes/app_router.dart';
import 'core/widgets/connectivity_wrapper.dart';
import 'core/services/api_service.dart';
import 'core/services/device_registration_service.dart';
import 'core/services/firebase_messaging_service.dart';
import 'core/services/notification_api_key_service.dart';
import 'core/handlers/firebase_messaging_background_handler.dart';
import 'features/auth/data/repositories/auth_repository_impl.dart';
import 'features/auth/domain/usecases/login_usecase.dart';
import 'features/auth/presentation/providers/auth_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // Register background message handler (must be called before runApp)
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  
  // Initialize Device Registration Service (for FCM token management)
  await DeviceRegistrationService.initialize();
  
  // Initialize Firebase Messaging Service (for handling notifications)
  await FirebaseMessagingService.initialize();
  
  // Initialize Notification API Key Service (static API key untuk notification)
  // API key ini akan tersimpan secara persistent dan tidak akan dihapus saat logout
  await NotificationApiKeyService.initialize();
  
  // Load saved tokens on app start (both main token and SPP token)
  await ApiService.loadToken();
  
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  late final AuthProvider _authProvider;
  late final StreamSubscription<String> _forceLogoutSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Setup dependencies once
    final authRepository = AuthRepositoryImpl();
    final loginUseCase = LoginUseCase(authRepository);
    _authProvider = AuthProvider(loginUseCase);

    // Load user data early (SharedPreferences) agar Home tampil lengkap
    // saat dibuka dari push notif → detail → back (kalau tidak, checkAuthStatus
    // hanya dipanggil dari Splash setelah ~3.3s, sedangkan navigasi push ~2s
    // sehingga user/jabatan belum dimuat).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _authProvider.checkAuthStatus();
      // Cek session timeout 8 jam: jika sudah lewat, force logout
      if (await ApiService.isSessionExpired()) {
        await ApiService.forceLogout(reason: 'Session sudah lebih dari 8 jam. Silakan login ulang.');
      }
    });

    // Listen for forced logout (e.g. SPP/Orbid token expired every ~8 hours).
    // Force logout TIDAK memanggil deactivateDevice - device ID tetap terdaftar
    // sehingga user tetap menerima push notifikasi.
    _forceLogoutSub = ApiService.forceLogoutStream.listen((reason) {
      try {
        _authProvider.clearStateForcedLogout();
        AppRouter.router.go('/login');
      } catch (e) {
        print('Warning: gagal redirect ke /login saat force logout: $e');
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _forceLogoutSub.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _checkSessionTimeout();
    }
  }

  /// Cek session 8 jam saat app kembali ke foreground (resume).
  Future<void> _checkSessionTimeout() async {
    if (await ApiService.isSessionExpired()) {
      await ApiService.forceLogout(reason: 'Session sudah lebih dari 8 jam. Silakan login ulang.');
    }
  }

  @override
  Widget build(BuildContext context) {

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
      ],
      child: ConnectivityWrapper(
        child: MaterialApp.router(
          title: 'NusaGraha',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            primarySwatch: Colors.blue,
            useMaterial3: true,
          ),
          routerConfig: AppRouter.router,
        ),
      ),
    );
  }
}
