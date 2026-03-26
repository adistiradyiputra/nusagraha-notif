import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/repositories/pengadaan_monitoring_repository_impl.dart';
import '../../domain/entities/pengadaan_monitoring_page.dart';
import '../widgets/pengadaan_pdf_viewer_modal.dart';

class PengadaanMonitoringScreen extends StatefulWidget {
  const PengadaanMonitoringScreen({super.key});

  @override
  State<PengadaanMonitoringScreen> createState() => _PengadaanMonitoringScreenState();
}

class _PengadaanMonitoringScreenState extends State<PengadaanMonitoringScreen> {
  final _repo = PengadaanMonitoringRepositoryImpl();
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;

  String _unitNama = '';
  int _page = 1;
  int _perPage = 10;
  int _totalRecords = 0;
  bool _hasNext = true;

  String _search = '';

  List<PengadaanMonitoringItem> _items = [];
  List<PengadaanMonitoringItem> _filtered = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.read<AuthProvider>();
    final puslit = (auth.user?.puslit ?? '').trim();
    if (_unitNama.isEmpty) {
      _unitNama = puslit;
      _load(firstLoad: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent * 0.8 &&
        !_isLoadingMore &&
        _hasNext) {
      _loadMore();
    }
  }

  Future<void> _load({required bool firstLoad}) async {
    if (_unitNama.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'Unit (puslit) tidak ditemukan pada data login. Silakan login ulang.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      if (firstLoad) {
        _page = 1;
        _items = [];
        _filtered = [];
        _hasNext = true;
      }
    });

    try {
      final page = await _repo.getMonitoringList(
        unitNama: _unitNama,
        page: _page,
        perPage: _perPage,
      );

      setState(() {
        _totalRecords = page.pagination.totalRecords;
        _hasNext = page.pagination.hasNext;
        _items.addAll(page.data);
        _filtered = _applySearch(_items, _search);
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_hasNext) return;
    setState(() => _isLoadingMore = true);
    try {
      final nextPage = _page + 1;
      final page = await _repo.getMonitoringList(
        unitNama: _unitNama,
        page: nextPage,
        perPage: _perPage,
      );
      setState(() {
        _page = nextPage;
        _hasNext = page.pagination.hasNext;
        _items.addAll(page.data);
        _filtered = _applySearch(_items, _search);
        _isLoadingMore = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingMore = false;
      });
    }
  }

  List<PengadaanMonitoringItem> _applySearch(List<PengadaanMonitoringItem> list, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [...list];
    return list.where((x) {
      return x.documentNum.toLowerCase().contains(q) ||
          x.department.toLowerCase().contains(q) ||
          x.metode.toLowerCase().contains(q) ||
          x.description.toLowerCase().contains(q) ||
          x.status.toLowerCase().contains(q);
    }).toList();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      setState(() {
        _search = value;
        _filtered = _applySearch(_items, _search);
      });
    });
  }

  void _openPdf(PengadaanMonitoringItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => PengadaanPdfViewerModal(item: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.gradientBlue, AppColors.navyBlue],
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
          'Monitoring Pengadaan',
          style: AppTextStyles.h3.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: ColoredBox(
            color: Colors.white,
            child: Column(
              children: [
                _buildFilters(),
                const SizedBox(height: AppSizes.md),
                Expanded(child: _buildList()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 420;

              final unitChip = Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  color: Colors.grey.shade50,
                ),
                child: Text(
                  _unitNama.isNotEmpty ? _unitNama : '-',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              );

              final perPageDropdown = DropdownButtonFormField<int>(
                value: _perPage,
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  ),
                ),
                items: const [10, 25, 50].map((v) {
                  return DropdownMenuItem(
                    value: v,
                    child: Text(
                      '$v per halaman',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _perPage = v);
                },
              );

              final filterButton = ElevatedButton(
                onPressed: _isLoading ? null : () => _load(firstLoad: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  ),
                ),
                child: const Text('Filter'),
              );

              if (isNarrow) {
                return Column(
                  children: [
                    SizedBox(width: double.infinity, child: unitChip),
                    const SizedBox(height: AppSizes.sm),
                    Row(
                      children: [
                        Expanded(child: perPageDropdown),
                        const SizedBox(width: AppSizes.sm),
                        filterButton,
                      ],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: unitChip),
                  const SizedBox(width: AppSizes.sm),
                  SizedBox(width: 160, child: perPageDropdown),
                  const SizedBox(width: AppSizes.sm),
                  filterButton,
                ],
              );
            },
          ),
          const SizedBox(height: AppSizes.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search...',
                    prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      borderSide: const BorderSide(color: AppColors.primaryBlue),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: AppSizes.sm),
              Text(
                'Total: $_totalRecords records',
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
              const SizedBox(height: AppSizes.sm),
              Text(
                _error!,
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.sm),
              ElevatedButton(onPressed: () => _load(firstLoad: true), child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );
    }

    if (_filtered.isEmpty) {
      return Center(
        child: Text(
          'Tidak ada data',
          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(firstLoad: true),
      child: ListView.builder(
        controller: _scrollController,
        itemCount: _filtered.length + (_isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (_isLoadingMore && index == _filtered.length) {
            return const Padding(
              padding: EdgeInsets.all(AppSizes.md),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final item = _filtered[index];
          return _buildRowCard(item, index: index);
        },
      ),
    );
  }

  Widget _buildRowCard(PengadaanMonitoringItem item, {required int index}) {
    Color statusColor() {
      final s = item.status.toLowerCase();
      if (s.contains('selesai') || s.contains('approved')) return Colors.green;
      if (s.contains('belum') || s.contains('pending')) return Colors.orange;
      if (s.contains('tolak') || s.contains('reject')) return Colors.red;
      return Colors.blueGrey;
    }

    String fmtCurrency(double v) {
      return v.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\\d{1,3})(?=(\\d{3})+(?!\\d))'),
        (m) => '${m[1]}.',
      );
    }

    String fmtDate(DateTime? d) {
      if (d == null) return '-';
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.sm),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(
          color: Colors.grey.shade200,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${index + 1}.', style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.documentNum,
                        style: AppTextStyles.bodyLarge.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.department,
                        style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.description,
                        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _openPdf(item),
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                  tooltip: 'PDF',
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),
            Row(
              children: [
                Expanded(
                  child: _chip('Metode', item.metode),
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: _chip('Tanggal', fmtDate(item.pengadaanDate)),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Rp ${fmtCurrency(item.total)}',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusColor().withOpacity(0.1),
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  ),
                  child: Text(
                    item.status,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: statusColor(),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}


