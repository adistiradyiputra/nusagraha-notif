import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../widgets/approval_list_widget.dart';
import '../widgets/approval_widget.dart';
import '../../data/repositories/voucher_approval_repository_impl.dart';
import '../utils/voucher_to_approval_mapper.dart';
import '../widgets/voucher_verification_modal.dart';
import '../../domain/entities/voucher_need_action_item.dart';

class VoucherApprovalScreen extends StatefulWidget {
  const VoucherApprovalScreen({super.key});

  @override
  State<VoucherApprovalScreen> createState() => _VoucherApprovalScreenState();
}

class _VoucherApprovalScreenState extends State<VoucherApprovalScreen> {
  List<ApprovalItem> _approvalItems = [];
  List<ApprovalItem> _filteredItems = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  // Store original Voucher items for modal
  Map<String, VoucherNeedActionItem> _voucherItemsMap = {};

  @override
  void initState() {
    super.initState();
    _loadApprovalItems();
  }

  Future<void> _loadApprovalItems() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      print('Voucher Need Action: Starting to load data...');
      final repository = VoucherApprovalRepositoryImpl();
      final voucherItems = await repository.getNeedActionList();

      print('Voucher Need Action: Received ${voucherItems.length} items from API');

      final approvalItems = voucherItems.map((item) {
        try {
          // Store original item for modal
          _voucherItemsMap[item.id] = item;
          return VoucherToApprovalMapper.toApprovalItem(item);
        } catch (e) {
          print('Voucher Need Action: Error mapping item ${item.id}: $e');
          rethrow;
        }
      }).toList();

      print('Voucher Need Action: Mapped ${approvalItems.length} items successfully');

      setState(() {
        _approvalItems = approvalItems;
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _isLoading = false;
      });

      print('Voucher Need Action: Total items in list: ${_approvalItems.length}');
      print('Voucher Need Action: Filtered items: ${_filteredItems.length}');
    } catch (e, stackTrace) {
      print('Voucher Need Action: Error loading data: $e');
      print('Voucher Need Action: Stack trace: $stackTrace');
      setState(() {
        _errorMessage = 'Gagal memuat data Voucher perlu approval: ${e.toString().replaceAll('Exception: ', '')}';
        _isLoading = false;
      });
    }
  }

  List<ApprovalItem> _filterItems(List<ApprovalItem> items, String query) {
    if (query.isEmpty) return items;
    final lowerQuery = query.toLowerCase();
    return items.where((item) {
      return item.title.toLowerCase().contains(lowerQuery) ||
          item.description.toLowerCase().contains(lowerQuery) ||
          item.creator.toLowerCase().contains(lowerQuery);
    }).toList();
  }

  Future<void> _handleApprovalAction(String approvalId, bool isApproved, String? remarks) async {
    // Approval sudah dilakukan di modal, hanya perlu remove dari list
    // Remove the item from the list
    setState(() {
      _approvalItems.removeWhere((item) => item.id == approvalId);
      _filteredItems = _filterItems(_approvalItems, _searchQuery);
      _voucherItemsMap.remove(approvalId);
    });
  }

  void _showVerificationModal(ApprovalItem item) {
    final voucherItem = _voucherItemsMap[item.id];
    if (voucherItem == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data voucher tidak ditemukan'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => VoucherVerificationModal(
        voucherItem: voucherItem,
        onApprovalAction: (isApproved, remarks) {
          _handleApprovalAction(item.id, isApproved, remarks);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.gradientBlue,
                AppColors.navyBlue,
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const Icon(Icons.confirmation_number, color: Colors.white),
            const SizedBox(width: AppSizes.sm),
            Text(
              'Voucher Perlu Approval',
              style: AppTextStyles.h3.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        centerTitle: false,
      ),
      body: _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSizes.lg),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 64,
                      color: AppColors.error,
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      _errorMessage!,
                      style: AppTextStyles.bodyLarge.copyWith(
                        color: AppColors.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSizes.lg),
                    ElevatedButton(
                      onPressed: _loadApprovalItems,
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            )
          : _isLoading
              ? const Center(child: CircularProgressIndicator())
              : ApprovalListWidget(
                  approvalItems: _filteredItems,
                  searchQuery: _searchQuery,
                  hideAppBar: true,
                  onSearchChanged: (query) {
                    setState(() {
                      _searchQuery = query;
                      _filteredItems = _filterItems(_approvalItems, _searchQuery);
                    });
                  },
                  onApprovalAction: (approvalId, isApproved, remarks) {
                    _handleApprovalAction(approvalId, isApproved, remarks);
                  },
                  onItemTap: (item) {
                    _showVerificationModal(item);
                  },
                ),
    );
  }
}

