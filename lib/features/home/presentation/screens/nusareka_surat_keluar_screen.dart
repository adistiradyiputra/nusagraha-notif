import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../models/surat_keluar_model.dart';
import 'koreksi_surat_screen.dart';
import 'nusareka_surat_keluar_detail_screen.dart';

class NusarekaSuratKeluarScreen extends StatefulWidget {
  const NusarekaSuratKeluarScreen({super.key});

  @override
  State<NusarekaSuratKeluarScreen> createState() =>
      _NusarekaSuratKeluarScreenState();
}

/// Tab filter sama seperti web: Semua, Draft, Koreksi, Ditandatangani, Ditolak
const List<Map<String, dynamic>> _tabs = [
  {'key': 'semua', 'label': 'Semua', 'icon': Icons.list_rounded},
  {'key': 'draft', 'label': 'Draft', 'icon': Icons.hourglass_empty_rounded},
  {'key': 'koreksi', 'label': 'Koreksi', 'icon': Icons.edit_note_rounded},
  {'key': 'ditandatangani', 'label': 'Ditandatangani', 'icon': Icons.check_circle_rounded},
  {'key': 'ditolak', 'label': 'Ditolak', 'icon': Icons.cancel_rounded},
];

class _NusarekaSuratKeluarScreenState extends State<NusarekaSuratKeluarScreen> {
  List<SuratKeluarItem> _items = [];
  bool _isLoading = true;
  String? _errorMessage;
  int _page = 1;
  static const int _limit = 50;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedTab = 'semua';
  /// ID card yang bagian Kepada-nya sedang di-expand (dropdown kebawah)
  String? _expandedKepadaId;
  /// ID card yang bagian Hal (isi ringkas) sedang di-expand agar bisa lihat semua teks
  String? _expandedHalId;
  /// 'terbaru' = terbaru ke terlama, 'terlama' = terlama ke terbaru
  String _sortOrder = 'terbaru';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Jumlah per tab (client-side dari _items)
  int _countForTab(String tabKey) {
    if (tabKey == 'semua') return _items.length;
    return _items.where((e) => e.statusTabKey == tabKey).length;
  }

