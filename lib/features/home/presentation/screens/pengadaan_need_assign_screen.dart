import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/pengadaan_need_assign_repository_impl.dart';
import '../../domain/entities/pengadaan_need_assign_item.dart';
import '../widgets/pengadaan_assign_pekerjaan_modal.dart';
import '../widgets/pengadaan_need_assign_pdf_viewer_modal.dart';

class PengadaanNeedAssignScreen extends StatefulWidget {
  const PengadaanNeedAssignScreen({super.key});

  @override
  State<PengadaanNeedAssignScreen> createState() => _PengadaanNeedAssignScreenState();
}

class _PengadaanNeedAssignScreenState extends State<PengadaanNeedAssignScreen> {
  final _searchController = TextEditingController();
  bool _isLoading = false;
  String? _error;
  List<PengadaanNeedAssignItem> _items = [];
  List<PengadaanNeedAssignItem> _filtered = [];

  @override
  void initState() {
    super.initState();
    _load();
    _searchController.addListener(_applySearch);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final repo = PengadaanNeedAssignRepositoryImpl();
      final data = await repo.getNeedAssignList();
      setState(() {
        _items = data;
        _filtered = data;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _applySearch() {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _filtered = [..._items]);
      return;
    }
    setState(() {
      _filtered = _items.where((x) {
        final anyItemMatch = x.items.any((it) => it.deskripsi.toLowerCase().contains(q));
        return x.id.toLowerCase().contains(q) ||
            (x.ppabDocumentNum ?? '').toLowerCase().contains(q) ||
            x.description.toLowerCase().contains(q) ||
            (x.makerName).toLowerCase().contains(q) ||
            (x.namaBagian ?? '').toLowerCase().contains(q) ||
            (x.puslit ?? '').toLowerCase().contains(q) ||
            anyItemMatch;
      }).toList();
    });
  }

  void _openPdf(PengadaanNeedAssignItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PengadaanNeedAssignPdfViewerModal(item: item),
    );
  }

  void _openAssignModal(PengadaanNeedAssignItem item) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => PengadaanAssignPekerjaanModal(
        item: item,
        onSuccess: () => _load(),
      ),
    );
  }

  String _fmtDate(DateTime? d) {
    if (d == null) return '-';
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final yyyy = d.year.toString();
    return '$dd/$mm/$yyyy';
  }

  String _fmtDateTime(DateTime? d) {
    if (d == null) return '-';
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final yyyy = d.year.toString();
    final hh = d.hour.toString().padLeft(2, '0');
    final mi = d.minute.toString().padLeft(2, '0');
    return '$dd/$mm/$yyyy $hh:$mi';
  }

  String _fmtCurrency(double v) {
    return v.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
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
          'Perlu Assign Pengadaan',
          style: AppTextStyles.h3.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: Column(
            children: [
              _buildHeader(),
              const SizedBox(height: AppSizes.md),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Cari (id / perihal / item / pembuat)...',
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
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
            ),
          ),
          const SizedBox(height: AppSizes.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total: ${_items.length} records',
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
              ),
              if (_isLoading)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              if (!_isLoading)
                IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh, size: 20),
                  tooltip: 'Refresh',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _items.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
              const SizedBox(height: AppSizes.sm),
              Text(_error!, style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
              const SizedBox(height: AppSizes.sm),
              ElevatedButton(onPressed: _load, child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );
    }
    if (_filtered.isEmpty) {
      return Center(
        child: Text('Tidak ada data', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary)),
      );
    }
    return ListView.builder(
      itemCount: _filtered.length,
      itemBuilder: (context, index) => _buildCard(_filtered[index], index: index),
    );
  }

  Widget _buildCard(PengadaanNeedAssignItem item, {required int index}) {
    final waktuTerima = _fmtDateTime(item.dispoTime ?? item.createdAt);
    final tglHps = _fmtDate(item.hpsDate);
    final dari = '${(item.puslit ?? '-').trim()} ${(item.namaBagian ?? '').trim()}'.trim();
    final pembuat = item.makerName.trim().isNotEmpty ? item.makerName.trim() : '-';
    final firstItem = item.items.isNotEmpty ? item.items.first.deskripsi : '-';
    final ppabTotal = item.total;
    final hpsTotal = item.total;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${index + 1}. ${item.ppabDocumentNum?.trim().isNotEmpty == true ? item.ppabDocumentNum!.trim() : 'ID #${item.id}'}',
                    style: AppTextStyles.bodyLarge.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () => _openPdf(item),
                  borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      border: Border.all(color: const Color(0xFFE53E3E).withOpacity(0.25)),
                      color: const Color(0xFFE53E3E).withOpacity(0.08),
                    ),
                    child: const Icon(Icons.picture_as_pdf, color: Color(0xFFE53E3E), size: 18),
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                InkWell(
                  onTap: () => _openAssignModal(item),
                  borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      border: Border.all(color: AppColors.primaryBlue.withOpacity(0.25)),
                      color: AppColors.primaryBlue.withOpacity(0.08),
                    ),
                    child: const Icon(Icons.assignment_ind, color: AppColors.primaryBlue, size: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),

            Row(
              children: [
                Expanded(
                  child: _kv('WKT Terima', waktuTerima),
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: _kv('Tgl HPS', tglHps),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),
            _kv('Dari', dari.isNotEmpty ? dari : '-'),
            const SizedBox(height: 4),
            Text('Pembuat: $pembuat', style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSizes.sm),
            Text(item.description, style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary)),
            const SizedBox(height: 6),
            Text(firstItem, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSizes.sm),
            Row(
              children: [
                Expanded(child: _kv('PPAB', 'Rp ${_fmtCurrency(ppabTotal)}')),
                const SizedBox(width: AppSizes.sm),
                Expanded(child: _kv('HPS', 'Rp ${_fmtCurrency(hpsTotal)}')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.sm),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(
            v.isNotEmpty ? v : '-',
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}


