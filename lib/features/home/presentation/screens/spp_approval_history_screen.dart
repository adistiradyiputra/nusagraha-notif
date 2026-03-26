import 'package:flutter/material.dart';
import 'dart:async';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../models/approval_history_models.dart';
import '../widgets/document_action_buttons.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../domain/usecases/get_spp_approval_history_usecase.dart';
import '../utils/spp_approval_history_to_history_mapper.dart';

class SPPApprovalHistoryScreen extends StatefulWidget {
  const SPPApprovalHistoryScreen({super.key});

  @override
  State<SPPApprovalHistoryScreen> createState() => _SPPApprovalHistoryScreenState();
}

class _SPPApprovalHistoryScreenState extends State<SPPApprovalHistoryScreen> {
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
      print('SPP Approval History: Starting to load data...');
      final repository = SppApprovalRepositoryImpl();
      final useCase = GetSppApprovalHistoryUseCase(repository);
      final sppItems = await useCase.execute(
        limit: _limit,
        offset: _offset,
      );

      print('SPP Approval History: Received ${sppItems.length} items from API');

      final newItems = sppItems
          .map((item) {
            try {
              return SppApprovalHistoryToHistoryMapper.toApprovalHistoryItem(item);
            } catch (e) {
              print('SPP Approval History: Error mapping item ${item.id}: $e');
              rethrow;
            }
          })
          .toList();

      print('SPP Approval History: Mapped ${newItems.length} items successfully');

      setState(() {
        _approvalItems.addAll(newItems);
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _hasMore = newItems.length >= _limit;
        _isLoading = false;
      });
      
      print('SPP Approval History: Total items in list: ${_approvalItems.length}');
      print('SPP Approval History: Filtered items: ${_filteredItems.length}');
    } catch (e, stackTrace) {
      print('SPP Approval History: Error loading data: $e');
      print('SPP Approval History: Stack trace: $stackTrace');
      setState(() {
        _errorMessage = 'Gagal memuat riwayat approval SPP: ${e.toString().replaceAll('Exception: ', '')}';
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
      final repository = SppApprovalRepositoryImpl();
      final useCase = GetSppApprovalHistoryUseCase(repository);
      final sppItems = await useCase.execute(
        limit: _limit,
        offset: _offset,
      );

      final newItems = sppItems
          .map((item) => SppApprovalHistoryToHistoryMapper.toApprovalHistoryItem(item))
          .toList();

      setState(() {
        _approvalItems.addAll(newItems);
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _hasMore = newItems.length >= _limit;
        _isLoadingMore = false;
      });
    } catch (e) {
      setState(() {
        _offset -= _limit; // Revert offset on error
        _isLoadingMore = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      setState(() {
        _searchQuery = query;
        _filteredItems = _filterItems(_approvalItems, query);
      });
    });
  }

  List<ApprovalHistoryItem> _filterItems(List<ApprovalHistoryItem> items, String query) {
    if (query.isEmpty) {
      return items;
    }

    final lowerQuery = query.toLowerCase();
    return items.where((item) {
      if (item.id.toLowerCase().contains(lowerQuery)) return true;
      if (item.number.toLowerCase().contains(lowerQuery)) return true;
      if (item.description.toLowerCase().contains(lowerQuery)) return true;
      if (item.item.toLowerCase().contains(lowerQuery)) return true;
      return false;
    }).toList();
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
          'Riwayat Approval SPP',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _isLoading && _approvalItems.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null && _approvalItems.isEmpty
                ? Center(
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
                  )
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
                                  itemCount: _filteredItems.length + (_hasMore ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (index == _filteredItems.length) {
                                      // Load more indicator
                                      return _isLoadingMore
                                          ? const Padding(
                                              padding: EdgeInsets.all(AppSizes.md),
                                              child: Center(
                                                child: CircularProgressIndicator(),
                                              ),
                                            )
                                          : const SizedBox.shrink();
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
                _buildStatusChip(item.status, statusText: item.statusText),
              ],
            ),
            
            const SizedBox(height: AppSizes.sm),
            
            // Approval time
            Row(
              children: [
                Icon(
                  Icons.access_time,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: AppSizes.xs),
                Text(
                  _formatDateTime(item.approvalTime),
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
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
            ),
            
            const SizedBox(height: AppSizes.sm),
            
            // Item
            Text(
              item.item,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            
            const SizedBox(height: AppSizes.sm),
            
            // Total amount and PDF buttons
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(AppSizes.sm),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                    ),
                    child: Text(
                      'Total: ${_formatCurrency(item.total)}',
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                DocumentActionButtons(item: item, serviceType: 'spp'),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildStatusChip(ApprovalStatus status, {String? statusText}) {
    Color color;
    String text;
    IconData icon;
    
    // Use custom statusText if provided, otherwise use default
    if (statusText != null && statusText.isNotEmpty) {
      text = statusText;
      // "Selesai" hanya hijau — teks "Selesai"/"SELESAI" selalu tampil hijau
      final textLower = text.toLowerCase().trim();
      final isSelesai = textLower == 'selesai';
      final effectiveStatus = isSelesai ? ApprovalStatus.approved : status;
      switch (effectiveStatus) {
        case ApprovalStatus.approved:
          color = Colors.green;
          icon = Icons.check_circle;
          break;
        case ApprovalStatus.rejected:
          color = Colors.red;
          icon = Icons.cancel;
          break;
        case ApprovalStatus.inProgress:
          color = Colors.orange;
          icon = Icons.pending;
          break;
        case ApprovalStatus.pending:
          color = Colors.orange;
          icon = Icons.pending;
          break;
      }
    } else {
      // Use default text
      switch (status) {
        case ApprovalStatus.approved:
          color = Colors.green;
          text = 'Disetujui';
          icon = Icons.check_circle;
          break;
        case ApprovalStatus.rejected:
          color = Colors.red;
          text = 'Ditolak';
          icon = Icons.cancel;
          break;
        case ApprovalStatus.inProgress:
          color = Colors.orange;
          text = 'Proses';
          icon = Icons.pending;
          break;
        case ApprovalStatus.pending:
          color = Colors.orange;
          text = 'Pending';
          icon = Icons.pending;
          break;
      }
    }
    
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.sm,
        vertical: AppSizes.xs,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: AppTextStyles.bodySmall.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
  
  /// Format: tanggal-bulan-tahun jam (dd-MM-yyyy HH:mm:ss)
  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day.toString().padLeft(2, '0')}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
  }
  
  String _formatCurrency(double amount) {
    return 'Rp ${amount.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]}.')}';
  }
}

