import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../models/disposisi_list_model.dart';
import 'nusareka_surat_masuk_detail_screen.dart';

/// Tab filter: Prioritas, Semua, Perlu Aksi, Proses, Selesai (tanpa "Belum Dibaca")
const List<Map<String, dynamic>> _disposisiTabs = [
  {'key': 'prioritas', 'label': 'Prioritas', 'icon': Icons.bolt_rounded},
  {'key': 'semua', 'label': 'Semua', 'icon': Icons.description_rounded},
  {'key': 'perlu_aksi', 'label': 'Perlu Aksi', 'icon': Icons.hourglass_top_rounded},
  {'key': 'proses', 'label': 'Proses', 'icon': Icons.hourglass_empty_rounded},
  {'key': 'selesai', 'label': 'Selesai', 'icon': Icons.check_circle_rounded},
];

class NusarekaDisposisiScreen extends StatefulWidget {
  const NusarekaDisposisiScreen({super.key});

  @override
  State<NusarekaDisposisiScreen> createState() => _NusarekaDisposisiScreenState();
}

class _NusarekaDisposisiScreenState extends State<NusarekaDisposisiScreen> {
  List<DisposisiListItem> _items = [];
  bool _isLoading = true;
  String? _errorMessage;
  int _page = 1;
  static const int _limit = 20;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  int? _totalFromApi;
  /// Jumlah per tab dari API GET disposisi/jumlah (semua, belum=Perlu Aksi, sudah=Selesai). Proses belum ada di API.
  int? _countSemua;
  int? _countPerluAksi;
  int? _countSelesai;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedTab = 'semua';
  String? _expandedHalId;
  /// 'terbaru' = terbaru ke terlama, 'terlama' = terlama ke terbaru
  String _sortOrder = 'terbaru';

