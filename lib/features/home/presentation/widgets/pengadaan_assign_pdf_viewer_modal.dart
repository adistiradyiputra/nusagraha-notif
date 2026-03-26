import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../domain/entities/hps_approval_history_item.dart';
import '../../domain/entities/ppab_detail_item.dart';
import 'dakung_pdf_viewer.dart';
import 'hps_pdf_viewer.dart';
import 'ppab_pdf_viewer.dart';
import 'pr_pdf_viewer.dart';

class PengadaanAssignPdfViewerModal extends StatefulWidget {
  final HpsApprovalHistoryItem item;

  const PengadaanAssignPdfViewerModal({
    super.key,
    required this.item,
  });

  @override
  State<PengadaanAssignPdfViewerModal> createState() => _PengadaanAssignPdfViewerModalState();
}

class _PengadaanAssignPdfViewerModalState extends State<PengadaanAssignPdfViewerModal>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  bool _loadingPpab = false;
  String? _ppabError;
  PpabDetailItem? _ppabDetail;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadPpabDetail();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadPpabDetail() async {
    final ppabId = (widget.item.ppabId ?? '').trim();
    if (ppabId.isEmpty) return;
    setState(() {
      _loadingPpab = true;
      _ppabError = null;
    });
    try {
      final repo = PpabApprovalRepositoryImpl();
      final detail = await repo.getPpabDetail(ppabId);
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
  Widget build(BuildContext context) {
    final title = (widget.item.documentNum ?? '').trim().isNotEmpty
        ? widget.item.documentNum!.trim()
        : 'Assign #${widget.item.id}';

    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.92,
          color: Colors.white,
          child: Column(
            children: [
              // Header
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
                                    title,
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

              // Tabs
              Material(
                color: Colors.white,
                child: SizedBox(
                  height: 80,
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
                    ],
                  ),
                ),
              ),

              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildPrTab(),
                    _buildHpsTab(),
                    _buildPpabTab(),
                    _buildDakungTab(),
                  ],
                ),
              ),

              _buildInfoFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingOrErrorPpab() {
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
    return const Center(child: Text('Dokumen PR/PPAB belum tersedia'));
  }

  Widget _buildPrTab() {
    if (_ppabDetail == null) return _buildLoadingOrErrorPpab();
    return PrPdfViewer(
      prFileBase64: _ppabDetail!.document.filePr,
      itemId: widget.item.id,
    );
  }

  Widget _buildPpabTab() {
    if (_ppabDetail == null) return _buildLoadingOrErrorPpab();
    return PpabPdfViewer(
      ppabFileBase64: _ppabDetail!.document.file,
      itemId: widget.item.id,
    );
  }

  Widget _buildHpsTab() {
    return HpsPdfViewer(
      hpsFileBase64: widget.item.file,
      itemId: widget.item.id,
    );
  }

  Widget _buildDakungTab() {
    return DakungPdfViewer(
      dakungName: widget.item.dakung,
      itemId: widget.item.id,
      emptyText: 'Dokumen pendukung belum tersedia',
    );
  }

  Widget _buildInfoFooter() {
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
    final maker = item.makerName.trim().isNotEmpty ? item.makerName.trim() : '-';
    final ppabMaker = (item.ppabMakerName ?? '').trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Informasi',
            style: AppTextStyles.bodyLarge.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSizes.sm),
          _infoRow('Pembuat', maker),
          if (ppabMaker.isNotEmpty) _infoRow('Pembuat PPAB', ppabMaker),
          if ((item.metode ?? '').trim().isNotEmpty) _infoRow('Metode', item.metode!.trim()),
          _infoRow('Tanggal', fmtDate(item.dispoTime ?? item.hpsDate)),
          _infoRow('Total', 'Rp ${fmtCurrency(item.total)}'),
          if ((item.currentAuthorization ?? '').trim().isNotEmpty)
            _infoRow('Posisi', item.currentAuthorization!.trim()),
        ],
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
            width: 110,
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


