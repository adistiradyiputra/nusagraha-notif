import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'simple_notification_dropdown.dart';

class WelcomeCardContent extends StatelessWidget {
  const WelcomeCardContent({super.key});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final avatarSize = screenWidth < 360 ? 52.0 : 65.0;
    final nameFontSize = screenWidth < 360 ? 15.0 : null;

    Widget buildDefaultAvatar({required double size}) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              AppColors.gradientBlue,
              AppColors.navyBlue,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(size / 2),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.3),
            width: 2,
          ),
        ),
        child: Center(
          child: Icon(
            Icons.person,
            size: size * 0.52,
            color: Colors.white,
          ),
        ),
      );
    }

    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        // Only show user data if user is authenticated and has user data
        if (!authProvider.isAuthenticated || authProvider.user == null) {
          return Row(
            children: [
              // Default Avatar
              Padding(
                padding: const EdgeInsets.only(left: AppSizes.sm),
                child: buildDefaultAvatar(size: avatarSize),
              ),
              
              SizedBox(width: AppSizes.md),
              
              // Default User Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome!',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    SizedBox(height: AppSizes.xs),
                    Text(
                      'User',
                      style: AppTextStyles.bodyExtraLarge.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              
              // Notification Dropdown
              const SimpleNotificationDropdown(),
            ],
          );
        }

        return Row(
          children: [
            // Avatar
            Padding(
              padding: const EdgeInsets.only(left: AppSizes.sm),
              child: (() {
                final foto = authProvider.user?.foto?.trim();
                final isPlaceholderFoto = (foto != null) &&
                    (foto.contains('faces-clipart') ||
                        foto.contains('pic-4.png') ||
                        foto.contains('assets/images/ava.jpg') ||
                        foto.endsWith('/ava.jpg'));

                if (foto == null || foto.isEmpty || isPlaceholderFoto) {
                  return buildDefaultAvatar(size: avatarSize);
                }

                return Container(
                  width: avatarSize,
                  height: avatarSize,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(avatarSize / 2),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(avatarSize / 2),
                    child: Image.network(
                      foto,
                      width: avatarSize,
                      height: avatarSize,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return buildDefaultAvatar(size: avatarSize);
                      },
                    ),
                  ),
                );
              })(),
            ),
            
            SizedBox(width: AppSizes.md),
            
            // User Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome!',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  SizedBox(height: AppSizes.xs),
                  Text(
                    authProvider.user!.fullName,
                    style: AppTextStyles.bodyExtraLarge.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: nameFontSize,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                  Text(
                    authProvider.user!.jabStruk ?? '',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: screenWidth < 360 ? 11.0 : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            
            // Notification Dropdown
            const SimpleNotificationDropdown(),
          ],
        );
      },
    );
  }
}
