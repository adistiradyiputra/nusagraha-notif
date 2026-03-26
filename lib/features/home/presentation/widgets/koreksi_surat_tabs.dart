import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';

/// Konfigurasi tab Daftar Koreksi Surat. Key sesuai result GET /api/surat-keluar/koreksi/jumlah: monitor, semua, belum, sudah, dikembalikan.
/// Tab "Belum Dibaca" dihapus (hanya gunakan Monitor/Semua/Perlu diperiksa/Ditindaklanjuti/Dikembalikan).
/// Wording:
/// - belum_dibaca -> "Belum Dibaca"
/// - monitor  -> "Monitor"
/// - semua    -> "Semua"
/// - belum    -> "Perlu diperiksa"
/// - sudah    -> "Ditindaklanjuti"
/// - dikembalikan -> "Dikembalikan"
const List<Map<String, dynamic>> koreksiSuratTabConfig = [
  {'key': 'monitor', 'label': 'Monitor', 'icon': Icons.hourglass_empty_rounded},
  {'key': 'semua', 'label': 'Semua', 'icon': Icons.list_rounded},
  {'key': 'belum', 'label': 'Perlu diperiksa', 'icon': Icons.pending_actions_rounded},
  {'key': 'sudah', 'label': 'Ditindaklanjuti', 'icon': Icons.check_circle_outline_rounded},
  {'key': 'dikembalikan', 'label': 'Dikembalikan', 'icon': Icons.undo_rounded},
];

/// Tab bar untuk Daftar Koreksi Surat dengan badge count per tab.
class KoreksiSuratTabs extends StatelessWidget {
  final String selectedTabKey;
  final int Function(String tabKey) countForTab;
  final ValueChanged<String> onTabSelected;

  const KoreksiSuratTabs({
    super.key,
    required this.selectedTabKey,
    required this.countForTab,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.xs),
        children: koreksiSuratTabConfig.map((tab) {
          final key = tab['key'] as String;
          final label = tab['label'] as String;
          final icon = tab['icon'] as IconData;
          final count = countForTab(key);
          final isSelected = selectedTabKey == key;
          final isBelum = key == 'belum' && count > 0;
          return Padding(
            padding: const EdgeInsets.only(right: AppSizes.sm),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onTabSelected(key),
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm + 2, vertical: AppSizes.sm),
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? const LinearGradient(
                            colors: [AppColors.gradientBlue, AppColors.navyBlue],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isSelected ? null : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.gradientBlue.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                    border: Border.all(
                      color: isSelected ? Colors.transparent : AppColors.inputBorder,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 18,
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: isSelected ? Colors.white : AppColors.textPrimary,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : (isBelum ? AppColors.warning.withValues(alpha: 0.15) : AppColors.backgroundLight),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$count',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: isSelected ? Colors.white : (isBelum ? AppColors.warning : AppColors.textSecondary),
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
