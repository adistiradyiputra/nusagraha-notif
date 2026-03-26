import 'package:flutter/material.dart';
import 'dart:async';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../models/approval_history_models.dart';
import '../widgets/document_action_buttons.dart';
import '../utils/approval_utils.dart';
import '../widgets/approval_content_sections.dart';
import '../../data/repositories/voucher_approval_repository_impl.dart';
import '../utils/voucher_approval_history_to_history_mapper.dart';

class VoucherApprovalHistoryScreen extends StatefulWidget {
  const VoucherApprovalHistoryScreen({super.key});

  @override
  State<VoucherApprovalHistoryScreen> createState() => _VoucherApprovalHistoryScreenState();
}

class _VoucherApprovalHistoryScreenState extends State<VoucherApprovalHistoryScreen> {
  List<ApprovalHistoryItem> _approvalItems = [];
  List<ApprovalHistoryItem> _filteredItems = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _errorMessage;
  String _searchQuery = '';
  int _offset = 0;
  static const int _limit = 50;
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadApprovalHistory();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent * 0.8 &&
        !_isLoadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> _loadApprovalHistory({bool isRefresh = false}) async {
    if (isRefresh) {
      setState(() {
        _offset = 0;
        _hasMore = true;
        _approvalItems.clear();
        _filteredItems.clear();
      });
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      print('Voucher Approval History: Starting to load data...');
      final repository = VoucherApprovalRepositoryImpl();
      final voucherItems = await repository.getApprovalHistory(
        limit: _limit,
        offset: _offset,
      );

      print('Voucher Approval History: Received ${voucherItems.length} items from API');

      final newItems = voucherItems
          .map((item) {
            try {
              return VoucherApprovalHistoryToHistoryMapper.toApprovalHistoryItem(item);
            } catch (e) {
              print('Voucher Approval History: Error mapping item ${item.id}: $e');
              rethrow;
            }
          })
          .toList();

      print('Voucher Approval History: Mapped ${newItems.length} items successfully');

      setState(() {
        _approvalItems.addAll(newItems);
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _hasMore = newItems.length >= _limit;
        _isLoading = false;
      });
      
      print('Voucher Approval History: Total items in list: ${_approvalItems.length}');
      print('Voucher Approval History: Filtered items: ${_filteredItems.length}');
    } catch (e, stackTrace) {
      print('Voucher Approval History: Error loading data: $e');
      print('Voucher Approval History: Stack trace: $stackTrace');
      setState(() {
        _errorMessage = 'Gagal memuat riwayat approval Voucher: ${e.toString().replaceAll('Exception: ', '')}';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
      _offset += _limit;
    });

    try {
      final repository = VoucherApprovalRepositoryImpl();
      final voucherItems = await repository.getApprovalHistory(
        limit: _limit,
        offset: _offset,
      );

      final newItems = voucherItems
          .map((item) => VoucherApprovalHistoryToHistoryMapper.toApprovalHistoryItem(item))
          .toList();

      setState(() {
        _approvalItems.addAll(newItems);
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _hasMore = newItems.length >= _limit;
        _isLoadingMore = false;
      });
    } catch (e) {
      print('Voucher Approval History: Error loading more: $e');
      setState(() {
        _offset -= _limit; // Revert offset on error
        _isLoadingMore = false;
      });
    }
  }

  List<ApprovalHistoryItem> _filterItems(List<ApprovalHistoryItem> items, String query) {
    if (query.isEmpty) return items;
    final lowerQuery = query.toLowerCase();
    return items.where((item) {
      return item.description.toLowerCase().contains(lowerQuery) ||
          item.number.toLowerCase().contains(lowerQuery) ||
          item.item.toLowerCase().contains(lowerQuery);
    }).toList();
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      setState(() {
        _searchQuery = query;
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
      });
    });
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
        title: Text(
          'Voucher Riwayat Approval',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _errorMessage != null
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
                        onPressed: () => _loadApprovalHistory(isRefresh: true),
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : _isLoading && _approvalItems.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : Column(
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
                          hintText: 'Cari nomor, deskripsi...',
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
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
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
                  
                  // Approval History List
                  Expanded(
                    child: _filteredItems.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _searchQuery.isNotEmpty
                                      ? Icons.search_off
                                      : Icons.check_circle_outline,
                                  size: 80,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(height: AppSizes.lg),
                                Text(
                                  _searchQuery.isNotEmpty
                                      ? 'Tidak ada hasil pencarian'
                                      : 'Tidak ada riwayat approval',
                                  style: AppTextStyles.h3.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _loadApprovalHistory(isRefresh: true),
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(AppSizes.md),
                              itemCount: _filteredItems.length + (_isLoadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == _filteredItems.length) {
                                  return const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(AppSizes.md),
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                }
                                final item = _filteredItems[index];
                                return _buildApprovalCard(item);
                              },
                            ),
                          ),
                  ),
                ],
              ),
      ),
    );
  }
  
  Widget _buildApprovalCard(ApprovalHistoryItem item) {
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
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row with number only (no status)
            Text(
              item.number,
              style: AppTextStyles.bodyLarge.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            
            const SizedBox(height: AppSizes.sm),
            
            // Approval time only (no status icons)
            Text(
              ApprovalUtils.formatDateTime(item.approvalTime),
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            
            const SizedBox(height: AppSizes.md),
            
            // Item only (no Description/Pembuat/Perihal)
            ApprovalContentSections.buildItemSection(item.item),
            
            const SizedBox(height: AppSizes.sm),
            
            // Total amount and PDF buttons
            Row(
              children: [
                Expanded(
                  child: ApprovalContentSections.buildTotalSection(item.total),
                ),
                const SizedBox(width: AppSizes.sm),
                DocumentActionButtons(item: item, serviceType: 'voucher'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

