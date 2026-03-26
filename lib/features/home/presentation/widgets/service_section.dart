import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';

class ServiceItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  ServiceItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });
}

class ServiceSection extends StatefulWidget {
  final String title;
  final dynamic icon; // Can be IconData or String (for asset path)
  final String description;
  final List<ServiceItem>? services;
  final VoidCallback? onTap;
  /// Tombol/aksi di samping judul (mis. Switch Jabatan).
  final Widget? trailingAction;

  const ServiceSection({
    super.key,
    required this.title,
    required this.icon,
    required this.description,
    this.services,
    this.onTap,
    this.trailingAction,
  });

  @override
  State<ServiceSection> createState() => _ServiceSectionState();
}

class _ServiceSectionState extends State<ServiceSection> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      color: const Color.fromARGB(255, 255, 255, 255), // White smoke color
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: Column(
        children: [
          // Header: layout responsif agar title tidak truncate (NUSAREKA → NUSAREK\nA)
          InkWell(
            onTap: widget.services != null
                ? () {
                    setState(() {
                      _isExpanded = !_isExpanded;
                    });
                  }
                : widget.onTap,
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.md,
                vertical: AppSizes.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    child: widget.icon is String
                        ? Image.asset(
                            widget.icon,
                            width: AppSizes.iconMd,
                            height: AppSizes.iconMd,
                            fit: BoxFit.contain,
                          )
                        : Icon(
                            widget.icon,
                            color: AppColors.primaryBlue,
                            size: AppSizes.iconMd,
                          ),
                  ),
                  const SizedBox(width: AppSizes.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: AppTextStyles.bodyLarge.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                            fontSize: 17,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        Text(
                          widget.description,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSizes.xs),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (widget.trailingAction != null) ...[
                        Flexible(child: widget.trailingAction!),
                        const SizedBox(width: 6),
                      ],
                      Icon(
                        widget.services != null
                            ? (_isExpanded ? Icons.expand_less : Icons.expand_more)
                            : Icons.chevron_right,
                        color: AppColors.textSecondary,
                        size: AppSizes.iconSm,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          // Expandable Services
          if (widget.services != null && _isExpanded)
            Column(
              children: widget.services!.map((service) {
                return ListTile(
                  dense: false,
                  leading: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                    ),
                    child: Icon(
                      service.icon,
                      color: AppColors.textSecondary,
                      size: AppSizes.iconMd,
                    ),
                  ),
                  title: Text(
                    service.title,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      fontSize: 16,
                    ),
                  ),
                  subtitle: Text(
                    service.subtitle,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right,
                    color: AppColors.textSecondary,
                    size: AppSizes.iconSm,
                  ),
                  onTap: service.onTap,
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
