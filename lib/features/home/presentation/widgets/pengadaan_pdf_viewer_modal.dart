import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../domain/entities/ppab_detail_item.dart';
import '../../domain/entities/pengadaan_monitoring_page.dart';
import 'dakung_pdf_viewer.dart';
import 'ppab_pdf_viewer.dart';
import 'pr_pdf_viewer.dart';

class PengadaanPdfViewerModal extends StatefulWidget {
  final PengadaanMonitoringItem item;

  const PengadaanPdfViewerModal({
    super.key,
    required this.item,
  });

  @override
  State<PengadaanPdfViewerModal> createState() => _PengadaanPdfViewerModalState();
}

class _PengadaanPdfViewerModalState extends State<PengadaanPdfViewerModal> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  bool _loadingPpab = false;
  String? _ppabError;
  PpabDetailItem? _ppabDetail;
  bool _infoExpanded = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadPpabDetail();
  }

  Future<void> _loadPpabDetail() async {
    if (widget.item.ppabId.trim().isEmpty) return;
    setState(() {
      _loadingPpab = true;
      _ppabError = null;
    });
    try {
      final repo = PpabApprovalRepositoryImpl();
      final detail = await repo.getPpabDetail(widget.item.ppabId);
      setState(() {
        _ppabDetail = detail;
        _loadingPpab = false;
      });
    } catch (e) {
      setState(() {
        _ppabError = e.toString().replaceAll('Exception: ', '');
        _loadingPpab = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.9,
          decoration: BoxDecoration(
            color: Colors.white,
          ),
          child: Column(
            children: [
              // Header (modern)
              Container(
                decoration: BoxDecoration(
                  color: AppColors.navyBlue,
                  border: Border(bottom: BorderSide(color: Colors.black.withOpacity(0.08))),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(AppSizes.md, AppSizes.sm, AppSizes.sm, AppSizes.sm),
                    child: Column(
                      children: [
                        Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        const SizedBox(height: AppSizes.sm),
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.picture_as_pdf, color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: AppSizes.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.item.documentNum.isNotEmpty ? widget.item.documentNum : 'Dokumen Pengadaan',
                                    style: AppTextStyles.bodyLarge.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.item.description.isNotEmpty ? widget.item.description : '-',
                                    style: AppTextStyles.bodySmall.copyWith(color: Colors.white.withOpacity(0.85)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSizes.sm),
                            _StatusPill(text: widget.item.status),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close, color: Colors.white),
                              tooltip: 'Tutup',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Tabs (match web: PR, HPS, PPAB, Dokumen Pendukung, Dokumen Pengadaan)
              Material(
                color: Colors.white,
                child: SizedBox(
                  height: 80, // avoid bottom overflow for multi-line dakung labels (device font scale)
                  child: TabBar(
                    controller: _tabController,
                    indicatorColor: AppColors.primaryBlue,
                    labelColor: AppColors.primaryBlue,
                    unselectedLabelColor: Colors.grey,
                    labelStyle: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold, fontSize: 12),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                    tabs: const [
                      Tab(text: 'PR'),
                      Tab(text: 'HPS'),
                      Tab(text: 'PPAB'),
                      Tab(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text('Dokumen', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.05)),
                            Text('Pendukung', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.05)),
                          ],
                        ),
                      ),
                      Tab(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text('Dokumen', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.05)),
                            Text('Pengadaan', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.05)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Content
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildPrTab(),
                    _buildHpsTab(),
                    _buildPpabTab(),
                    DakungPdfViewer(
                      dakungName: widget.item.dakung,
                      itemId: widget.item.id,
                      emptyText: 'Dokumen pendukung belum tersedia',
                    ),
                    DakungPdfViewer(
                      dakungName: widget.item.document,
                      itemId: widget.item.id,
                      emptyText: 'Dokumen pengadaan belum tersedia',
                    ),
                  ],
                ),
              ),

              // Info section (modern, collapsible)
              _buildInfoSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingOrError() {
    if (_loadingPpab) return const Center(child: CircularProgressIndicator());
    if (_ppabError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
              const SizedBox(height: AppSizes.sm),
              Text(
                _ppabError!,
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.sm),
              ElevatedButton(
                onPressed: _loadPpabDetail,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildPrTab() {
    if (_ppabDetail == null) return _buildLoadingOrError();
    return PrPdfViewer(
      prFileBase64: _ppabDetail!.document.filePr,
      itemId: widget.item.id,
    );
  }

  Widget _buildPpabTab() {
    if (_ppabDetail == null) return _buildLoadingOrError();
    return PpabPdfViewer(
      ppabFileBase64: _ppabDetail!.document.file,
      itemId: widget.item.id,
    );
  }

  Widget _buildHpsTab() {
    // HPS document on monitoring response is a file name (not base64).
    return DakungPdfViewer(
      dakungName: widget.item.hpsDocument,
      itemId: widget.item.id,
      emptyText: 'Dokumen HPS belum tersedia',
    );
  }

  Widget _buildInfoSection() {
    String fmtDate(DateTime? d) {
      if (d == null) return '-';
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    }

    String fmtCurrency(double v) {
      return v.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
    }

    final item = widget.item;
    final totalText = 'Rp ${fmtCurrency(item.total)}';
    final totalTaxText = 'Rp ${fmtCurrency(item.totalTax)}';

    final maxDetailHeight = MediaQuery.of(context).size.height * 0.28;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSizes.md, AppSizes.sm, AppSizes.md, AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Informasi Pengadaan',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () async {
                    final text = item.documentNum.trim();
                    if (text.isEmpty) return;
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('No. dokumen disalin'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  icon: Icon(Icons.copy, size: 18, color: Colors.grey.shade700),
                  tooltip: 'Salin No. Dokumen',
                ),
                const SizedBox(width: 2),
                FilledButton.tonalIcon(
                  onPressed: () => setState(() => _infoExpanded = !_infoExpanded),
                  icon: Icon(_infoExpanded ? Icons.expand_less : Icons.expand_more, size: 18),
                  label: Text(_infoExpanded ? 'Ringkas' : 'Detail'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    textStyle: AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),

            // Summary cards (always visible)
            Row(
              children: [
                Expanded(
                  child: _InfoMetricCard(
                    label: 'Total',
                    value: totalText,
                    icon: Icons.payments_outlined,
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: _InfoMetricCard(
                    label: 'Tanggal',
                    value: fmtDate(item.pengadaanDate),
                    icon: Icons.event_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoChip(label: 'Metode', value: item.metode),
                _InfoChip(label: 'Unit', value: item.unitName),
              ],
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: !_infoExpanded
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: AppSizes.md),
                      child: Card(
                        elevation: 0,
                        color: Colors.grey.shade50,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSizes.md),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: maxDetailHeight),
                            child: SingleChildScrollView(
                              child: Column(
                                children: [
                                  _infoRow('No. Dokumen', item.documentNum),
                                  _infoRow('Deskripsi', item.description),
                                  _infoRow('Department', item.departmentName.isNotEmpty ? item.departmentName : item.department),
                                  _infoRow('Metode', item.metode),
                                  _infoRow('Total', totalText),
                                  _infoRow('Pajak', '${item.tax.toStringAsFixed(0)}%'),
                                  _infoRow('Total + Pajak', totalTaxText),
                                  if (item.nomorPpab.trim().isNotEmpty) _infoRow('No. PPAB', item.nomorPpab),
                                  if (item.ppabId.trim().isNotEmpty) _infoRow('PPAB ID', item.ppabId),
                                  if ((item.hpsDocument ?? '').trim().isNotEmpty) _infoRow('Dok. HPS', item.hpsDocument ?? ''),
                                  if (item.hpsDate != null) _infoRow('Tanggal HPS', fmtDate(item.hpsDate)),
                                  _infoRow('Status', item.status),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value.isNotEmpty ? value : '-',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String text;
  const _StatusPill({required this.text});

  Color _colorFor(String s) {
    final v = s.toLowerCase();
    if (v.contains('reject') || v.contains('tolak')) return const Color(0xFFE11D48);
    if (v.contains('approve') || v.contains('setuju') || v.contains('selesai') || v.contains('complete')) {
      return const Color(0xFF16A34A);
    }
    if (v.contains('proses') || v.contains('progress') || v.contains('review') || v.contains('verif')) {
      return const Color(0xFFF59E0B);
    }
    return const Color(0xFF64748B);
  }

  @override
  Widget build(BuildContext context) {
    final label = text.trim().isEmpty ? 'Status' : text.trim();
    final c = _colorFor(label);

    return Container(
      constraints: const BoxConstraints(maxWidth: 120),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      ),
      child: Text(
        label,
        style: AppTextStyles.bodySmall.copyWith(
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _InfoMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _InfoMetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.primaryBlue, size: 20),
          ),
          const SizedBox(width: AppSizes.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Text(
                  value.isNotEmpty ? value : '-',
                  style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label;
  final String value;
  const _InfoChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final v = value.trim().isEmpty ? '-' : value.trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
          Text(v, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}


