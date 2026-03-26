import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter_upgrade_version/flutter_upgrade_version.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/utils/navigation_helper.dart';
import '../widgets/welcome_card_content.dart';
import '../widgets/search_bar.dart';
import '../widgets/service_section.dart';
import '../widgets/switch_jabatan_sheet.dart';
import '../widgets/bottom_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'pr_menu_screen.dart';
import 'hps_menu_screen.dart';
import 'pengadaan_menu_screen.dart';
import 'spp_menu_screen.dart';
import 'berita_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // Reset to home tab when screen is initialized
    _selectedIndex = 0;
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
    // Cek in-app update (Android) setelah home tampil — flexible flow seperti di gambar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(seconds: 2), _checkInAppUpdate);
    });
  }

  /// Cek update di Google Play; jika ada, tampilkan dialog update (flexible flow).
  Future<void> _checkInAppUpdate() async {
    if (!Platform.isAndroid) return;
    try {
      final manager = InAppUpdateManager();
      final appUpdateInfo = await manager.checkForUpdate();
      if (appUpdateInfo == null || !mounted) return;
      if (appUpdateInfo.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress) {
        await manager.startAnUpdate(type: AppUpdateType.immediate);
        return;
      }
      if (appUpdateInfo.updateAvailability != UpdateAvailability.updateAvailable) return;
      if (appUpdateInfo.immediateAllowed == true) {
        await manager.startAnUpdate(type: AppUpdateType.immediate);
      } else if (appUpdateInfo.flexibleAllowed == true) {
        await manager.startAnUpdate(type: AppUpdateType.flexible);
      }
    } catch (_) {
      // Abaikan error (mis. tidak di Play Store, atau cek gagal)
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reset to home tab when returning from other screens
    if (mounted) {
      setState(() {
        _selectedIndex = 0;
      });
      // Fallback: jika user null tapi ada token (mis. kembali dari push notif detail),
      // muat ulang data user agar nama + jabatan tampil lengkap
      final authProvider = context.read<AuthProvider>();
      if (authProvider.user == null &&
          ApiService.token != null &&
          ApiService.token!.isNotEmpty) {
        authProvider.checkAuthStatus();
      }
    }
  }

  void _launchHelpdesk() async {
    final Uri url = Uri.parse('https://helpdesk.rpn.co.id/');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  void _launchTicketingTI() async {
    final Uri url = Uri.parse('https://tikti.rpn.co.id/');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  void _launchWhatsApp() async {
    try {
      // Format: https://wa.me/[country_code][phone_number] (without +, spaces, or dashes)
      // Nomor: +62 853-8510-4203 -> 6285385104203
      final String phoneNumber = '6285385104203';
      final Uri url = Uri.parse('https://wa.me/$phoneNumber');
      
      // Langsung launch URL tanpa cek canLaunchUrl dulu
      // karena canLaunchUrl terkadang tidak bisa mendeteksi WhatsApp dengan benar
      // wa.me akan otomatis membuka WhatsApp jika terinstall, atau browser jika tidak
      final bool launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      
      if (!launched) {
        // Jika wa.me tidak bekerja, coba dengan whatsapp:// protocol
        try {
          final Uri whatsappUrl = Uri.parse('whatsapp://send?phone=$phoneNumber');
          await launchUrl(
            whatsappUrl,
            mode: LaunchMode.externalApplication,
          );
        } catch (e) {
          print('Error launching WhatsApp with whatsapp:// protocol: $e');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Gagal membuka WhatsApp. Pastikan WhatsApp sudah terinstall.'),
                backgroundColor: AppColors.error,
                duration: Duration(seconds: 3),
              ),
            );
          }
        }
      }
    } catch (e) {
      print('Error launching WhatsApp: $e');
      // Jangan tampilkan error jika user cancel atau app tidak found
      // karena biasanya launchUrl akan otomatis handle ini
      if (e.toString().contains('UserCanceled') || 
          e.toString().contains('ActivityNotFoundException')) {
        // Silent fail - user mungkin tidak ingin membuka WhatsApp
        return;
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal membuka WhatsApp: ${e.toString()}'),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _showSupportMenu(BuildContext context) {
    final double fabBottom = 90.0; // Bottom spacing for FAB
    final double fabRight = 16.0; // Right spacing for FAB

    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      builder: (dialogContext) => Stack(
        children: [
          // Blur background + tap to close
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(dialogContext).pop(),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                child: Container(
                  color: Colors.black.withOpacity(0.08),
                ),
              ),
            ),
          ),
          // Popup Menu positioned to the left of FAB
          Positioned(
            bottom: fabBottom + 75, // Above FAB
            right: fabRight + 10, // To the left of FAB
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              shadowColor: Colors.black.withOpacity(0.15),
              child: _buildSupportMenuContent(dialogContext),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportMenuContent(BuildContext dialogContext) {
    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: const BoxDecoration(
              color: AppColors.primaryBlue,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(AppSizes.radiusMd),
                topRight: Radius.circular(AppSizes.radiusMd),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.support_agent,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: AppSizes.sm),
                Text(
                  'Hubungi TI',
                  style: AppTextStyles.h4.copyWith(
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          // Menu Items
          _buildMenuItem(
            icon: Icons.bug_report,
            title: 'Troubleshoot Aplikasi',
            subtitle: 'Ticketing TI',
            onTap: () {
              Navigator.of(dialogContext).pop(); // Close menu
              _launchTicketingTI();
            },
          ),
          Divider(height: 1, color: AppColors.borderLight),
          _buildMenuItem(
            icon: Icons.computer,
            title: 'Troubleshoot hardware',
            subtitle: 'Helpdesk TI',
            onTap: () {
              Navigator.of(dialogContext).pop(); // Close menu
              _launchHelpdesk();
            },
          ),
          Divider(height: 1, color: AppColors.borderLight),
          _buildMenuItem(
            icon: Icons.chat_bubble_outline,
            title: 'Customer Care',
            subtitle: 'Chat WhatsApp',
            onTap: () {
              Navigator.of(dialogContext).pop(); // Close menu
              // Delay sedikit untuk memastikan dialog sudah tertutup sebelum membuka WhatsApp
              Future.delayed(const Duration(milliseconds: 300), () {
                if (mounted) {
                  _launchWhatsApp();
                }
              });
            },
            isWhatsApp: true,
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isWhatsApp = false,
  }) {
    final Color iconColor = isWhatsApp ? const Color(0xFF25D366) : AppColors.primaryBlue;
    
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                color: iconColor,
                size: 24,
              ),
            ),
            const SizedBox(width: AppSizes.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  void _checkAccessAndNavigate(BuildContext context, String feature, String title) {
    final authProvider = context.read<AuthProvider>();
    final userType = authProvider.user?.type;

    // Check if user is non-peneliti trying to access nusariset features
    if (userType == 'non_peneliti' && 
        (feature == 'expert_system' || feature == 'e_proposal' || feature == 'e_monev')) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 48),
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusLg),
            ),
            clipBehavior: Clip.none,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.md,
                AppSizes.lg,
                AppSizes.md,
                AppSizes.sm,
              ),
              child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 140,
                        height: 140,
                        child: Transform.scale(
                          scale: 200 / 140,
                          child: Lottie.asset(
                            'assets/lottie/icon-error.json',
                            width: 140,
                            height: 140,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'Akses Ditolak',
                        style: AppTextStyles.h3.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSizes.xs),
                      Text(
                        'Anda tidak memiliki akses ke NUSARISET. Fitur ini hanya tersedia untuk peneliti.',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 15,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSizes.md),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.gradientBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                            ),
                          ),
                          child: const Text('OK'),
                        ),
                      ),
                    ],
                  ),
                ),
          ),
        ),
      );
    } else {
      NavigationHelper.navigateToFeature(context, feature, title);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Setelah kembali dari Profile (tab 2), reset ke Home agar konten tidak kosong
    if (_selectedIndex == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedIndex = 0);
      });
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _selectedIndex > 1 ? 0 : _selectedIndex,
        children: [
          Column(
            children: [
              // Combined Search Bar and Welcome Card
              Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.gradientBlue,
                  AppColors.navyBlue,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(AppSizes.radiusXl),
                bottomRight: Radius.circular(AppSizes.radiusXl),
              ),
            ),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, _) {
                  final hp = MediaQuery.of(context).size.width < 360 ? AppSizes.sm : AppSizes.md;
                  return Column(
                    children: [
                  // Search Bar
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      hp,
                      AppSizes.lg,
                      hp,
                      AppSizes.lg,
                    ),
                    child: CustomSearchBar(
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value.toLowerCase();
                        });
                      },
                    ),
                  ),
                  
                  // Welcome Card Content
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      hp,
                      0,
                      AppSizes.xl,
                      AppSizes.lg,
                    ),
                    child: WelcomeCardContent(),
                  ),
                    ],
                  );
                },
              ),
            ),
          ),
          
          // Main Content - padding responsif untuk tampilan konsisten
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final horizontalPadding = MediaQuery.of(context).size.width < 360
                    ? AppSizes.sm
                    : AppSizes.md;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    AppSizes.md,
                    horizontalPadding,
                    AppSizes.sm,
                  ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // NUSAGRAHA Logo
                  Image.asset(
                    'assets/images/iconapp.png',
                    height: 29,
                    fit: BoxFit.contain,
                  ),
                  
                  SizedBox(height: AppSizes.xl),
                  
                  if (_shouldShowSection(
                    sectionTitle: 'NUSARISET',
                    sectionDescription: 'Expert System, E-Proposal, E-Monev',
                    services: [
                      ServiceItem(
                        icon: Icons.psychology,
                        title: 'Expert System',
                        subtitle: 'Kegiatan Riset',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.description,
                        title: 'E-Proposal',
                        subtitle: 'Proposal Riset',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.analytics,
                        title: 'E-Monev',
                        subtitle: 'Monev Riset',
                        onTap: () {},
                      ),
                    ],
                  ))
                    ServiceSection(
                      title: 'NUSARISET',
                      icon: 'assets/images/icon-nusariset.png',
                      description: 'Expert System, E-Proposal, E-Monev',
                      services: [
                        ServiceItem(
                          icon: Icons.psychology,
                          title: 'Expert System',
                          subtitle: 'Kegiatan Riset',
                          onTap: () {
                            _checkAccessAndNavigate(
                              context,
                              'expert_system',
                              'Expert System',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.description,
                          title: 'E-Proposal',
                          subtitle: 'Proposal Riset',
                          onTap: () {
                            _checkAccessAndNavigate(
                              context,
                              'e_proposal',
                              'E-Proposal',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.analytics,
                          title: 'E-Monev',
                          subtitle: 'Monev Riset',
                          onTap: () {
                            _checkAccessAndNavigate(
                              context,
                              'e_monev',
                              'E-Monev',
                            );
                          },
                        ),
                      ],
                    ),

                  SizedBox(height: AppSizes.sm),
                  
                  if (_shouldShowSection(
                    sectionTitle: 'NUSAPROC',
                    sectionDescription: 'PR & PPAB, HPS, Pengadaan',
                    services: [
                      ServiceItem(
                        icon: Icons.request_page,
                        title: 'PR & PPAB',
                        subtitle: 'Processing Request & PPAB',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.calculate,
                        title: 'HPS',
                        subtitle: 'Harga Perkiraan Sendiri',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.shopping_cart,
                        title: 'Pengadaan',
                        subtitle: 'Pengadaan',
                        onTap: () {},
                      ),
                    ],
                  ))
                    ServiceSection(
                      title: 'NUSAPROC',
                      icon: 'assets/images/icon-nusaproc.png',
                      description: 'PR & PPAB, HPS, Pengadaan',
                      services: [
                        ServiceItem(
                          icon: Icons.request_page,
                          title: 'PR & PPAB',
                          subtitle: 'Processing Request & PPAB',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const PRMenuScreen(),
                              ),
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.calculate,
                          title: 'HPS',
                          subtitle: 'Harga Perkiraan Sendiri',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const HPSMenuScreen(),
                              ),
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.shopping_cart,
                          title: 'Pengadaan',
                          subtitle: 'Pengadaan',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const PengadaanMenuScreen(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  
                  SizedBox(height: AppSizes.sm),
                  if (_shouldShowSection(
                    sectionTitle: 'NUSAFINA',
                    sectionDescription: 'SPP, Voucher, Register',
                    services: [
                      ServiceItem(
                        icon: Icons.payment,
                        title: 'SPP',
                        subtitle: 'SPP',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.confirmation_number,
                        title: 'Voucher',
                        subtitle: 'Voucher',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.app_registration,
                        title: 'Register',
                        subtitle: 'Register',
                        onTap: () {},
                      ),
                    ],
                  ))
                    ServiceSection(
                      title: 'NUSAFINA',
                      icon: 'assets/images/icon-nusafina.png',
                      description: 'SPP, Voucher, Register',
                      services: [
                        ServiceItem(
                          icon: Icons.payment,
                          title: 'SPP',
                          subtitle: 'SPP',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const SPPMenuScreen(),
                              ),
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.confirmation_number,
                          title: 'Voucher',
                          subtitle: 'Voucher',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'voucher',
                              'Voucher',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.app_registration,
                          title: 'Register',
                          subtitle: 'Register',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'register',
                              'Register',
                            );
                          },
                        ),
                      ],
                    ),
                  
                  SizedBox(height: AppSizes.sm),
                  
                  if (_shouldShowSection(
                    sectionTitle: 'NUSAREKA',
                    sectionDescription: 'Surat masuk, Koreksi Surat, Kotak Keluar, Disposisi, Filing',
                    services: [
                      ServiceItem(
                        icon: Icons.inbox,
                        title: 'Surat masuk',
                        subtitle: 'Surat Masuk',
                        onTap: () {},
                      ),
                      // ServiceItem(
                      //   icon: Icons.edit,
                      //   title: 'Koreksi Surat',
                      //   subtitle: 'Koreksi Surat',
                      //   onTap: () {},
                      // ),
                      ServiceItem(
                        icon: Icons.outbox,
                        title: 'Surat Keluar',
                        subtitle: 'Surat Keluar',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.forward,
                        title: 'Disposisi',
                        subtitle: 'Disposisi',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.folder,
                        title: 'Filing',
                        subtitle: 'Pengarsipan',
                        onTap: () {},
                      ),
                    ],
                  ))
                    ServiceSection(
                      title: 'NUSAREKA',
                      icon: 'assets/images/icon-nusareka.png',
                      description: 'Surat masuk, Koreksi Surat, Kotak Keluar, Disposisi, Filing',
                      trailingAction: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            showSwitchJabatanSheet(context).then((result) {
                              if (!mounted) return;
                              if (result is Map && result['success'] == true) {
                                final message = result['message'] as String? ?? 'Jabatan berhasil diaktifkan.';
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).clearSnackBars();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(message),
                                      backgroundColor: AppColors.success,
                                      behavior: SnackBarBehavior.fixed,
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                });
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    AppColors.gradientBlue.withValues(alpha: 0.15),
                                    AppColors.navyBlue.withValues(alpha: 0.08),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: AppColors.gradientBlue.withValues(alpha: 0.4),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.swap_horiz_rounded, size: 16, color: AppColors.gradientBlue),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Switch Jabatan',
                                    style: AppTextStyles.bodySmall.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.gradientBlue,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      services: [
                        ServiceItem(
                          icon: Icons.inbox,
                          title: 'Surat masuk',
                          subtitle: 'Surat Masuk',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'surat masuk',
                              'Surat Masuk',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.edit,
                          title: 'Koreksi Surat',
                          subtitle: 'Koreksi Surat',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'koreksi surat',
                              'Koreksi Surat',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.outbox,
                          title: 'Surat Keluar',
                          subtitle: 'Surat Keluar',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'surat keluar',
                              'Surat Keluar',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.forward,
                          title: 'Disposisi',
                          subtitle: 'Disposisi',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'disposisi',
                              'Disposisi',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.folder,
                          title: 'Filing',
                          subtitle: 'Pengarsipan',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'pengarsipan',
                              'Filing',
                            );
                          },
                        ),
                      ],
                    ),

                  SizedBox(height: AppSizes.sm),
                  // Service Sections
                  if (_shouldShowSection(
                    sectionTitle: 'NUSAHUMA',
                    sectionDescription: 'SPPD, Cuti, Presensi, Pelatihan, Pengobatan',
                    services: [
                      ServiceItem(
                        icon: Icons.flight,
                        title: 'SPPD',
                        subtitle: 'Perjalanan Dinas',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.event_available,
                        title: 'Cuti',
                        subtitle: 'Permohonan Cuti',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.schedule,
                        title: 'Presensi',
                        subtitle: 'Kehadiran Pegawai',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.school,
                        title: 'Pelatihan',
                        subtitle: 'Permohonan Pelatihan',
                        onTap: () {},
                      ),
                      ServiceItem(
                        icon: Icons.medical_services,
                        title: 'Pengobatan',
                        subtitle: 'Permohonan Medical',
                        onTap: () {},
                      ),
                    ],
                  ))
                    ServiceSection(
                      title: 'NUSAHUMA',
                      icon: 'assets/images/icon-nusahuma.png',
                      description: 'SPPD, Cuti, Presensi, Pelatihan, Pengobatan',
                      services: [
                        ServiceItem(
                          icon: Icons.flight,
                          title: 'SPPD',
                          subtitle: 'Perjalanan Dinas',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'sppd',
                              'SPPD',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.event_available,
                          title: 'Cuti',
                          subtitle: 'Permohonan Cuti',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'cuti',
                              'Cuti',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.schedule,
                          title: 'Presensi',
                          subtitle: 'Kehadiran Pegawai',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'presensi',
                              'Presensi',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.school,
                          title: 'Pelatihan',
                          subtitle: 'Permohonan Pelatihan',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'pelatihan',
                              'Pelatihan',
                            );
                          },
                        ),
                        ServiceItem(
                          icon: Icons.medical_services,
                          title: 'Pengobatan',
                          subtitle: 'Permohonan Medical',
                          onTap: () {
                            NavigationHelper.navigateToFeature(
                              context,
                              'pengobatan',
                              'Pengobatan',
                            );
                          },
                        ),
                      ],
                    ),
                  
                  SizedBox(height: AppSizes.xl),
                  
                  // Extra spacing for FAB
                  SizedBox(height: AppSizes.xl * 2),
                ],
              ),
            );
              },
            ),
          ),
        ],
            ),
          const BeritaScreen(),
        ],
      ),
      bottomNavigationBar: CustomBottomNavigation(
        selectedIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
          
          // Navigate to profile screen when profile tab is selected
          if (index == 2) {
            context.push('/profile');
          }
        },
      ),
      floatingActionButton: _selectedIndex == 0
          ? Padding(
              padding: const EdgeInsets.only(bottom: 60),
              child: Container(
                width: 65,
                height: 65,
                decoration: const BoxDecoration(
                  color: Color.fromARGB(255, 39, 228, 109),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: () {
                      _showSupportMenu(context);
                    },
                    child: const Center(
                      child: Icon(
                        Icons.headset_mic,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Fungsi untuk check apakah service section atau item match dengan search query
  bool _shouldShowSection({
    required String sectionTitle,
    required String sectionDescription,
    required List<ServiceItem> services,
  }) {
    if (_searchQuery.isEmpty) return true;

    final query = _searchQuery.toLowerCase();
    
    // Check section title
    if (sectionTitle.toLowerCase().contains(query)) return true;
    
    // Check section description
    if (sectionDescription.toLowerCase().contains(query)) return true;
    
    // Check service items
    for (var service in services) {
      if (service.title.toLowerCase().contains(query) ||
          service.subtitle.toLowerCase().contains(query)) {
        return true;
      }
    }
    
    return false;
  }
}


