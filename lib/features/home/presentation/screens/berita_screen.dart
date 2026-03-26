import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/services/api_service.dart';
import '../models/berita_model.dart';
import 'berita_detail_screen.dart';

/// Tab Berita: daftar berita dari API GET /api/berita.
/// UI mengacu referensi: featured card di atas, lalu list kartu (thumbnail, judul, penulis, tanggal).
class BeritaScreen extends StatefulWidget {
  const BeritaScreen({super.key});

  @override
  State<BeritaScreen> createState() => _BeritaScreenState();
}

class _BeritaScreenState extends State<BeritaScreen> {
  final List<BeritaItem> _items = [];
  int _page = 1;
  static const int _limit = 10;
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _loading) return;
    if (_items.length >= _total) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _load({bool isRefresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (isRefresh) {
        _page = 1;
        _items.clear();
      }
    });
    try {
      final endpoint =
          '${ApiConstants.nusarekaBeritaEndpoint}?page=1&limit=$_limit';
      final response = await ApiService.getNusareka(endpoint);
      final result = response['result'];
      if (result is! Map<String, dynamic>) throw Exception('Format response tidak valid');
      final data = result['data'];
      final list = data is List
          ? (data)
              .map((e) => e is Map<String, dynamic> ? BeritaItem.fromJson(e) : null)
              .whereType<BeritaItem>()
              .toList()
          : <BeritaItem>[];
      final total = result['total'] is int
          ? result['total'] as int
          : int.tryParse(result['total']?.toString() ?? '0') ?? 0;
      if (!mounted) return;
      setState(() {
        _items.clear();
        _items.addAll(list);
        _total = total;
        _page = 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _items.length >= _total) return;
    final nextPage = _page + 1;
    setState(() => _loadingMore = true);
    try {
      final endpoint =
          '${ApiConstants.nusarekaBeritaEndpoint}?page=$nextPage&limit=$_limit';
      final response = await ApiService.getNusareka(endpoint);
      final result = response['result'];
      if (result is! Map<String, dynamic>) throw Exception('Format response tidak valid');
      final data = result['data'];
      final list = data is List
          ? (data)
              .map((e) => e is Map<String, dynamic> ? BeritaItem.fromJson(e) : null)
              .whereType<BeritaItem>()
              .toList()
          : <BeritaItem>[];
      if (!mounted) return;
      setState(() {
        _items.addAll(list);
        _page = nextPage;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  String _formatDate(String? tgl) {
    if (tgl == null || tgl.isEmpty) return '';
    final d = DateTime.tryParse(tgl);
    if (d == null) return tgl;
    const bulan = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${d.day} ${bulan[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.backgroundLight,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.gradientBlue, AppColors.navyBlue],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Row(
                    children: [
                      Text(
                        'Berita',
                        style: AppTextStyles.h3.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading && _items.isEmpty
                  ? _buildLoading()
                  : _error != null && _items.isEmpty
                      ? _buildError()
                      : _items.isEmpty
                          ? _buildEmpty()
                          : _buildContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.gradientBlue,
            ),
          ),
          const SizedBox(height: AppSizes.md),
          Text(
            'Memuat berita...',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded, size: 56, color: AppColors.error.withValues(alpha: 0.8)),
            const SizedBox(height: AppSizes.md),
            Text(
              _error ?? 'Gagal memuat berita',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary),
            ),
            const SizedBox(height: AppSizes.lg),
            FilledButton.icon(
              onPressed: () => _load(isRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('Coba lagi'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gradientBlue,
                foregroundColor: Colors.white,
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
          Icon(
            Icons.article_outlined,
            size: 72,
            color: AppColors.textSecondary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: AppSizes.md),
          Text(
            'Belum ada berita',
            style: AppTextStyles.bodyLarge.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSizes.xs),
          Text(
            'Berita terbaru akan tampil di sini',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    return RefreshIndicator(
      onRefresh: () => _load(isRefresh: true),
      color: AppColors.gradientBlue,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gradientBlue),
                ),
              ),
            );
          }
          final item = _items[index];
          final isFirst = index == 0;
          return isFirst ? _buildFeaturedCard(item) : _buildListCard(item);
        },
      ),
    );
  }

  Widget _buildFeaturedCard(BeritaItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        child: InkWell(
          onTap: () => _openDetail(item),
          borderRadius: BorderRadius.circular(16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (item.imageUrl.isNotEmpty)
                  Stack(
                    children: [
                      Image.network(
                        item.imageUrl,
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          height: 200,
                          color: AppColors.backgroundLight,
                          child: const Icon(Icons.image_not_supported_rounded, size: 48, color: AppColors.textSecondary),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.gradientBlue.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Terbaru',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.judulBerita,
                        style: AppTextStyles.bodyLarge.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (item.nama != null && item.nama!.isNotEmpty) ...[
                            Icon(Icons.person_outline_rounded, size: 16, color: AppColors.textSecondary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.nama!,
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          const SizedBox(width: 12),
                          Text(
                            _formatDate(item.tglBerita),
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildListCard(BeritaItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.06),
        child: InkWell(
          onTap: () => _openDetail(item),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.imageUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      item.imageUrl,
                      width: 96,
                      height: 88,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 96,
                        height: 88,
                        color: AppColors.backgroundLight,
                        child: const Icon(Icons.image_not_supported_rounded, color: AppColors.textSecondary),
                      ),
                    ),
                  ),
                if (item.imageUrl.isNotEmpty) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.judulBerita,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (item.nama != null && item.nama!.isNotEmpty)
                            Text(
                              item.nama!,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          const SizedBox(width: 8),
                          Text(
                            _formatDate(item.tglBerita),
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openDetail(BeritaItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => BeritaDetailScreen(item: item),
      ),
    );
  }
}