  @override
  void initState() {
    super.initState();
    _load();
    _loadJumlah();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _countForTab(String tabKey) {
    if (tabKey == 'belum_dibaca') {
      return _items.where((e) => _isBelumDibaca(e)).length;
    }
    if (tabKey == 'prioritas') return 0;
    // Proses belum ada di API — hitung dari list yang sudah diload
    if (tabKey == 'proses') {
      return _items.where((e) => e.statusTabKey == tabKey).length;
    }
    // Semua, Perlu Aksi, Selesai: pakai jumlah dari API bila ada
    if (tabKey == 'semua') return _countSemua ?? _items.length;
    if (tabKey == 'perlu_aksi') return _countPerluAksi ?? _items.where((e) => e.statusTabKey == tabKey).length;
    if (tabKey == 'selesai') return _countSelesai ?? _items.where((e) => e.statusTabKey == tabKey).length;
    return _items.where((e) => e.statusTabKey == tabKey).length;
  }

  /// True bila disposisi belum dibaca (status_dibaca_label mengandung "Belum").
  bool _isBelumDibaca(DisposisiListItem item) {
    final label = (item.statusDibacaLabel ?? '').trim().toLowerCase();
    return label.contains('belum') || label == 'belum dibaca';
  }

  List<DisposisiListItem> get _filteredItems {
    List<DisposisiListItem> byTab;
    if (_selectedTab == 'belum_dibaca') {
      byTab = _items.where((e) => _isBelumDibaca(e)).toList();
    } else if (_selectedTab == 'semua') {
      byTab = List<DisposisiListItem>.from(_items);
    } else if (_selectedTab == 'prioritas') {
      byTab = <DisposisiListItem>[];
    } else {
      byTab = _items.where((e) => e.statusTabKey == _selectedTab).toList();
    }
    if (_searchQuery.trim().isEmpty) return byTab;
    final q = _searchQuery.trim().toLowerCase();
    return byTab.where((item) {
      if (item.noSurat.toLowerCase().contains(q)) return true;
      if (item.hal.toLowerCase().contains(q)) return true;
      if (item.asal.toLowerCase().contains(q)) return true;
      if ((item.statusLabel).toLowerCase().contains(q)) return true;
      if ((item.pendispoNama ?? '').toLowerCase().contains(q)) return true;
      if ((item.pendispoJabatan ?? '').toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  /// List _filteredItems diurutkan: terbaru ke terlama atau terlama ke terbaru
  List<DisposisiListItem> get _sortedFilteredItems {
    final list = List<DisposisiListItem>.from(_filteredItems);
    list.sort((a, b) {
      final da = DateTime.tryParse(a.tglTerima ?? a.tglSurat ?? '');
      final db = DateTime.tryParse(b.tglTerima ?? b.tglSurat ?? '');
      final ta = da?.millisecondsSinceEpoch ?? 0;
      final tb = db?.millisecondsSinceEpoch ?? 0;
      // terbaru = newest first (descending), terlama = oldest first (ascending)
      if (_sortOrder == 'terlama') return tb.compareTo(ta);
      return ta.compareTo(tb);
    });
    return list;
  }

  List<DisposisiListItem> _parseResponse(dynamic response) {
    if (response == null) return [];
    if (response is! Map<String, dynamic>) return [];
    final result = response['result'];
    if (result is! Map<String, dynamic>) return [];
    final total = result['total'];
    if (total != null) _totalFromApi = total is int ? total : int.tryParse(total.toString());
    final data = result['data'];
    if (data is! List) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((e) => DisposisiListItem.fromJson(e))
        .toList();
  }

  /// GET jumlah per tab dari API (semua, belum=Perlu Aksi, sudah=Selesai). Proses belum ada di API.
  Future<void> _loadJumlah() async {
    try {
      const tabsParam = '["semua","belum","sudah"]';
      final url =
          '${ApiConstants.nusarekaSuratMasukDisposisiJumlahEndpoint}?tabs=${Uri.encodeComponent(tabsParam)}';
      final response = await ApiService.getNusareka(url);
      if (!mounted) return;
      final result = response['result'];
      if (result is! List) return;
      int? countSemua, countPerluAksi, countSelesai;
      for (final e in result) {
        if (e is! Map<String, dynamic>) continue;
        final tab = (e['tab'] ?? '').toString().toLowerCase();
        final total = e['total'];
        final n = total is int ? total : int.tryParse(total.toString());
        if (n == null) continue;
        if (tab == 'semua') countSemua = n;
        if (tab == 'belum') countPerluAksi = n;
        if (tab == 'sudah') countSelesai = n;
      }
      if (mounted) {
        setState(() {
          _countSemua = countSemua;
          _countPerluAksi = countPerluAksi;
          _countSelesai = countSelesai;
        });
      }
    } catch (_) {
      // Jumlah opsional; tetap pakai fallback dari list
    }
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

  /// Map tab key ke parameter API (sama seperti web eOffice).
  String? _tabToApiParam(String tabKey) {
    switch (tabKey) {
      case 'semua': return 'semua';
      case 'perlu_aksi': return 'belum';
      case 'selesai': return 'sudah';
      case 'proses': return 'proses';
      case 'prioritas': return 'prioritas';
      case 'belum_dibaca': return 'belum';
      default: return 'semua';
    }
  }

  Future<void> _load({bool isRefresh = false}) async {
    if (isRefresh) {
      setState(() {
        _page = 1;
        _hasMore = true;
        _items = [];
        _totalFromApi = null;
      });
      _loadJumlah();
    }
    setState(() {
      _isLoading = _items.isEmpty;
      _errorMessage = null;
    });
    try {
      final tabParam = _tabToApiParam(_selectedTab);
      final endpoint =
          '${ApiConstants.nusarekaSuratMasukDisposisiEndpoint}?page=$_page&limit=$_limit&tab=$tabParam';
      final response = await ApiService.getNusareka(endpoint);
      final list = _parseResponse(response);
      if (!mounted) return;
      setState(() {
        if (isRefresh) {
          _items = list;
        } else {
          _items.addAll(list);
        }
        _hasMore = list.isNotEmpty &&
            (list.length >= _limit ||
                (_totalFromApi != null && _items.length < _totalFromApi!));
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

  Color _statusColor(String? status) {
    if (status == null || status.isEmpty) return AppColors.info;
    final s = status.toLowerCase();
    if (s.contains('tidak ditemukan') || s.contains('ditolak')) return AppColors.error;
    if (s.contains('dilaksanakan') || s.contains('selesai')) return AppColors.success;
    if (s.contains('proses disposisi')) return AppColors.warning;
    if (s.contains('terverifikasi') || s.contains('dibaca') || s.contains('verifikasi')) return AppColors.info;
    if (s.contains('proses') || s.contains('disposisi')) return AppColors.warning;
    return AppColors.info;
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

  Widget _buildDisposisiCard(DisposisiListItem item) {
    final statusLabel = item.statusLabel;
    final statusColor = _statusColor(item.statusLabel);
    final noSurat = item.noSurat.trim().isEmpty ? '—' : item.noSurat;
    final tglSurat = item.tglSurat != null && item.tglSurat!.isNotEmpty
        ? _formatTglIndo(item.tglSurat)
        : '—';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.lg),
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
                      AppSizes.lg, AppSizes.lg, AppSizes.lg, AppSizes.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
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
                      if (item.hal.isNotEmpty && item.hal != '-') ...[
                        const SizedBox(height: 8),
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
                      const SizedBox(height: 16),
                      _buildCardRow(
                        Icons.calendar_today_rounded,
                        'Tgl. Surat: $tglSurat',
                      ),
                      if (item.asal.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _buildCardRow(
                          Icons.location_on_outlined,
                          'Asal: ${item.asal}',
                        ),
                      ],
                      if ((item.pendispoNama ?? '').isNotEmpty ||
                          (item.pendispoJabatan ?? '').isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _buildCardRow(
                          Icons.send_rounded,
                          'Disposisi dari ${item.pendispoNama ?? ''}${item.pendispoJabatan != null && item.pendispoJabatan!.isNotEmpty ? ' · ${item.pendispoJabatan}' : ''}',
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
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Disposisi',
              style: AppTextStyles.h3.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
            if ((_items.isNotEmpty && !_isLoading) || _countSemua != null || _countPerluAksi != null || _countSelesai != null)
              Text(
                _searchQuery.trim().isEmpty
                    ? (_selectedTab == 'semua' &&
                            _totalFromApi != null &&
                            _items.length < _totalFromApi!
                        ? '${_items.length} dari $_totalFromApi surat'
                        : '${_countForTab(_selectedTab)} surat')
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
                      'Memuat disposisi...',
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
                                Icons.assignment_outlined,
                                size: 64,
                                color: AppColors.textSecondary
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            const SizedBox(height: AppSizes.lg),
                            Text(
                              'Tidak ada disposisi',
                              style: AppTextStyles.h3.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: AppSizes.xs),
                            Text(
                              'Daftar disposisi akan muncul di sini',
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
                                AppSizes.sm),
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
                                  hintText: 'Pencarian / filter...',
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
                          SizedBox(
                            height: 52,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppSizes.md, vertical: AppSizes.xs),
                              children: _disposisiTabs.map((tab) {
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
                                      onTap: () {
                                        if (_selectedTab != key) {
                                          setState(() {
                                            _selectedTab = key;
                                            _load(isRefresh: true);
                                          });
                                        } else {
                                          setState(() => _selectedTab = key);
                                        }
                                      },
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
                                          color: isSelected ? null : Colors.white,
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
                                                    ? Colors.white
                                                        .withValues(alpha: 0.25)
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
                                              ? Icons.assignment_outlined
                                              : Icons.search_off_rounded,
                                          size: 64,
                                          color: AppColors.textSecondary
                                              .withValues(alpha: 0.6),
                                        ),
                                        const SizedBox(height: AppSizes.lg),
                                        Text(
                                          _searchQuery.trim().isEmpty
                                              ? (_selectedTab == 'semua'
                                                  ? 'Tidak ada disposisi'
                                                  : 'Tidak ada surat di tab ${_disposisiTabs.firstWhere((t) => t['key'] == _selectedTab)['label']}')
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
                                              ? 'Daftar disposisi akan muncul di sini'
                                              : 'Coba kata kunci lain (no surat, hal, asal, status)',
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
                                          (_hasMore && _searchQuery.trim().isEmpty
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
                                        final item = _sortedFilteredItems[index];
                                        return InkWell(
                                          onTap: () async {
                                            // POST tandai sudah dibaca saat klik card — skip bila status_aksi '1' (Mendisposisikan):
                                            // user akan Disposisikan, biarkan disposisi simpan set "Proses Disposisi".
                                            // Tandai dibaca di sini akan set "Dibaca" dan menimpa "Proses Disposisi" (bug).
                                            final smAlurId = item.smAlurId.trim();
                                            final needDisposisi = item.statusAksi?.trim() == '1';
                                            if (smAlurId.isNotEmpty && !needDisposisi) {
                                              try {
                                                final body = <String, dynamic>{'sm_alur_id': smAlurId};
                                                final sdId = item.sdId.trim();
                                                if (sdId.isNotEmpty) body['sd_id'] = sdId;
                                                await ApiService.postNusareka(
                                                  ApiConstants.nusarekaSuratMasukBacaEndpoint,
                                                  body,
                                                );
                                              } catch (_) {}
                                            }
                                            if (!mounted) return;
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    NusarekaSuratMasukDetailScreen(
                                                  smIdOrKodeUnik: item.id,
                                                  smIdForTimeline: item.smId
                                                      .trim()
                                                      .isNotEmpty
                                                      ? item.smId
                                                      : null,
                                                  fromDisposisiList: true,
                                                  disposisiSmAlurId: item.smAlurId.trim().isNotEmpty ? item.smAlurId : null,
                                                  disposisiSdId: item.sdId.trim().isNotEmpty ? item.sdId : null,
                                                  disposisiStatusAksi: item.statusAksi,
                                                ),
                                              ),
                                            ).then((_) {
                                              if (mounted) setState(() => _load(isRefresh: true));
                                            });
                                          },
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          child: _buildDisposisiCard(item),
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
