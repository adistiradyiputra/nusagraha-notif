import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/widgets/warning_dialog.dart';
import '../../../../core/services/credential_storage_service.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../../../../core/services/firebase_messaging_service.dart';
import '../providers/auth_provider.dart';
import '../../domain/entities/login_request.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/custom_button.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _credentialStorageService = CredentialStorageService();
  final _biometricAuthService = BiometricAuthService();

  /// Tampilkan tombol "Login dengan fingerprint" jika ada kredensial tersimpan dan device mendukung biometrik.
  bool _canUseBiometricLogin = false;
  bool _isBiometricLoginLoading = false;
  Future<String?>? _sliderImageFuture;

  @override
  void initState() {
    super.initState();
    _showWarningDialogIfNeeded();
    _loadSavedCredentials();
    _checkBiometricLoginAvailability();
    _sliderImageFuture = _fetchSliderImageUrl();
  }

  Future<void> _checkBiometricLoginAvailability() async {
    try {
      final hasStored = await _credentialStorageService.hasStoredCredentials();
      final biometricAvailable = await _biometricAuthService.isBiometricAvailable();
      if (mounted) {
        setState(() {
          _canUseBiometricLogin = hasStored && biometricAvailable;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _canUseBiometricLogin = false);
    }
  }

  void _showWarningDialogIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    final hasSeenWarning = prefs.getBool('has_seen_warning') ?? false;
    
    if (!hasSeenWarning) {
      // Delay to ensure the screen is fully loaded
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          WarningDialog.show(context);
          // Mark as seen
          prefs.setBool('has_seen_warning', true);
        }
      });
    }
  }

  /// Tidak auto-cek "Ingat saya" atau auto-prompt biometric saat buka layar (termasuk setelah logout).
  /// Popup biometric hanya muncul ketika user mengetuk ikon fingerprint/face.
  Future<void> _loadSavedCredentials() async {
    // Hanya cek ketersediaan biometrik untuk enable/disable ikon; tidak isi form dan tidak prompt.
  }

  Future<String?> _fetchSliderImageUrl() async {
    try {
      final response = await http
          .get(Uri.parse('https://api-nusareka.rpn.co.id/api/slider-images'));
      debugPrint('Slider images status: ${response.statusCode}');
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body) as Map<String, dynamic>?;
        final result = decoded?['result'] as Map<String, dynamic>?;
        final data = result?['data'];
        if (data is List && data.isNotEmpty) {
          final first = data.first;
          final url = first['image_url']?.toString();
          if (url != null && url.isNotEmpty) {
            return url;
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching slider images: $e');
    }
    return null;
  }

  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _rememberMe = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    if (_formKey.currentState!.validate()) {
      // Set loading state immediately before async operation
      final authProvider = context.read<AuthProvider>();
      
      final request = LoginRequest(
        username: _usernameController.text.trim(),
        password: _passwordController.text,
        rememberMe: _rememberMe,
      );

      // Ensure UI updates before starting login
      await Future.microtask(() {});
      
      final success = await authProvider.login(request);
      
      if (success && mounted) {
        // Jika remember me aktif, simpan credentials
        if (_rememberMe) {
          try {
            await _credentialStorageService.saveCredentials(
              username: _usernameController.text.trim(),
              password: _passwordController.text,
            );
            await _checkBiometricLoginAvailability();
          } catch (e) {
            print('Error saving credentials: $e');
            // Tidak block login jika save credentials gagal
          }
        } else {
          // Jika remember me tidak aktif, hapus saved credentials
          await _credentialStorageService.clearCredentials();
          setState(() => _canUseBiometricLogin = false);
        }

        // Always clear pending navigation when user logs in
        // We don't want to automatically redirect user to approval screen after login
        // User can manually open notification if they want to see the detail
        // This prevents unwanted redirects that disturb user experience
        FirebaseMessagingService.clearPendingNavigation();
        print('✅ Cleared pending navigation - user will go to home screen normally');
        
        // Navigate to home screen (user can manually check notifications if needed)
        context.go('/home');
      } else if (mounted) {
        // Show error message
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.read<AuthProvider>().errorMessage ?? 'Login gagal',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _togglePasswordVisibility() {
    setState(() {
      _obscurePassword = !_obscurePassword;
    });
  }

  /// Login menggunakan biometrik (sidik jari atau wajah): verifikasi → ambil kredensial tersimpan → panggil API login.
  Future<void> _handleBiometricLogin() async {
    if (_isBiometricLoginLoading) return;
    if (!_canUseBiometricLogin) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Centang "Ingat saya" dan login sekali untuk mengaktifkan login dengan biometrik.'),
            backgroundColor: AppColors.primaryBlue,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _isBiometricLoginLoading = true);

    try {
      final authenticated = await _biometricAuthService.authenticate(
        reason: _biometricAuthService.getBiometricReason(),
      );
      if (!mounted) {
        setState(() => _isBiometricLoginLoading = false);
        return;
      }
      if (!authenticated) {
        setState(() => _isBiometricLoginLoading = false);
        return;
      }

      final credentials = await _credentialStorageService.getSavedCredentials();
      if (credentials.isEmpty || credentials['username'] == null || credentials['password'] == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Kredensial tidak ditemukan. Silakan login dengan username dan password.'),
              backgroundColor: AppColors.error,
            ),
          );
          setState(() {
            _canUseBiometricLogin = false;
            _isBiometricLoginLoading = false;
          });
        }
        return;
      }

      final authProvider = context.read<AuthProvider>();
      final request = LoginRequest(
        username: credentials['username']!.trim(),
        password: credentials['password']!,
        rememberMe: true,
      );

      final success = await authProvider.login(request);
      if (!mounted) return;

      if (success) {
        FirebaseMessagingService.clearPendingNavigation();
        context.go('/home');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(authProvider.errorMessage ?? 'Login gagal'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal login dengan biometrik: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBiometricLoginLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        return Scaffold(
          backgroundColor: AppColors.background,
          body: Stack(
            children: [
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildLogoAndGraphicsSection(),
                        SizedBox(height: AppSizes.sm),
                        _buildWelcomeSection(),
                        SizedBox(height: AppSizes.md),
                        _buildLoginForm(),
                        SizedBox(height: AppSizes.xs),
                        _buildOptionsSection(),
                        SizedBox(height: AppSizes.sm),
                        _buildLoginButtonWithBiometricIcons(),
                        SizedBox(height: AppSizes.xl),
                        _buildCopyrightSection(),
                      ],
                    ),
                  ),
                ),
              ),
              // Loading overlay (login / logout / auth in progress)
              if (authProvider.isLoading)
                Container(
                  color: Colors.black.withValues(alpha: 0.5),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(AppSizes.xl),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 80,
                            height: 80,
                            child: Lottie.asset(
                              'assets/lottie/icon-loading.json',
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(height: AppSizes.md),
                          Text(
                            'Memproses login...',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w500,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLogoAndGraphicsSection() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: AppSizes.xl * 1.5),
        Transform.translate(
          offset: const Offset(0, AppSizes.sm),
          child: Container(
            width: double.infinity,
            height: 330,
            child: FutureBuilder<String?>(
              future: _sliderImageFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _buildSliderPlaceholder();
                }
                final url = snapshot.data;
                if (url == null || url.isEmpty) {
                  return _buildSliderPlaceholder();
                }
                return Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return _buildSliderPlaceholder();
                  },
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return _buildSliderPlaceholder();
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSliderPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
    );
  }

  Widget _buildWelcomeSection() {
    return Column(
      children: [
        Text(
          'Selamat Datang',
          style: AppTextStyles.h2.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        SizedBox(height: AppSizes.xs),
        Text(
          'Silakan masuk untuk melanjutkan',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        SizedBox(height: AppSizes.xs),
      ],
    );
  }

  Widget _buildLoginForm() {
    return AutofillGroup(
      child: Column(
        children: [
          CustomTextField(
            controller: _usernameController,
            labelText: 'Username',
            prefixIcon: Icons.person_outline,
            keyboardType: TextInputType.emailAddress,
            autofillHints: [AutofillHints.username],
            textInputAction: TextInputAction.next,
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Username tidak boleh kosong';
              }
              return null;
            },
          ),
          SizedBox(height: AppSizes.lg),
          CustomTextField(
            controller: _passwordController,
            labelText: 'Password',
            prefixIcon: Icons.lock_outline,
            obscureText: _obscurePassword,
            autofillHints: [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: _handleLogin,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility : Icons.visibility_off,
                color: AppColors.textSecondary,
              ),
              onPressed: _togglePasswordVisibility,
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Password tidak boleh kosong';
              }
              if (value.length < 6) {
                return 'Password minimal 6 karakter';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOptionsSection() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Checkbox(
              value: _rememberMe,
              onChanged: (value) {
                setState(() {
                  _rememberMe = value ?? false;
                });
              },
              activeColor: AppColors.primaryBlue,
            ),
            Text(
              'Ingat saya',
              style: AppTextStyles.bodyMedium,
            ),
          ],
        ),
        TextButton(
          onPressed: () {
            // TODO: Navigate to forgot password
          },
          child: Text(
            'Lupa Password?',
            style: AppTextStyles.link.copyWith(decoration: TextDecoration.none),
          ),
        ),
      ],
    );
  }

  /// Tombol Masuk + satu ikon biometrik di samping kanan (sidik jari atau wajah tergantung device).
  Widget _buildLoginButtonWithBiometricIcons() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final isLoading = authProvider.isLoading || _isBiometricLoginLoading;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: CustomButton(
                onPressed: isLoading ? null : _handleLogin,
                text: authProvider.isLoading ? 'Memproses...' : 'Masuk',
                isLoading: authProvider.isLoading,
                width: double.infinity,
                height: 56,
              ),
            ),
            const SizedBox(width: AppSizes.sm),
            _buildBiometricIconButton(
              icon: _isBiometricLoginLoading ? null : Icons.fingerprint_rounded,
              iconAssetPath: null,
              isLoading: _isBiometricLoginLoading,
              isEnabled: _canUseBiometricLogin && !_isBiometricLoginLoading,
              onTap: _handleBiometricLogin,
              tooltip: _canUseBiometricLogin ? 'Login dengan biometrik (sidik jari atau wajah)' : 'Centang "Ingat saya" dan login sekali untuk mengaktifkan',
              size: 48,
            ),
          ],
        );
      },
    );
  }

  Widget _buildBiometricIconButton({
    required IconData? icon,
    String? iconAssetPath,
    required bool isLoading,
    required bool isEnabled,
    required VoidCallback onTap,
    required String tooltip,
    double size = 48,
  }) {
    return Material(
      color: Colors.transparent,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: isLoading ? null : onTap,
          borderRadius: BorderRadius.circular(size / 2),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isEnabled
                    ? AppColors.primaryBlue.withValues(alpha: 0.5)
                    : AppColors.textSecondary.withValues(alpha: 0.3),
                width: 1.5,
              ),
              color: isEnabled
                  ? AppColors.primaryBlue.withValues(alpha: 0.06)
                  : AppColors.textSecondary.withValues(alpha: 0.04),
            ),
            child: isLoading
                ? Padding(
                    padding: EdgeInsets.all(size * 0.12),
                    child: Lottie.asset(
                      'assets/lottie/icon-loading.json',
                      fit: BoxFit.contain,
                    ),
                  )
                : iconAssetPath != null
                    ? Padding(
                        padding: EdgeInsets.all(size * 0.22),
                        child: Image.asset(
                          iconAssetPath,
                          fit: BoxFit.contain,
                          color: isEnabled
                              ? AppColors.primaryBlue
                              : AppColors.textSecondary.withValues(alpha: 0.5),
                          colorBlendMode: BlendMode.srcIn,
                        ),
                      )
                    : Icon(
                        icon ?? Icons.fingerprint_rounded,
                        size: size * 0.54,
                        color: isEnabled
                            ? AppColors.primaryBlue
                            : AppColors.textSecondary.withValues(alpha: 0.5),
                      ),
          ),
        ),
      ),
    );
  }

  Widget _buildCopyrightSection() {
    return Container(
      margin: const EdgeInsets.only(top: AppSizes.sm, bottom: AppSizes.sm),
      child: Center(
        child: Text(
          'Copyright © ${DateTime.now().year} PT Riset Perkebunan Nusantara',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

}
