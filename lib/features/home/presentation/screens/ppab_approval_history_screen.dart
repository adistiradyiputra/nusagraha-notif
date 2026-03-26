import 'package:flutter/material.dart';
import 'dart:async';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../models/approval_history_models.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../utils/ppab_approval_history_to_history_mapper.dart';
import '../widgets/approval_history_card.dart';

class PPABApprovalHistoryScreen extends StatefulWidget {
  const PPABApprovalHistoryScreen({super.key});

  @override
  State<PPABApprovalHistoryScreen> createState() => _PPABApprovalHistoryScreenState();
}

class _PPABApprovalHistoryScreenState extends State<PPABApprovalHistoryScreen> {
  List<ApprovalHistoryItem> _approvalItems = [];
  List<ApprovalHistoryItem> _filteredItems = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _errorMessage;
  String _searchQuery = '';
  int _offset = 0;
  // Load 10 items per page; load more on scroll
  static const int _requestedLimit = 10;
  int _pageSize = _requestedLimit;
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
      // Ensure we truly refetch from server
      PpabApprovalRepositoryImpl.clearApprovalHistoryCache();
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
      print('PPAB Approval History: Starting to load data...');
      final repository = PpabApprovalRepositoryImpl();
      final ppabItems = await repository.getApprovalHistory(
        limit: _requestedLimit,
        offset: _offset,
      );

      print('PPAB Approval History: Received ${ppabItems.length} items from API');

      final newItems = ppabItems
          .map((item) {
            try {
              return PpabApprovalHistoryToHistoryMapper.toApprovalHistoryItem(item);
            } catch (e) {
              print('PPAB Approval History: Error mapping item ${item.id}: $e');
              rethrow;
            }
          })
          .toList();

      print('PPAB Approval History: Mapped ${newItems.length} items successfully');

      setState(() {
        _pageSize = PpabApprovalRepositoryImpl.lastApprovalHistoryPageSize;
        _approvalItems.addAll(newItems);
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _hasMore = _approvalItems.length < PpabApprovalRepositoryImpl.lastApprovalHistoryTotalCount;
        _isLoading = false;
      });
      
      print('PPAB Approval History: Total items in list: ${_approvalItems.length}');
      print('PPAB Approval History: Filtered items: ${_filteredItems.length}');
    } catch (e, stackTrace) {
      print('PPAB Approval History: Error loading data: $e');
      print('PPAB Approval History: Stack trace: $stackTrace');
      setState(() {
        _errorMessage = 'Gagal memuat riwayat approval PPAB: ${e.toString().replaceAll('Exception: ', '')}';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
      _offset += _pageSize;
    });

    try {
      final repository = PpabApprovalRepositoryImpl();
      final ppabItems = await repository.getApprovalHistory(
        limit: _requestedLimit,
        offset: _offset,
      );

      final newItems = ppabItems
          .map((item) => PpabApprovalHistoryToHistoryMapper.toApprovalHistoryItem(item))
          .toList();

      setState(() {
        _pageSize = PpabApprovalRepositoryImpl.lastApprovalHistoryPageSize;
        _approvalItems.addAll(newItems);
        _filteredItems = _filterItems(_approvalItems, _searchQuery);
        _hasMore = _approvalItems.length < PpabApprovalRepositoryImpl.lastApprovalHistoryTotalCount;
        _isLoadingMore = false;
      });
    } catch (e) {
      setState(() {
        _offset -= _pageSize; // Revert offset on error
        _isLoadingMore = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    print('PPAB Approval History: Search query changed to: "$query"');
    print('PPAB Approval History: Total approval items: ${_approvalItems.length}');
    
    _debounceTimer?.cancel();
    
    // Update immediately for better UX
    setState(() {
      _searchQuery = query;
      _filteredItems = _filterItems(_approvalItems, query);
    });
    
    print('PPAB Approval History: Filtered items after search: ${_filteredItems.length}');
  }

  List<ApprovalHistoryItem> _filterItems(List<ApprovalHistoryItem> items, String query) {
    if (query.isEmpty || query.trim().isEmpty) {
      return items;
    }
    
    final lowerQuery = query.toLowerCase().trim();
    print('PPAB Approval History: Filtering ${items.length} items with query: "$lowerQuery"');
    
    final filtered = items.where((item) {
      try {
        // 1. Cari di number (ID dokumen) - contoh: "12738", "0050/01/2026/PPAB..."
        if (item.number.isNotEmpty && item.number.toLowerCase().contains(lowerQuery)) {
          return true;
        }
        
        // 2. Cari di description (termasuk pembuat dan perihal)
        // Description format: "Pembuat: <nama>\nPerihal: <perihal>"
        if (item.description.isNotEmpty && item.description.toLowerCase().contains(lowerQuery)) {
          return true;
        }
        
        // 3. Cari di item (items list) - contoh: "Printer (Printer)", "CYLINDER SLEEVE:PISTON..."
        if (item.item.isNotEmpty && item.item.toLowerCase().contains(lowerQuery)) {
          return true;
        }
        
        // 4. Cari di statusText (status seperti "SELESAI", "Dikembalikan", "Menunggu ttd...", dll)
        // Ini akan menangkap pencarian "selesai" dan "dikembalikan" secara otomatis
        if (item.statusText != null && item.statusText!.isNotEmpty) {
          final statusText = item.statusText!.toLowerCase();
          if (statusText.contains(lowerQuery)) {
            return true;
          }
        }
        
        return false;
      } catch (e) {
        // Jika ada error, skip item ini
        print('Error filtering item ${item.id}: $e');
        return false;
      }
    }).toList();
    
    print('PPAB Approval History: Found ${filtered.length} matching items');
    return filtered;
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
          'Riwayat Approval PPAB',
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
                              hintText: 'Cari ID, nomor, deskripsi, status (selesai/dikembalikan)...',
                              hintStyle: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.textSecondary,
                              ),
                              prefixIcon: Icon(
                                Icons.search,
                                color: AppColors.textSecondary,
                                size: AppSizes.iconMd,
                              ),
                              suffixIcon: _searchQuery.isNotEmpty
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
                            onChanged: (value) {
                              print('PPAB Approval History: TextField onChanged called with: "$value"');
                              _onSearchChanged(value);
                            },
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
                                    return ApprovalHistoryCard(
                                      item: item,
                                      serviceType: 'ppab',
                                      onPrGenerated: () {
                                        // Refresh list after PR is generated
                                        _loadApprovalHistory(isRefresh: true);
                                      },
                                    );
                                  },
                                ),
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
