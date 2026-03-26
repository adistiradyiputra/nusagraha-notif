import 'dart:convert';

import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/hps_approval_history_repository_impl.dart';
import '../../domain/entities/hps_approval_history_item.dart';
import '../models/approval_history_models.dart';
import '../widgets/approval_authorities_widget.dart';
import '../widgets/approval_status_widgets.dart';
import '../widgets/pengadaan_assign_pdf_viewer_modal.dart';

class PengadaanAssignHistoryScreen extends StatefulWidget {
  const PengadaanAssignHistoryScreen({super.key});

  @override
  State<PengadaanAssignHistoryScreen> createState() => _PengadaanAssignHistoryScreenState();
}

class _PengadaanAssignHistoryScreenState extends State<PengadaanAssignHistoryScreen> {
  final _searchController = TextEditingController();
  final Map<String, bool> _expanded = {};

  bool _isLoading = false;
  String? _error;
  List<HpsApprovalHistoryItem> _items = [];
  List<HpsApprovalHistoryItem> _filtered = [];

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
      final repo = HpsApprovalHistoryRepositoryImpl();
      final data = await repo.getApprovalHistoryList();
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
        final number = (x.documentNum ?? '').toLowerCase();
        final id = x.id.toLowerCase();
        final anyItemMatch = x.items.any((it) => it.deskripsi.toLowerCase().contains(q));
        return number.contains(q) ||
            id.contains(q) ||
            x.description.toLowerCase().contains(q) ||
            x.makerName.toLowerCase().contains(q) ||
            (x.currentAuthorization ?? '').toLowerCase().contains(q) ||
            anyItemMatch;
      }).toList();
    });
  }

  void _openDocs(HpsApprovalHistoryItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PengadaanAssignPdfViewerModal(item: item),
    );
  }

  ApprovalStatus _mapStatus(String status) {
    switch (status) {
      case '2':
        return ApprovalStatus.approved;
      case '0':
        return ApprovalStatus.rejected;
      case '1':
        return ApprovalStatus.inProgress;
      default:
        return ApprovalStatus.inProgress;
    }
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

  List<ApprovalAuthority> _workflowToAuthorities(HpsApprovalHistoryItem item) {
    final workflowJson = item.workflow.trim();
    if (workflowJson.isEmpty) return const [];

    // If item already finished (approved), mark all steps as completed so we don't show "pending/hourglass" anymore.
    final isFinalApproved = item.status.trim() == '2';

    String normalizeSign(String sign) {
      final s = sign.toLowerCase().trim();
      if (s == 'ttd' || s == 'tandatangan') return 'tandatangan';
      if (s == 'paraf') return 'paraf';
      return s;
    }

    final wfList = json.decode(workflowJson) as List<dynamic>;
    final sorted = [...wfList];
    sorted.sort((a, b) {
      final am = a as Map<String, dynamic>;
      final bm = b as Map<String, dynamic>;
      final au = am['urutan'];
      final bu = bm['urutan'];
      final aInt = au is int ? au : int.tryParse(au?.toString() ?? '') ?? 0;
      final bInt = bu is int ? bu : int.tryParse(bu?.toString() ?? '') ?? 0;
      return aInt.compareTo(bInt);
    });

    int? currentUrutan;
    final curAuth = (item.currentAuthorization ?? '').trim();
    final curSign = normalizeSign((item.currentAuthorizationSign ?? '').trim());
    if (curAuth.isNotEmpty) {
      for (final step in sorted) {
        final wf = step as Map<String, dynamic>;
        final auth = (wf['hps_authorization']?.toString() ?? '').trim();
        final sign = normalizeSign((wf['hps_authorization_sign']?.toString() ?? '').trim());
        if (auth == curAuth && sign == curSign) {
          final u = wf['urutan'];
          currentUrutan = u is int ? u : int.tryParse(u?.toString() ?? '');
          break;
        }
      }
    }

    String formatRole(Map<String, dynamic> wf) {
      final auth = (wf['hps_authorization']?.toString() ?? '').trim();
      final sign = (wf['hps_authorization_sign']?.toString() ?? '').trim();
      if (auth.isEmpty || auth == 'null') return '-';
      if (sign.isEmpty || sign == 'null') return auth;
      return '$sign $auth';
    }

    final curStatus = (item.currentStatus ?? '').trim();

    return sorted.map((step) {
      final wf = step as Map<String, dynamic>;
      final u = wf['urutan'];
      final uInt = u is int ? u : int.tryParse(u?.toString() ?? '') ?? 0;

      final isCompleted = isFinalApproved ? true : (currentUrutan != null ? uInt < currentUrutan : false);
      final isRejected = (curStatus == '0') && (currentUrutan != null) && (uInt == currentUrutan);

      return ApprovalAuthority(
        role: formatRole(wf),
        name: (wf['nama']?.toString() ?? '').trim(),
        isCompleted: isCompleted,
        isRejected: isRejected,
      );
    }).toList();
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
          'Riwayat Assign Pengadaan',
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
              hintText: 'Cari (nomor / pembuat / perihal)...',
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
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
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
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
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
              ElevatedButton(onPressed: _load, child: const Text('Coba Lagi')),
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

    return ListView.builder(
      itemCount: _filtered.length,
      itemBuilder: (context, index) {
        final item = _filtered[index];
        return _buildCard(item, index: index);
      },
    );
  }

  Widget _buildCard(HpsApprovalHistoryItem item, {required int index}) {
    final title = (item.documentNum ?? '').trim().isNotEmpty ? item.documentNum!.trim() : 'HPS #${item.id}';
    final status = _mapStatus(item.status);
    final firstItem = item.items.isNotEmpty ? item.items.first : null;
    final itemLine = (firstItem?.deskripsi ?? '').trim().isNotEmpty ? firstItem!.deskripsi : '-';
    final authorities = _workflowToAuthorities(item);

    final waktuTerima = _fmtDateTime(item.createdAt ?? item.dispoTime ?? item.hpsDate);
    final showAction = item.status.trim() == '2' || item.status.trim() == '0';
    final waktuAksi = showAction ? _fmtDateTime(item.updatedAt) : '-';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: Colors.grey.shade200, width: 1),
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
                    '${index + 1}. $title',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ApprovalStatusWidgets.buildStatusChip(status),
              ],
            ),
            const SizedBox(height: AppSizes.xs),
            Row(
              children: [
                Text(
                  'Waktu Terima: $waktuTerima',
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Waktu Aksi: $waktuAksi',
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Pembuat: ${item.makerName.isNotEmpty ? item.makerName : '-'}',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 6),
            Text(
              item.description.isNotEmpty ? item.description : '-',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSizes.sm),
            Container(
              padding: const EdgeInsets.all(AppSizes.sm),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.list_alt, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: AppSizes.xs),
                  Expanded(
                    child: Text(
                      itemLine,
                      style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSizes.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Rp ${_fmtCurrency(item.total)}',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _openDocs(item),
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
              ],
            ),
            const SizedBox(height: AppSizes.md),
            if (authorities.isNotEmpty) _buildAuthorities(item, authorities),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorities(HpsApprovalHistoryItem item, List<ApprovalAuthority> authorities) {
    final expanded = _expanded[item.id] == true;
    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _expanded[item.id] = !expanded),
          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: AppSizes.sm),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.05),
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.18)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Kewenangan',
                    style: AppTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Icon(expanded ? Icons.expand_less : Icons.expand_more, color: AppColors.primaryBlue, size: 20),
              ],
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: AppSizes.sm),
          Container(
            padding: const EdgeInsets.all(AppSizes.sm),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ApprovalAuthoritiesWidget(authorities: authorities),
          ),
        ],
      ],
    );
  }
}


