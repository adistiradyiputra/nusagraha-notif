import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../utils/approval_utils.dart';

class ApprovalContentSections {
  static Widget buildDescriptionSection(String description) {
    return _ExpandableDescriptionSection(description: description);
  }

  static Widget buildItemSection(String item) {
    return _ExpandableItemSection(item: item);
  }

  static Widget buildTotalSection(double total) {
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

// Widget untuk expandable description section
class _ExpandableDescriptionSection extends StatefulWidget {
  final String description;

  const _ExpandableDescriptionSection({required this.description});

  @override
  State<_ExpandableDescriptionSection> createState() => _ExpandableDescriptionSectionState();
}

class _ExpandableDescriptionSectionState extends State<_ExpandableDescriptionSection> {
  bool _perihalExpanded = false;

  @override
  Widget build(BuildContext context) {
    // Split description by newline
    final parts = widget.description.split('\n');
    String pembuat = '';
    String perihal = '';
    
    for (String part in parts) {
      if (part.startsWith('Pembuat:')) {
        pembuat = part.replaceFirst('Pembuat:', '').trim();
      } else if (part.startsWith('Perihal:')) {
        perihal = part.replaceFirst('Perihal:', '').trim();
      }
    }
    
    final perihalTrimmed = perihal.trim();
    final showPerihalToggle = perihalTrimmed.length > 100 || perihalTrimmed.contains('\n');
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pembuat section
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
        
        // Perihal section (expandable)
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
}

// Widget untuk expandable item section
class _ExpandableItemSection extends StatefulWidget {
  final String item;

  const _ExpandableItemSection({required this.item});

  @override
  State<_ExpandableItemSection> createState() => _ExpandableItemSectionState();
}

class _ExpandableItemSectionState extends State<_ExpandableItemSection> {
  bool _itemsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.item.replaceFirst('Items: ', '').trim();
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
}
