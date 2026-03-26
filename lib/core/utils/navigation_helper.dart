import 'package:flutter/material.dart';
import '../services/feature_service.dart';
import '../../features/home/presentation/screens/expert_system_screen.dart';
import '../../features/home/presentation/screens/nusareka_surat_keluar_screen.dart';
import '../../features/home/presentation/screens/nusareka_surat_masuk_screen.dart';
import '../../features/home/presentation/screens/koreksi_surat_screen.dart';
import '../../features/home/presentation/screens/nusareka_disposisi_screen.dart';
import '../../features/home/presentation/screens/nusareka_filing_screen.dart';
import '../../features/home/presentation/screens/voucher_menu_screen.dart';
import '../../features/home/presentation/widgets/under_development_widget.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';

class NavigationHelper {
  static final FeatureService _featureService = FeatureService();

  /// Navigasi dinamis berdasarkan status fitur
  static void navigateToFeature(
    BuildContext context,
    String featureKey,
    String featureTitle,
  ) {
    // Normalisasi: trim, lowercase, dan collapse spasi ganda
    final key = featureKey
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    // Nusareka: selalu arahkan ke halaman fitur (bukan "sedang dalam pengembangan")
    if (key == 'surat masuk') {
      _navigateToFeaturePage(context, 'surat masuk');
      return;
    }
    if (key == 'surat keluar' ||
        (key.contains('surat') && key.contains('keluar') && !key.contains('masuk'))) {
      _navigateToFeaturePage(context, 'surat keluar');
      return;
    }
    if (key == 'koreksi surat') {
      _navigateToFeaturePage(context, 'koreksi surat');
      return;
    }
    if (key == 'disposisi') {
      _navigateToFeaturePage(context, 'disposisi');
      return;
    }
    if (key == 'pengarsipan' || key == 'filing') {
      _navigateToFeaturePage(context, 'filing');
      return;
    }
    if (_featureService.isFeatureAvailable(featureKey)) {
      // Fitur tersedia, navigasi ke halaman fitur (pakai key normalisasi untuk switch)
      _navigateToFeaturePage(context, key == 'surat masuk' ? 'surat masuk' : featureKey.trim());
    } else {
      // Fitur belum tersedia, tampilkan maintenance page
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              backgroundColor: AppColors.navyBlue,
              leading: IconButton(
                icon: const Icon(Icons.chevron_left, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
              title: Text(
                featureTitle,
                style: AppTextStyles.h3.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              elevation: 0,
            ),
            body: const UnderDevelopmentWidget(),
          ),
        ),
      );
    }
  }

  /// Navigasi ke halaman fitur yang spesifik
  static void _navigateToFeaturePage(BuildContext context, String featureKey) {
    switch (featureKey) {
      case 'expert_system':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const ExpertSystemScreen(),
          ),
        );
        break;
      case 'voucher':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const VoucherMenuScreen(),
          ),
        );
        break;
      case 'surat masuk':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const NusarekaSuratMasukScreen(),
          ),
        );
        break;
      case 'surat keluar':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const NusarekaSuratKeluarScreen(),
          ),
        );
        break;
      case 'koreksi surat':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const KoreksiSuratScreen(),
          ),
        );
        break;
      case 'disposisi':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const NusarekaDisposisiScreen(),
          ),
        );
        break;
      case 'filing':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const NusarekaFilingScreen(),
          ),
        );
        break;
      // Tambahkan case lain untuk fitur yang sudah tersedia
      default:
        // Fallback ke maintenance page jika tidak ada handler
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => Scaffold(
              backgroundColor: AppColors.background,
              appBar: AppBar(
                backgroundColor: AppColors.navyBlue,
                leading: IconButton(
                  icon: const Icon(Icons.chevron_left, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                title: Text(
                  'Fitur',
                  style: AppTextStyles.h3.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                elevation: 0,
              ),
              body: const UnderDevelopmentWidget(),
            ),
          ),
        );
    }
  }

  /// Mengecek status fitur
  static bool isFeatureAvailable(String featureKey) {
    return _featureService.isFeatureAvailable(featureKey);
  }
}
