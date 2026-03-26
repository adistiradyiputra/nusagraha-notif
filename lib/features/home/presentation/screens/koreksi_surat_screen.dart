import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../models/koreksi_surat_model.dart';
import '../widgets/koreksi_surat_list_item.dart';
import '../widgets/koreksi_surat_tabs.dart';
import 'nusareka_surat_keluar_detail_screen.dart';

/// Layar Daftar Koreksi Surat. Data dari GET /api/surat-keluar/koreksi?tab=... .
/// Jumlah per tab dari GET /api/surat-keluar/koreksi/jumlah (result: monitor, semua, belum, sudah, dikembalikan).
class KoreksiSuratScreen extends StatefulWidget {
  const KoreksiSuratScreen({super.key});

  @override
  State<KoreksiSuratScreen> createState() => _KoreksiSuratScreenState();
}

class _KoreksiSuratScreenState extends State<KoreksiSuratScreen> {
  List<KoreksiSuratItem> _items = [];
  bool _isLoading = true;
  String? _errorMessage;
  int _page = 1;
  static const int _limit = 20;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedTab = 'semua';
  /// 'terbaru' = terbaru ke terlama, 'terlama' = terlama ke terbaru
  String _sortOrder = 'terbaru';
  /// Jumlah per tab dari API koreksi/jumlah: monitor, semua, belum, sudah, dikembalikan.
  Map<String, int> _tabCounts = {};

