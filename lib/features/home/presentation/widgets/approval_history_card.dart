import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../models/approval_history_models.dart';
import 'approval_status_widgets.dart';
import 'document_action_buttons.dart';
import '../utils/approval_utils.dart';

class ApprovalHistoryCard extends StatefulWidget {
  final ApprovalHistoryItem item;
  final String? serviceType;
  final VoidCallback? onPrGenerated; // Callback to refresh list after PR is generated

  const ApprovalHistoryCard({
    super.key,
    required this.item,
    this.serviceType,
    this.onPrGenerated,
  });

  @override
  State<ApprovalHistoryCard> createState() => _ApprovalHistoryCardState();
}

class _ApprovalHistoryCardState extends State<ApprovalHistoryCard> {
  bool _perihalExpanded = false;
  bool _itemsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final parsed = _parsePembuatPerihal(item.description);
    final pembuat = parsed.$1;
    final perihal = parsed.$2;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(
          color: Colors.grey.shade200,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            spreadRadius: 1,
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row with number and status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    item.number,
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                ApprovalStatusWidgets.buildStatusChip(
                  item.status,
                  statusText: item.statusText,
                ),
              ],
            ),

            const SizedBox(height: AppSizes.sm),

            // Approval time with status icons
            Row(
              children: [
                Text(
                  ApprovalUtils.formatDateTime(item.approvalTime),
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                ApprovalStatusWidgets.buildStatusIcons(item.status),
              ],
            ),

            const SizedBox(height: AppSizes.md),

            // Description - Split into Pembuat and Perihal
            _buildPembuatPerihalSection(
              pembuat: pembuat,
              perihal: perihal,
            ),

            // Aging (hitung dari authorities pertama yang pending)
            _buildAgingSection(),

            const SizedBox(height: AppSizes.sm),

            // Item
            _buildItemsSection(item.item),

            const SizedBox(height: AppSizes.sm),

            // Total amount and PDF buttons
            Row(
              children: [
                Expanded(
                  child: _buildTotalSection(item.total),
                ),
                const SizedBox(width: AppSizes.sm),
                DocumentActionButtons(
                  item: item,
                  serviceType: widget.serviceType,
                  onPrGenerated: widget.onPrGenerated,
                ),
              ],
            ),

            const SizedBox(height: AppSizes.md),
          ],
        ),
      ),
    );
  }

  Widget _buildAgingSection() {
    // Hitung aging dari authorities pertama yang pending
    ApprovalAuthority? pendingAuthority;
    try {
      pendingAuthority = widget.item.authorities.firstWhere(
        (auth) => !auth.isCompleted && !auth.isRejected,
      );
    } catch (e) {
      // Jika tidak ada pending, gunakan authority pertama jika ada
      if (widget.item.authorities.isNotEmpty) {
        pendingAuthority = widget.item.authorities.first;
      }
    }
    
    if (pendingAuthority == null || pendingAuthority.receivedTime == null) {
      return const SizedBox.shrink();
    }
    
    final now = DateTime.now();
    final received = pendingAuthority.receivedTime!;
    final aging = now.difference(received).inDays;
    
    return Padding(
      padding: const EdgeInsets.only(top: AppSizes.sm),
      child: Row(
        children: [
          Icon(
            Icons.schedule,
            size: 16,
            color: aging > 7 ? Colors.red : Colors.orange,
          ),
          const SizedBox(width: AppSizes.xs),
          Text(
            'Aging: $aging hari',
            style: AppTextStyles.bodySmall.copyWith(
              color: aging > 7 ? Colors.red : Colors.orange,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }



  (String pembuat, String perihal) _parsePembuatPerihal(String description) {
    final parts = description.split('\n');
    String pembuat = '';
    String perihal = '';

    for (final part in parts) {
      if (part.startsWith('Pembuat:')) {
        pembuat = part.replaceFirst('Pembuat:', '').trim();
      } else if (part.startsWith('Perihal:')) {
        perihal = part.replaceFirst('Perihal:', '').trim();
      }
    }

    return (pembuat, perihal);
  }

  Widget _buildPembuatPerihalSection({
    required String pembuat,
    required String perihal,
  }) {
    // Selalu tampilkan tombol expand jika teks lebih dari 3 baris (sekitar 100-120 karakter)
    // Atau jika teks mengandung newline atau panjang sekali
    final perihalTrimmed = perihal.trim();
    final showPerihalToggle = perihalTrimmed.length > 100 || perihalTrimmed.contains('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pembuat
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pembuat',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              pembuat,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        const SizedBox(height: AppSizes.sm),
        // Perihal (expandable)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Perihal',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              perihal,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: _perihalExpanded ? null : 3,
              overflow: _perihalExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (showPerihalToggle) ...[
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _perihalExpanded = !_perihalExpanded;
                  });
                },
                child: Text(
                  _perihalExpanded ? 'Tutup' : 'Baca selengkapnya',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildItemsSection(String itemText) {
    final items = itemText.replaceFirst('Items: ', '').trim();
    // Selalu tampilkan tombol expand jika teks lebih dari 3 baris (sekitar 100-120 karakter)
    // Atau jika teks mengandung banyak item (banyak semicolon)
    final showItemsToggle = items.length > 100 || items.split(';').length > 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Items',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          items,
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          maxLines: _itemsExpanded ? null : 3,
          overflow: _itemsExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
        ),
        if (showItemsToggle) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () {
              setState(() {
                _itemsExpanded = !_itemsExpanded;
              });
            },
            child: Text(
              _itemsExpanded ? 'Tutup' : 'Baca selengkapnya',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTotalSection(double total) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.sm,
        vertical: AppSizes.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(0.1),
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
      ),
      child: Text(
        'Total: ${ApprovalUtils.formatCurrency(total)}',
        style: AppTextStyles.bodyMedium.copyWith(
          fontWeight: FontWeight.bold,
          color: AppColors.primaryBlue,
        ),
      ),
    );
  }
}


