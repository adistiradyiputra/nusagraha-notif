import 'package:go_router/go_router.dart';

import '../widgets/connectivity_modal_wrapper.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/home/presentation/screens/approval_screen.dart';
import '../../features/home/presentation/screens/notifications_screen.dart';
import '../../features/home/presentation/screens/nusareka_surat_masuk_detail_screen.dart';
import '../../features/home/presentation/screens/nusareka_surat_keluar_detail_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/edit_profile_screen.dart';
import '../../features/profile/presentation/screens/edit_password_screen.dart';
import '../../features/webview/presentation/screens/webview_screen.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: [
      ShellRoute(
        builder: (context, state, child) {
          return ConnectivityModalWrapper(child: child);
        },
        routes: [
          GoRoute(
            path: '/',
            name: 'splash',
            builder: (context, state) => const SplashScreen(),
          ),
          GoRoute(
            path: '/login',
            name: 'login',
            builder: (context, state) => const LoginScreen(),
          ),
          GoRoute(
            path: '/home',
            name: 'home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: '/approval',
            name: 'approval',
            builder: (context, state) {
              final serviceKey = state.uri.queryParameters['serviceKey'];
              final pushId = state.uri.queryParameters['pushId'];
              return ApprovalScreen(
                serviceKey: serviceKey,
                pushId: pushId,
              );
            },
          ),
          GoRoute(
            path: '/notifications',
            name: 'notifications',
            builder: (context, state) {
              final tab = state.uri.queryParameters['tab']?.toLowerCase();
              final initialTabIndex = (tab == 'riwayat') ? 1 : 0;
              return NotificationsScreen(initialTabIndex: initialTabIndex);
            },
          ),
          GoRoute(
            path: '/nusareka/surat-masuk/:id',
            name: 'nusareka-surat-masuk-detail',
            builder: (context, state) {
              final id = state.pathParameters['id'] ?? '';
              final fromDisposisi = state.uri.queryParameters['fromDisposisi'] == 'true';
              final fromPushNotif = state.uri.queryParameters['fromPushNotif'] == 'true';
              return NusarekaSuratMasukDetailScreen(
                smIdOrKodeUnik: id,
                smIdForTimeline: id,
                fromDisposisiList: fromDisposisi,
                fromPushNotif: fromPushNotif,
              );
            },
          ),
          GoRoute(
            path: '/nusareka/surat-keluar/:id',
            name: 'nusareka-surat-keluar-detail',
            builder: (context, state) {
              final id = state.pathParameters['id'] ?? '';
              final fromKoreksi = state.uri.queryParameters['fromKoreksi'] == 'true';
              final fromPushNotif = state.uri.queryParameters['fromPushNotif'] == 'true';
              final initialTab = (fromKoreksi && fromPushNotif) ? 4 : 0;
              return NusarekaSuratKeluarDetailScreen(
                skIdOrKodeUnik: id,
                appBarTitle: fromKoreksi ? 'Detail Koreksi Surat' : null,
                fromPushNotif: fromPushNotif,
                initialTabIndex: initialTab,
              );
            },
          ),
          GoRoute(
            path: '/profile',
            name: 'profile',
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: '/edit-profile',
            name: 'edit-profile',
            builder: (context, state) => const EditProfileScreen(),
          ),
          GoRoute(
            path: '/edit-password',
            name: 'edit-password',
            builder: (context, state) => const EditPasswordScreen(),
          ),
          GoRoute(
            path: '/webview',
            name: 'webview',
            builder: (context, state) {
              final url = state.extra as String;
              return WebViewScreen(url: url);
            },
          ),
        ],
      ),
    ],
  );
}