  @override
  void initState() {
    super.initState();
    _loadJumlah();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _countForTab(String tabKey) {
    // belum_dibaca: gunakan count dari API bila ada, fallback ke belum (Perlu diperiksa)
    if (tabKey == 'belum_dibaca') {
      return _tabCounts['belum_dibaca'] ?? _tabCounts['belum'] ?? 0;
    }
    return _tabCounts[tabKey] ?? 0;
  }

  /// Hapus duplikat berdasarkan skId (keep first occurrence).
  static List<KoreksiSuratItem> _deduplicateBySkId(List<KoreksiSuratItem> list) {
    final seen = <String>{};
    return list.where((e) {
      if (e.skId.isEmpty) return true;
      if (seen.contains(e.skId)) return false;
      seen.add(e.skId);
      return true;
    }).toList();
  }

  List<KoreksiSuratItem> get _filteredItems {
    if (_searchQuery.trim().isEmpty) return _items;
    final q = _searchQuery.trim().toLowerCase();
    return _items.where((item) {
      if ((item.skNoSurat ?? '').toLowerCase().contains(q)) return true;
      if (item.skHal.toLowerCase().contains(q)) return true;
      final status = (item.statusSuratKeterangan ?? '').toLowerCase();
      if (status.isNotEmpty && status.contains(q)) return true;
      if (item.kepadaDisplay.toLowerCase().contains(q)) return true;
      for (final nama in item.kepadaNamaList) {
        if (nama.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  /// List _filteredItems diurutkan: terbaru ke terlama atau terlama ke terbaru
  List<KoreksiSuratItem> get _sortedFilteredItems {
    final list = List<KoreksiSuratItem>.from(_filteredItems);
    list.sort((a, b) {
      final da = DateTime.tryParse(a.skTglSurat ?? '');
      final db = DateTime.tryParse(b.skTglSurat ?? '');
      final ta = da?.millisecondsSinceEpoch ?? 0;
      final tb = db?.millisecondsSinceEpoch ?? 0;
      if (_sortOrder == 'terlama') return ta.compareTo(tb);
      return tb.compareTo(ta);
    });
    return list;
  }

  Future<void> _loadJumlah() async {
    try {
      final response = await ApiService.getNusareka(ApiConstants.nusarekaSuratKeluarKoreksiJumlahEndpoint);
      if (!mounted) return;
      final result = response['result'];
      if (result is Map<String, dynamic>) {
        final Map<String, int> counts = {};
        for (final key in ['monitor', 'semua', 'belum', 'belum_dibaca', 'sudah', 'dikembalikan']) {
          final v = result[key];
          counts[key] = (v is int) ? v : (v is num ? v.toInt() : 0);
        }
        setState(() => _tabCounts = counts);
      }
    } catch (_) {}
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
      // tab=belum_dibaca: API mungkin mendukung; bila tidak, backend bisa fallback ke tab=belum
      final tabParam = _selectedTab == 'belum_dibaca' ? 'belum_dibaca' : _selectedTab;
      final endpoint =
          '${ApiConstants.nusarekaSuratKeluarKoreksiEndpoint}?page=$_page&limit=$_limit&tab=$tabParam';
      final response = await ApiService.getNusareka(endpoint);
      final parsed = KoreksiSuratResponse.fromJson(response);
      if (!mounted) return;
      final deduped = _deduplicateBySkId(parsed.data);
      setState(() {
        if (isRefresh) {
          _items = deduped;
        } else {
          final existingIds = _items.map((e) => e.skId).toSet();
          final newItems = deduped.where((e) => e.skId.isEmpty || !existingIds.contains(e.skId)).toList();
          _items.addAll(newItems);
        }
        _hasMore = parsed.data.length >= _limit;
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

  static String _formatTglIndo(String? tgl) {
    if (tgl == null || tgl.isEmpty) return tgl ?? '';
    final d = DateTime.tryParse(tgl);
    if (d == null) return tgl;
    const bulan = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    const hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    final dayName = d.weekday >= 1 && d.weekday <= 7 ? hari[d.weekday - 1] : '';
    return '$dayName, ${d.day} ${bulan[d.month - 1]} ${d.year}';
  }

  static Color _statusColor(KoreksiSuratItem item) {
    // Setelah batal TTD: nomor "2" + "Ditandatangani" → tampil sebagai Proses Koreksi (warning)
    final nomor = item.statusSuratNomor?.trim() ?? '';
    final s = (item.statusSuratKeterangan ?? '').toLowerCase();
    if (nomor == '2' && s.contains('ditandatangani')) return AppColors.warning;
    if (s.contains('ditolak') || s.contains('dikembalikan')) return AppColors.error;
    if (s.contains('ditandatangani') || s.contains('dikirim') || s.contains('selesai')) return AppColors.success;
    if (s.contains('siap ttd') || s.contains('koreksi')) return AppColors.warning;
    if (s.contains('draft')) return AppColors.textSecondary;
    return AppColors.info;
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
              colors: [AppColors.gradientBlue, AppColors.navyBlue],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Daftar Koreksi Surat',
              style: AppTextStyles.h3.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
            if (_items.isNotEmpty && !_isLoading)
              Text(
                _searchQuery.trim().isEmpty
                    ? '${_items.length} Surat'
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
        ],
      ),
      body: SafeArea(
        child: _isLoading && _items.isEmpty
            ? _buildLoading()
            : _errorMessage != null && _items.isEmpty
                ? _buildError()
                : _items.isEmpty
                    ? _buildEmpty()
                    : _buildContent(),
      ),
    );
  }

  Widget _buildLoading() {
    return Center(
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
            'Memuat daftar koreksi surat...',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSizes.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSizes.lg),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.error_outline_rounded, size: 56, color: AppColors.error),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              _errorMessage!,
              style: AppTextStyles.bodyLarge.copyWith(color: AppColors.textPrimary, height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSizes.xl),
            FilledButton.icon(
              onPressed: () {
                _loadJumlah();
                _load(isRefresh: true);
              },
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('Coba Lagi'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gradientBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg, vertical: AppSizes.sm),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSizes.xl),
            decoration: BoxDecoration(
              color: AppColors.textSecondary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.edit_note_rounded,
              size: 64,
              color: AppColors.textSecondary.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: AppSizes.lg),
          Text(
            'Tidak ada Surat',
            style: AppTextStyles.h3.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSizes.xs),
          Text(
            'Belum ada koreksi surat untuk ditampilkan',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSizes.md, AppSizes.sm, AppSizes.md, AppSizes.xs),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(color: AppColors.inputBorder, width: 1),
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
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: 'Pencarian / filter...',
                hintStyle: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary, fontSize: 14),
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.gradientBlue, size: AppSizes.iconMd),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: AppSizes.iconSm),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm + 2),
              ),
              style: AppTextStyles.input,
            ),
          ),
        ),
        KoreksiSuratTabs(
          selectedTabKey: _selectedTab,
          countForTab: _countForTab,
          onTabSelected: (key) {
            setState(() => _selectedTab = key);
            _load(isRefresh: true);
          },
        ),
        const SizedBox(height: AppSizes.xs),
        Expanded(
          child: _sortedFilteredItems.isEmpty
              ? _buildEmptyTab()
              : RefreshIndicator(
                  color: AppColors.gradientBlue,
                  backgroundColor: Colors.white,
                  onRefresh: () async {
                    await _loadJumlah();
                    await _load(isRefresh: true);
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(AppSizes.md, 0, AppSizes.md, AppSizes.xl),
                    itemCount: _sortedFilteredItems.length + (_hasMore && _searchQuery.trim().isEmpty ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _sortedFilteredItems.length) {
                        if (_hasMore && !_isLoadingMore) {
                          WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
                        }
                        return _hasMore
                            ? Padding(
                                padding: const EdgeInsets.all(AppSizes.md),
                                child: Center(
                                  child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gradientBlue),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink();
                      }
                      final item = _sortedFilteredItems[index];
                      return KoreksiSuratListItem(
                        item: item,
                        formattedTglSurat: _formatTglIndo(item.skTglSurat),
                        formattedLastUpdate: null,
                        statusColor: _statusColor(item),
                        onTap: () {
                          // Penandatangan context: status 27 atau 2 (proses koreksi setelah batal TTD) + Siap TTD / Ditandatangani / Proses Koreksi → tampilkan Kembalikan & Tandatangani
                          final ket = (item.statusSuratKeterangan ?? '').toLowerCase();
                          final isPenandatangan = (item.statusSuratNomor == '27' || item.statusSuratNomor == '2') &&
                              (ket.contains('siap ttd') || ket.contains('ditandatangani') || ket.contains('proses koreksi'));
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => NusarekaSuratKeluarDetailScreen(
                                skIdOrKodeUnik: item.skId,
                                appBarTitle: 'Detail Koreksi Surat',
                                isPenandatanganContext: isPenandatangan,
                              ),
                            ),
                          ).then((result) {
                            if (result == true && context.mounted) {
                              _load(isRefresh: true);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyTab() {
    final found = koreksiSuratTabConfig.where((t) => t['key'] == _selectedTab).toList();
    final tabLabel = found.isEmpty ? _selectedTab : (found.first['label'] as String);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _searchQuery.trim().isEmpty ? Icons.inbox_rounded : Icons.search_off_rounded,
            size: 64,
            color: AppColors.textSecondary.withValues(alpha: 0.6),
          ),
          const SizedBox(height: AppSizes.lg),
          Text(
            _searchQuery.trim().isEmpty
                ? (_selectedTab == 'semua' ? 'Tidak ada Surat' : 'Tidak ada surat di tab $tabLabel')
                : 'Tidak ada hasil',
            style: AppTextStyles.h3.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSizes.xs),
          Text(
            _searchQuery.trim().isEmpty ? 'Belum ada koreksi surat untuk ditampilkan' : 'Coba kata kunci lain',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
