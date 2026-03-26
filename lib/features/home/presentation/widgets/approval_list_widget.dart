import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import 'approval_widget.dart';

class ApprovalListWidget extends StatefulWidget {
  final List<ApprovalItem> approvalItems;
  final Function(String approvalId, bool isApproved, String? remarks)? onApprovalAction;
  final VoidCallback? onRefresh;
  final Function(String)? onSearchChanged;
  final String? searchQuery;
  final bool hideAppBar;
  final Function(ApprovalItem)? onItemTap;
  final String? appBarTitle;

  const ApprovalListWidget({
    super.key,
    required this.approvalItems,
    this.onApprovalAction,
    this.onRefresh,
    this.onSearchChanged,
    this.searchQuery,
    this.hideAppBar = false,
    this.onItemTap,
    this.appBarTitle,
  });

  @override
  State<ApprovalListWidget> createState() => _ApprovalListWidgetState();
}

class _ApprovalListWidgetState extends State<ApprovalListWidget> {
  late TextEditingController _searchController;
  Timer? _debounceTimer;
  final Map<String, bool> _expandedPendingRole = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery ?? '');
  }

  @override
  void didUpdateWidget(ApprovalListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Update search controller if searchQuery changed from parent
    if (oldWidget.searchQuery != widget.searchQuery) {
      _searchController.text = widget.searchQuery ?? '';
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    // Cancel previous timer
    _debounceTimer?.cancel();
    
    // Set new timer for debouncing (300ms delay)
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      widget.onSearchChanged?.call(value);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    widget.onSearchChanged?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final bodyContent = Column(
      children: [
        // Search Bar
        Container(
          padding: const EdgeInsets.all(AppSizes.md),
          color: AppColors.background,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(
                color: AppColors.inputBorder,
                width: 1,
              ),
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Cari ID, judul, deskripsi, pembuat...',
                hintStyle: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                prefixIcon: Icon(
                  Icons.search,
                  color: AppColors.textSecondary,
                  size: AppSizes.iconMd,
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.clear,
                          color: AppColors.textSecondary,
                          size: AppSizes.iconSm,
                        ),
                        onPressed: _clearSearch,
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.md,
                  vertical: AppSizes.sm,
                ),
              ),
              style: AppTextStyles.input,
              onChanged: _onSearchChanged,
            ),
          ),
        ),
        
        // List or Empty State
        Expanded(
          child: widget.approvalItems.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.md),
                  itemCount: widget.approvalItems.length,
                  itemBuilder: (context, index) {
                    final item = widget.approvalItems[index];
                    return _buildApprovalCard(context, item);
                  },
                ),
        ),
      ],
    );

    // Jika hideAppBar true, return hanya body content
    if (widget.hideAppBar) {
      return bodyContent;
    }

    // Jika hideAppBar false, return Scaffold dengan AppBar
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navyBlue,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          onPressed: () {
            // Use GoRouter context.pop() for safe back navigation
            if (context.canPop()) {
              context.pop();
            } else {
              // If can't pop, navigate to home as fallback
              context.go('/home');
            }
          },
        ),
        title: Text(
          widget.appBarTitle?.trim().isNotEmpty == true ? widget.appBarTitle!.trim() : 'Perlu Approval',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        actions: [
          if (widget.onRefresh != null)
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: widget.onRefresh,
            ),
        ],
      ),
      body: bodyContent,
    );
  }

  Widget _buildEmptyState() {
    final hasSearchQuery = widget.searchQuery != null && widget.searchQuery!.isNotEmpty;
    
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            hasSearchQuery ? Icons.search_off : Icons.check_circle_outline,
            size: 80,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSizes.lg),
          Text(
            hasSearchQuery 
                ? 'Tidak ada hasil pencarian' 
                : 'Tidak ada yang perlu disetujui',
            style: AppTextStyles.h3.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSizes.sm),
          Text(
            hasSearchQuery
                ? 'Coba gunakan kata kunci lain'
                : 'Semua permohonan telah diproses',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalCard(BuildContext context, ApprovalItem item) {
    final pendingStep = item.timeline
        .where((step) => step.status.toLowerCase() == 'pending')
        .firstOrNull;
    
    return Card(
      elevation: 2,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: AppSizes.sm),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        onTap: () => _openApprovalDetail(context, item),
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSizes.sm),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                    ),
                    child: Icon(
                      Icons.description,
                      color: AppColors.primaryBlue,
                      size: AppSizes.iconMd,
                    ),
                  ),
                  const SizedBox(width: AppSizes.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: AppTextStyles.bodyLarge.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${item.id}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.sm,
                      vertical: AppSizes.xs,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusColor(item.status).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                    ),
                    child: Text(
                      item.status,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: _getStatusColor(item.status),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSizes.md),

              // Description
              Text(
                item.description,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

              const SizedBox(height: AppSizes.sm),

              // Details row
              Row(
                children: [
                  Expanded(
                    child: _buildDetailChip(
                      Icons.person,
                      item.creator,
                    ),
                  ),
                  const SizedBox(width: AppSizes.sm),
                  Expanded(
                    child: _buildDetailChip(
                      Icons.calendar_today,
                      item.date,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSizes.sm),

              // Amount and aging
              Row(
                children: [
                  Expanded(
                    child: _buildDetailChip(
                      Icons.attach_money,
                      'Rp ${_formatCurrency(item.amount)}',
                      isAmount: true,
                    ),
                  ),
                  if (pendingStep != null && pendingStep.aging > 0) ...[
                    const SizedBox(width: AppSizes.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.sm,
                        vertical: AppSizes.xs,
                      ),
                      decoration: BoxDecoration(
                        color: pendingStep.aging > 7 
                            ? Colors.red.withValues(alpha: 0.1)
                            : Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 12,
                            color: pendingStep.aging > 7 ? Colors.red : Colors.orange,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${pendingStep.aging} hari',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: pendingStep.aging > 7 ? Colors.red : Colors.orange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: AppSizes.sm),

              // Approval info
              if (pendingStep != null)
                Container(
                  padding: const EdgeInsets.all(AppSizes.sm),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  ),
                  child: _buildPendingInfo(itemId: item.id, pendingStep: pendingStep),
                ),

              const SizedBox(height: AppSizes.sm),

              // Action hint
              Row(
                children: [
                  Icon(
                    Icons.touch_app,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSizes.xs),
                  Text(
                    'Tap untuk melihat detail dan memberikan persetujuan',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingInfo({required String itemId, required ApprovalStep pendingStep}) {
    final expanded = _expandedPendingRole[itemId] == true;
    final role = pendingStep.role.trim();
    final isLong = role.length > 34;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.pending_actions,
              size: 16,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: AppSizes.xs),
            Expanded(
              child: Text(
                'Menunggu: ${pendingStep.name}',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(width: 16 + AppSizes.xs), // align with icon above
            Expanded(
              child: Text(
                role.isNotEmpty ? role : '-',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.primaryBlue,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: expanded ? 3 : 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isLong) ...[
              const SizedBox(width: AppSizes.xs),
              InkWell(
                onTap: () => setState(() => _expandedPendingRole[itemId] = !expanded),
                child: Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    expanded ? 'Ringkas' : 'Selengkapnya',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildDetailChip(IconData icon, String text, {bool isAmount = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.sm,
        vertical: AppSizes.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSizes.radiusXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: AppTextStyles.bodySmall.copyWith(
                color: isAmount ? AppColors.primaryBlue : AppColors.textSecondary,
                fontWeight: isAmount ? FontWeight.bold : FontWeight.normal,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  void _openApprovalDetail(BuildContext context, ApprovalItem item) {
    // Jika ada onItemTap callback, gunakan itu (untuk voucher)
    if (widget.onItemTap != null) {
      widget.onItemTap!(item);
    } else {
      // Default behavior untuk SPP dan lainnya
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ApprovalWidget(
            approvalItem: item,
            onApprovalAction: widget.onApprovalAction,
          ),
        ),
      );
    }
  }

  String _formatCurrency(double amount) {
    return amount.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return AppColors.textSecondary;
    }
  }

}