  /// List setelah filter tab + search (sesuai web: Semua/Draft/Koreksi/Ditandatangani/Ditolak)
  List<SuratKeluarItem> get _filteredItems {
    List<SuratKeluarItem> byTab = _selectedTab == 'semua'
        ? List<SuratKeluarItem>.from(_items)
        : _items.where((e) => e.statusTabKey == _selectedTab).toList();
    if (_searchQuery.trim().isEmpty) return byTab;
    final q = _searchQuery.trim().toLowerCase();
    return byTab.where((item) {
      if ((item.noSurat ?? '').toLowerCase().contains(q)) return true;
      if (item.hal.toLowerCase().contains(q)) return true;
      final status = (item.statusKeterangan ?? item.status ?? '').toLowerCase();
      final statusDisp = item.statusDisplay.toLowerCase();
      if (status.isNotEmpty && status.contains(q)) return true;
      if (statusDisp.isNotEmpty && statusDisp.contains(q)) return true;
      if (item.kepadaDisplay.toLowerCase().contains(q)) return true;
      for (final nama in item.kepadaNamaList) {
        if (nama.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  /// List _filteredItems diurutkan: terbaru ke terlama atau terlama ke terbaru
  List<SuratKeluarItem> get _sortedFilteredItems {
    final list = List<SuratKeluarItem>.from(_filteredItems);
    list.sort((a, b) {
      final da = DateTime.tryParse(a.lastUpdate ?? a.tglSurat ?? '');
      final db = DateTime.tryParse(b.lastUpdate ?? b.tglSurat ?? '');
      final ta = da?.millisecondsSinceEpoch ?? 0;
      final tb = db?.millisecondsSinceEpoch ?? 0;
      if (_sortOrder == 'terlama') return ta.compareTo(tb);
      return tb.compareTo(ta);
    });
    return list;
  }

  /// API: { "success", "msg", "result": { "data": [...], "total", "page", "limit" } }
  List<SuratKeluarItem> _parseResponse(dynamic response) {
    if (response == null) return [];
    if (response is List) {
      return response
          .whereType<Map<String, dynamic>>()
          .map((e) => SuratKeluarItem.fromJson(e))
          .toList();
    }
    if (response is Map<String, dynamic>) {
      final result = response['result'];
      if (result is Map<String, dynamic>) {
        final data = result['data'];
        if (data is List) {
          return data
              .whereType<Map<String, dynamic>>()
              .map((e) => SuratKeluarItem.fromJson(e))
              .toList();
        }
      }
      final data = response['data'];
      if (data is List) {
        return data
            .whereType<Map<String, dynamic>>()
            .map((e) => SuratKeluarItem.fromJson(e))
            .toList();
      }
    }
    return [];
  }

  String _formatTglIndo(String? tgl) {
    if (tgl == null || tgl.isEmpty) return tgl ?? '';
    final d = DateTime.tryParse(tgl);
    if (d == null) return tgl;
    const bulan = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    return '${d.day} ${bulan[d.month - 1]} ${d.year}';
  }

  /// Format last update: "2026-02-02 11:45:43" -> "2 Februari 2026 Jam 11:45"
  String _formatLastUpdate(String? dt) {
    if (dt == null || dt.isEmpty) return '';
    final d = DateTime.tryParse(dt);
    if (d == null) return dt;
    const bulan = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${bulan[d.month - 1]} ${d.year} Jam $h:$m';
  }

  Color _statusColor(String? status) {
    if (status == null || status.isEmpty) return AppColors.info;
    final s = status.toLowerCase();
    if (s.contains('ditolak')) return AppColors.error;
    if (s == 'tte' || s.contains('ditandatangani') || s.contains('dikirim') ||
        s.contains('selesai')) return AppColors.success;
    if (s.contains('siap ttd') || s.contains('koreksi')) return AppColors.warning;
    if (s.contains('draft')) return AppColors.textSecondary;
    return AppColors.info;
  }

  Future<void> _load({bool isRefresh = false}) async {
    if (isRefresh) {
      setState(() {
        _page = 1;
        _hasMore = true;
        _items = [];
      });
    }

    setState(() {
      _isLoading = _items.isEmpty;
      _errorMessage = null;
    });

    try {
      final endpoint =
          '${ApiConstants.nusarekaSuratKeluarEndpoint}?page=$_page&limit=$_limit';
      final response = await ApiService.getNusareka(endpoint);
      final list = _parseResponse(response);

      if (!mounted) return;
      setState(() {
        if (isRefresh) {
          _items = list;
        } else {
          _items.addAll(list);
        }
        _hasMore = list.length >= _limit;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() {
      _isLoadingMore = true;
      _page++;
    });
    await _load(isRefresh: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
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
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Surat Keluar',
              style: AppTextStyles.h3.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
            if (_items.isNotEmpty && !_isLoading)
              Text(
                _searchQuery.trim().isEmpty
                    ? '${_items.length} surat'
                    : '${_filteredItems.length} dari ${_items.length}',
                style: AppTextStyles.bodySmall.copyWith(
                  color: Colors.white70,
                  fontSize: 11,
                ),
              ),
          ],
        ),
        centerTitle: true,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded, color: Colors.white, size: 22),
            tooltip: 'Urutan surat',
            onSelected: (value) => setState(() => _sortOrder = value),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'terbaru',
                child: Row(
                  children: [
                    Icon(_sortOrder == 'terbaru' ? Icons.check_rounded : null,
                        color: AppColors.gradientBlue, size: 20),
                    const SizedBox(width: 8),
                    const Text('Terbaru ke terlama'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'terlama',
                child: Row(
                  children: [
                    Icon(_sortOrder == 'terlama' ? Icons.check_rounded : null,
                        color: AppColors.gradientBlue, size: 20),
                    const SizedBox(width: 8),
                    const Text('Terlama ke terbaru'),
                  ],
                ),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.edit_note_rounded, color: Colors.white, size: 22),
            tooltip: 'Daftar Koreksi Surat',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const KoreksiSuratScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading && _items.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 80,
                      height: 80,
                      child: Lottie.asset(
                        'assets/lottie/icon-loading.json',
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: AppSizes.lg),
                    Text(
                      'Memuat surat keluar...',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null && _items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.xl),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(AppSizes.lg),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.error_outline_rounded,
                              size: 56,
                              color: AppColors.error,
                            ),
                          ),
                          const SizedBox(height: AppSizes.lg),
                          Text(
                            _errorMessage!,
                            style: AppTextStyles.bodyLarge.copyWith(
                              color: AppColors.textPrimary,
                              height: 1.4,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSizes.xl),
                          FilledButton.icon(
                            onPressed: () => _load(isRefresh: true),
                            icon: const Icon(Icons.refresh_rounded, size: 20),
                            label: const Text('Coba Lagi'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gradientBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppSizes.lg,
                                  vertical: AppSizes.sm),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppSizes.radiusMd),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AppSizes.xl),
                              decoration: BoxDecoration(
                                color: AppColors.textSecondary
                                    .withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.outbox_rounded,
                                size: 64,
                                color: AppColors.textSecondary
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            const SizedBox(height: AppSizes.lg),
                            Text(
                              'Tidak ada surat keluar',
                              style: AppTextStyles.h3.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: AppSizes.xs),
                            Text(
                              'Belum ada surat keluar untuk ditampilkan',
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                                AppSizes.md, AppSizes.sm, AppSizes.md,
                                AppSizes.xs),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius:
                                    BorderRadius.circular(AppSizes.radiusMd),
                                border: Border.all(
                                    color: AppColors.inputBorder, width: 1),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: TextField(
                                controller: _searchController,
                                onChanged: (value) =>
                                    setState(() => _searchQuery = value),
                                decoration: InputDecoration(
                                  hintText:
                                      'Pencarian / filter...',
                                  hintStyle: AppTextStyles.bodyMedium.copyWith(
                                    color: AppColors.textSecondary,
                                    fontSize: 14,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.search_rounded,
                                    color: AppColors.gradientBlue,
                                    size: AppSizes.iconMd,
                                  ),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: Icon(
                                            Icons.clear_rounded,
                                            color: AppColors.textSecondary,
                                            size: AppSizes.iconSm,
                                          ),
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                        )
                                      : null,
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: AppSizes.md,
                                    vertical: AppSizes.sm + 2,
                                  ),
                                ),
                                style: AppTextStyles.input,
                              ),
                            ),
                          ),
                          // Tab: Semua, Draft, Koreksi, Ditandatangani, Ditolak (sesuai web)
                          SizedBox(
                            height: 52,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppSizes.md, vertical: AppSizes.xs),
                              children: _tabs.map((tab) {
                                final key = tab['key'] as String;
                                final label = tab['label'] as String;
                                final icon = tab['icon'] as IconData;
                                final count = _countForTab(key);
                                final isSelected = _selectedTab == key;
                                return Padding(
                                  padding: const EdgeInsets.only(right: AppSizes.sm),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => setState(() => _selectedTab = key),
                                      borderRadius: BorderRadius.circular(12),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: AppSizes.sm + 2,
                                            vertical: AppSizes.sm),
                                        decoration: BoxDecoration(
                                          gradient: isSelected
                                              ? const LinearGradient(
                                                  colors: [
                                                    AppColors.gradientBlue,
                                                    AppColors.navyBlue,
                                                  ],
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                )
                                              : null,
                                          color: isSelected
                                              ? null
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(12),
                                          boxShadow: isSelected
                                              ? [
                                                  BoxShadow(
                                                    color: AppColors.gradientBlue
                                                        .withValues(alpha: 0.35),
                                                    blurRadius: 8,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ]
                                              : [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(alpha: 0.06),
                                                    blurRadius: 6,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                          border: Border.all(
                                            color: isSelected
                                                ? Colors.transparent
                                                : AppColors.inputBorder,
                                            width: 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              icon,
                                              size: 18,
                                              color: isSelected
                                                  ? Colors.white
                                                  : AppColors.textSecondary,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              label,
                                              style: AppTextStyles.bodySmall
                                                  .copyWith(
                                                color: isSelected
                                                    ? Colors.white
                                                    : AppColors.textPrimary,
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                                fontSize: 12,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? Colors.white.withValues(alpha: 0.25)
                                                    : AppColors.backgroundLight,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '$count',
                                                style: AppTextStyles.bodySmall
                                                    .copyWith(
                                                  color: isSelected
                                                      ? Colors.white
                                                      : AppColors.textSecondary,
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
                          ),
                          const SizedBox(height: AppSizes.xs),
                          Expanded(
                            child: _sortedFilteredItems.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          _searchQuery.trim().isEmpty
                                              ? Icons.inbox_rounded
                                              : Icons.search_off_rounded,
                                          size: 64,
                                          color: AppColors.textSecondary
                                              .withValues(alpha: 0.6),
                                        ),
                                        const SizedBox(height: AppSizes.lg),
                                        Text(
                                          _searchQuery.trim().isEmpty
                                              ? (_selectedTab == 'semua'
                                                  ? 'Tidak ada surat keluar'
                                                  : 'Tidak ada surat di tab ${_tabs.firstWhere((t) => t['key'] == _selectedTab)['label']}')
                                              : 'Tidak ada hasil',
                                          style: AppTextStyles.h3.copyWith(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: AppSizes.xs),
                                        Text(
                                          _searchQuery.trim().isEmpty
                                              ? 'Belum ada surat keluar untuk ditampilkan'
                                              : 'Coba kata kunci lain',
                                          style: AppTextStyles.bodyMedium
                                              .copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  )
                                : RefreshIndicator(
                                    color: AppColors.gradientBlue,
                                    backgroundColor: Colors.white,
                                    onRefresh: () => _load(isRefresh: true),
                                    child: ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                          AppSizes.md, 0, AppSizes.md,
                                          AppSizes.xl),
                                      itemCount: _sortedFilteredItems.length +
                                          (_hasMore &&
                                                  _searchQuery.trim().isEmpty
                                              ? 1
                                              : 0),
                                      itemBuilder: (context, index) {
                                        if (index == _sortedFilteredItems.length) {
                                          if (_hasMore && !_isLoadingMore) {
                                            WidgetsBinding.instance
                                                .addPostFrameCallback(
                                                    (_) => _loadMore());
                                          }
                                          return _hasMore
                                              ? Padding(
                                                  padding: const EdgeInsets.all(
                                                      AppSizes.md),
                                                  child: Center(
                                                    child: SizedBox(
                                                      width: 40,
                                                      height: 40,
                                                      child: Lottie.asset(
                                                        'assets/lottie/icon-loading.json',
                                                        fit: BoxFit.contain,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                              : const SizedBox.shrink();
                                        }
                                        return InkWell(
                                          onTap: () {
                                            final item = _sortedFilteredItems[index];
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  NusarekaSuratKeluarDetailScreen(
                                                skIdOrKodeUnik: item.id,
                                              ),
                                            ),
                                          ).then((result) {
                                            if (result == true && mounted) {
                                              _load(isRefresh: true);
                                            }
                                          });
                                          },
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          child: _buildCard(
                                              _sortedFilteredItems[index]),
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

  Widget _buildCard(SuratKeluarItem item) {
    final statusLabel = item.statusDisplay;
    final statusColor = _statusColor(item.status);
    final noSurat = item.noSurat?.trim().isNotEmpty == true
        ? item.noSurat!
        : '—';
    final tglSurat = item.tglSurat != null && item.tglSurat!.isNotEmpty
        ? _formatTglIndo(item.tglSurat)
        : '—';
    final lastUpdateStr = item.lastUpdate != null && item.lastUpdate!.isNotEmpty
        ? _formatLastUpdate(item.lastUpdate)
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyBlue.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.gradientBlue,
                      AppColors.navyBlue.withValues(alpha: 0.75),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSizes.md, AppSizes.md, AppSizes.md, AppSizes.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Baris atas: Nomor Surat (kiri) + Status (pojok kanan atas)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              noSurat,
                              style: AppTextStyles.bodyLarge.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.navyBlue,
                                letterSpacing: 0.2,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (statusLabel.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                statusLabel,
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: statusColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      // Hal / Isi Ringkas - tap untuk lihat semua jika panjang
                      if (item.hal.isNotEmpty && item.hal != '-') ...[
                        const SizedBox(height: 6),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _expandedHalId =
                                    _expandedHalId == item.id ? null : item.id;
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 2, horizontal: 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.hal,
                                    style: AppTextStyles.bodyMedium.copyWith(
                                      color: AppColors.textPrimary,
                                      height: 1.4,
                                      fontSize: 13,
                                    ),
                                    maxLines:
                                        _expandedHalId == item.id ? null : 2,
                                    overflow: _expandedHalId == item.id
                                        ? null
                                        : TextOverflow.ellipsis,
                                  ),
                                  if (item.hal.length > 80) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          _expandedHalId == item.id
                                              ? Icons.keyboard_arrow_up_rounded
                                              : Icons.keyboard_arrow_down_rounded,
                                          size: 18,
                                          color: AppColors.gradientBlue,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _expandedHalId == item.id
                                              ? 'Tutup'
                                              : 'Selengkapnya',
                                          style: AppTextStyles.bodySmall
                                              .copyWith(
                                            color: AppColors.gradientBlue,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      // Jenis Surat + Konseptor (jika ada)
                      if ((item.jenisSurat ?? '').isNotEmpty ||
                          (item.konseptor ?? '').isNotEmpty) ...[
                        _buildCardRow(
                          Icons.description_outlined,
                          [
                            if ((item.jenisSurat ?? '').isNotEmpty)
                              item.jenisSurat!,
                            if ((item.konseptor ?? '').isNotEmpty)
                              'Konseptor: ${item.konseptor}',
                          ].join(' · '),
                        ),
                        const SizedBox(height: 6),
                      ],
                      // Tgl. Surat + Asal Surat
                      _buildCardRow(
                        Icons.calendar_today_rounded,
                        [
                          'Tgl. Surat: $tglSurat',
                          if ((item.asalSurat ?? '').isNotEmpty)
                            'Asal: ${item.asalSurat}',
                        ].where((e) => e.isNotEmpty).join(' · '),
                      ),
                      // Kepada (Tujuan Surat) - klik untuk expand dropdown ke bawah seperti di web
                      if (item.kepadaNamaList.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _expandedKepadaId =
                                    _expandedKepadaId == item.id ? null : item.id;
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 4, horizontal: 2),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: AppColors.backgroundLight,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.person_outline_rounded,
                                      size: 14,
                                      color: AppColors.gradientBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              'Kepada (Tujuan Surat):',
                                              style: AppTextStyles.bodySmall
                                                  .copyWith(
                                                color: AppColors.textSecondary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(
                                              _expandedKepadaId == item.id
                                                  ? Icons
                                                      .keyboard_arrow_up_rounded
                                                  : Icons
                                                      .keyboard_arrow_down_rounded,
                                              size: 18,
                                              color: AppColors.gradientBlue,
                                            ),
                                          ],
                                        ),
                                        if (_expandedKepadaId == item.id) ...[
                                          const SizedBox(height: 6),
                                          // Daftar penerima memanjang ke bawah seperti di web
                                          ...item.kepadaNamaList
                                              .asMap()
                                              .entries
                                              .map((e) => Padding(
                                                    padding: const EdgeInsets
                                                        .only(bottom: 4),
                                                    child: Text(
                                                      '${e.key + 1}. ${e.value}',
                                                      style: AppTextStyles
                                                          .bodySmall
                                                          .copyWith(
                                                        color: AppColors
                                                            .textPrimary,
                                                        height: 1.35,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  )),
                                        ] else ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            item.kepadaDisplay,
                                            style: AppTextStyles.bodySmall
                                                .copyWith(
                                              color: AppColors.textSecondary,
                                              height: 1.3,
                                              fontSize: 12,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      // Last Update (jika ada) - di bawah Kepada
                      if (lastUpdateStr != null &&
                          lastUpdateStr.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _buildCardRow(
                          Icons.update_rounded,
                          'Update: $lastUpdateStr',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardRow(IconData icon, String text) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.backgroundLight,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 14, color: AppColors.gradientBlue),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
              height: 1.3,
              fontSize: 12,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
