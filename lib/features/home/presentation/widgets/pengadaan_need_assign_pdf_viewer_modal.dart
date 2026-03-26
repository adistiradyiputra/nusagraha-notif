import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../domain/entities/pengadaan_need_assign_item.dart';
import '../../domain/entities/ppab_detail_item.dart';
import 'dakung_pdf_viewer.dart';
import 'hps_pdf_viewer.dart';
import 'ppab_pdf_viewer.dart';
import 'pr_pdf_viewer.dart';

class PengadaanNeedAssignPdfViewerModal extends StatefulWidget {
  final PengadaanNeedAssignItem item;

  const PengadaanNeedAssignPdfViewerModal({
    super.key,
    required this.item,
  });

  @override
  State<PengadaanNeedAssignPdfViewerModal> createState() => _PengadaanNeedAssignPdfViewerModalState();
}

class _PengadaanNeedAssignPdfViewerModalState extends State<PengadaanNeedAssignPdfViewerModal>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  bool _loadingPpab = false;
  String? _ppabError;
  PpabDetailItem? _ppabDetail;

  @override
  void initState() {
    super.initState();
    // Order like web: HPS, PPAB, Dokumen Pendukung, PR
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
    final title = (widget.item.ppabDocumentNum ?? '').trim().isNotEmpty
        ? widget.item.ppabDocumentNum!.trim()
        : 'Perlu Assign #${widget.item.id}';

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

              Material(
                color: Colors.white,
                child: SizedBox(
                  height: 72,
                  child: TabBar(
                    controller: _tabController,
                    indicatorColor: AppColors.primaryBlue,
                    labelColor: AppColors.primaryBlue,
                    unselectedLabelColor: Colors.grey,
                    labelStyle: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold, fontSize: 12),
                    tabs: const [
                      Tab(text: 'HPS'),
                      Tab(text: 'PPAB'),
                      Tab(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Dokumen', style: TextStyle(fontSize: 11, height: 1.05)),
                            Text('Pendukung', style: TextStyle(fontSize: 11, height: 1.05)),
                          ],
                        ),
                      ),
                      Tab(text: 'PR'),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildHpsTab(),
                    _buildPpabTab(),
                    _buildDakungTab(),
                    _buildPrTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHpsTab() {
    return HpsPdfViewer(
      hpsFileBase64: widget.item.fileHpsBase64,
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
              ElevatedButton(onPressed: _loadPpabDetail, child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );
    }
    return const Center(child: Text('Dokumen PPAB belum tersedia'));
  }

  Widget _buildPpabTab() {
    if (_ppabDetail == null) return _buildLoadingOrErrorPpab();
    return PpabPdfViewer(
      ppabFileBase64: _ppabDetail!.document.file,
      itemId: widget.item.id,
    );
  }

  Widget _buildPrTab() {
    // Prefer PR base64 from endpoint, fallback to PPAB detail if needed.
    final pr = (widget.item.filePrBase64 ?? '').trim();
    if (pr.isNotEmpty) {
      return PrPdfViewer(prFileBase64: pr, itemId: widget.item.id);
    }
    if (_ppabDetail == null) return _buildLoadingOrErrorPpab();
    return PrPdfViewer(prFileBase64: _ppabDetail!.document.filePr, itemId: widget.item.id);
  }
}


