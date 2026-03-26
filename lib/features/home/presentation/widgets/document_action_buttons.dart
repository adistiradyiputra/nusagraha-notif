import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../models/approval_history_models.dart';
import 'pdf_viewer_modal.dart';
import 'approval_widget.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../domain/usecases/get_spp_detail_usecase.dart';
import '../../domain/entities/spp_detail_item.dart';
import '../utils/spp_workflow_dispo_to_timeline_mapper.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../domain/entities/ppab_detail_item.dart';
import '../../data/repositories/hps_detail_repository_impl.dart';
import '../../domain/entities/hps_detail_item.dart';
import '../utils/hps_workflow_dispo_to_timeline_mapper.dart';
import '../utils/ppab_workflow_dispo_to_timeline_mapper.dart';

class DocumentActionButtons extends StatelessWidget {
  final ApprovalHistoryItem item;
  final String? serviceType;
  final bool isMySubmission;
  final VoidCallback? onPrGenerated; // Callback to refresh list after PR is generated
  /// Dipanggil saat modal Timeline/PDF ditutup (mis. untuk refresh list agar status Ditolak tampil)
  final VoidCallback? onTimelineOrPdfClosed;

  const DocumentActionButtons({
    super.key,
    required this.item,
    this.serviceType,
    this.isMySubmission = false,
    this.onPrGenerated,
    this.onTimelineOrPdfClosed,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildPdfButton(context),
        const SizedBox(width: AppSizes.xs),
        _buildTimelineButton(context),
        // Generate PR button removed from listing - only available in detail view (PrPdfViewer)
      ],
    );
  }

  Widget _buildPdfButton(BuildContext context) {
    return GestureDetector(
      onTap: () => _showPdfViewer(context),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.sm,
          vertical: AppSizes.xs,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFE53E3E), Color(0xFFC53030)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE53E3E).withOpacity(0.3),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.picture_as_pdf,
              color: Colors.white,
              size: 16,
            ),
            const SizedBox(width: 4),
            Text(
              'PDF',
              style: AppTextStyles.bodySmall.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineButton(BuildContext context) {
    return GestureDetector(
      onTap: () => _showTimeline(context),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.sm,
          vertical: AppSizes.xs,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withOpacity(0.3),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.timeline,
              color: Colors.white,
              size: 16,
            ),
            const SizedBox(width: 4),
            Text(
              'Timeline',
              style: AppTextStyles.bodySmall.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }


  void _showPdfViewer(BuildContext context) {
    // For HPS history, keep the same buttons UI but open the same "Persetujuan" screen (read-only)
    // so documents/timeline match Perlu Approval HPS (5 tabs, workflow+detail based).
    if (serviceType == 'hps') {
      _openHpsDetail(context, initialTabIndex: 1);
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => PdfViewerModal(
        item: item,
        serviceType: serviceType,
        isMySubmission: isMySubmission,
        onPrGenerated: onPrGenerated,
      ),
    ).then((_) => onTimelineOrPdfClosed?.call());
  }

  void _showTimeline(BuildContext context) {
    if (serviceType == 'hps') {
      _openHpsDetail(context, initialTabIndex: 2);
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildTimelineModal(),
    ).then((_) => onTimelineOrPdfClosed?.call());
  }

  void _openHpsDetail(BuildContext context, {required int initialTabIndex}) {
    // Reconstruct minimal ApprovalItem; ApprovalWidget will fetch detail HPS by id (difine-hps-detail)
    // and load documents/timeline from there.
    String creator = '';
    final desc = item.description;
    final match = RegExp(r'Pembuat:\\s*([^\\n]+)').firstMatch(desc);
    if (match != null && match.groupCount >= 1) {
      creator = (match.group(1) ?? '').trim();
    }

    String statusText;
    switch (item.status) {
      case ApprovalStatus.approved:
        statusText = 'approved';
        break;
      case ApprovalStatus.rejected:
        statusText = 'rejected';
        break;
      case ApprovalStatus.pending:
        statusText = 'pending';
        break;
      case ApprovalStatus.inProgress:
        statusText = 'in_progress';
        break;
    }

    final date = item.approvalTime;
    final dateStr =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    final approvalItem = ApprovalItem(
      id: item.id,
      title: item.number,
      description: desc,
      creator: creator.isNotEmpty ? creator : '-',
      date: dateStr,
      amount: item.total,
      status: statusText,
      timeline: const <ApprovalStep>[],
      document: null,
      serviceType: 'hps',
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ApprovalWidget(
          approvalItem: approvalItem,
          onApprovalAction: null,
          showActionButtons: false,
          initialTabIndex: initialTabIndex,
          initialDocumentsTabIndex: 0,
        ),
      ),
    );
  }

  String _getTimelineTitle() {
    // For voucher, show "Kewenangan", for others show "Timeline Approval"
    if (serviceType == 'voucher') {
      return 'Kewenangan';
    }
    return 'Timeline Approval';
  }

  Widget _buildTimelineModal() {
    // For PR & PPAB (baik "Permohonan Saya" maupun "Riwayat Approval"), show tabs
    // Check both 'pr' and 'ppab' service types
    final isPrOrPpab = serviceType == 'pr' || serviceType == 'ppab';
    final showTabs = isPrOrPpab; // Show tabs for all PR & PPAB, not just "Permohonan Saya"
    
    // Debug print
    print('Timeline Modal Debug:');
    print('  - isMySubmission: $isMySubmission');
    print('  - serviceType: $serviceType');
    print('  - isPrOrPpab: $isPrOrPpab');
    print('  - showTabs: $showTabs');
    
    return Builder(
      builder: (context) {
        if (showTabs) {
          return DefaultTabController(
            length: 3,
            initialIndex: 0,
            child: Container(
              height: MediaQuery.of(context).size.height * 0.8,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
              ),
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.all(AppSizes.md),
                    decoration: BoxDecoration(
                      color: AppColors.navyBlue,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.timeline,
                              color: Colors.white,
                              size: 24,
                            ),
                            const SizedBox(width: AppSizes.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getTimelineTitle(),
                                    style: AppTextStyles.h3.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  // Total Aging Realisasi Card
                                  FutureBuilder<int>(
                                    future: _calculateTotalAgingRealisasi(),
                                    builder: (context, snapshot) {
                                      if (snapshot.connectionState == ConnectionState.waiting) {
                                        return const SizedBox.shrink();
                                      }
                                      final totalAging = snapshot.data ?? 0;
                                      final color = totalAging > 7 ? Colors.red.shade300 : Colors.orange.shade300;
                                      
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSizes.sm,
                                            vertical: AppSizes.xs,
                                          ),
                                          decoration: BoxDecoration(
                                            color: color.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                                            border: Border.all(
                                              color: color,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.calendar_today,
                                                color: color,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Total Aging Realisasi : ',
                                                style: AppTextStyles.bodyMedium.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              Text(
                                                '$totalAging hari',
                                                style: AppTextStyles.h2.copyWith(
                                                  color: color,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 18,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.close,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        // TabBar for "Permohonan Saya" PR & PPAB
                        const SizedBox(height: AppSizes.sm),
                        TabBar(
                          labelColor: Colors.white,
                          unselectedLabelColor: Colors.white70,
                          indicatorColor: Colors.white,
                          indicatorSize: TabBarIndicatorSize.tab,
                          labelStyle: AppTextStyles.bodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          unselectedLabelStyle: AppTextStyles.bodyMedium.copyWith(
                            color: Colors.white70,
                          ),
                          tabs: const [
                            Tab(text: 'PPAB & PR'),
                            Tab(text: 'HPS'),
                            Tab(text: 'Pengadaan'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  
                  // Timeline Content
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Tab 1: PPAB & PR - directly call PPAB timeline
                        Padding(
                          padding: const EdgeInsets.all(AppSizes.md),
                          child: _buildPpabTimeline(),
                        ),
                        // Tab 2: HPS
                        Padding(
                          padding: const EdgeInsets.all(AppSizes.md),
                          child: _buildHpsTimeline(),
                        ),
                        // Tab 3: Pengadaan (also uses HPS detail)
                        Padding(
                          padding: const EdgeInsets.all(AppSizes.md),
                          child: _buildPengadaanTimeline(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          // Original timeline without tabs
          return Container(
            height: MediaQuery.of(context).size.height * 0.8,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Column(
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(
                    color: AppColors.navyBlue,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.timeline,
                        color: Colors.white,
                        size: 24,
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(
                        child: Text(
                          _getTimelineTitle(),
                          style: AppTextStyles.h3.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.close,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Timeline Content
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(AppSizes.md),
                    child: _buildTimelineView(),
                  ),
                ),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildTimelineView() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: _buildApprovalTimeline(),
    );
  }


  Widget _buildApprovalTimeline() {
    // For SPP, fetch detail and use dispo
    if (serviceType == 'spp') {
      return _buildSppTimeline();
    }

    // For PR & PPAB, fetch detail and use dispo (created_at/updated_at) like web
    if (serviceType == 'pr' || serviceType == 'ppab') {
      return _buildPpabTimeline();
    }
    
    // For voucher, show simple authority list without status and time
    if (serviceType == 'voucher') {
      return _buildVoucherAuthorityList();
    }
    
    // If no authorities (submission), create a single timeline item
    if (item.authorities.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(AppSizes.md),
        itemCount: 1,
        itemBuilder: (context, index) {
          return _buildSubmissionAsApprovalItem();
        },
      );
    }
    
    return ListView.builder(
      padding: const EdgeInsets.all(AppSizes.md),
      itemCount: item.authorities.length,
      itemBuilder: (context, index) {
        final authority = item.authorities[index];
        final isLast = index == item.authorities.length - 1;
        
        return _buildTimelineItem(authority, index, isLast);
      },
    );
  }
  
  Widget _buildSppTimeline() {
    return FutureBuilder(
      future: _loadSppDetail(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSizes.lg),
              child: CircularProgressIndicator(),
            ),
          );
        }
        
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 48,
                    color: Colors.red.shade400,
                  ),
                  const SizedBox(height: AppSizes.sm),
                  Text(
                    'Error loading timeline: ${snapshot.error}',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
        
        final data = snapshot.data ?? {'workflow': '', 'dispo': <SppDisposition>[], 'dispoVoucher': <SppDisposition>[]};
        final workflowJson = data['workflow'] as String;
        final dispo = data['dispo'] as List<SppDisposition>;
        final dispoVoucher = data['dispoVoucher'] as List<SppDisposition>?;
        
        if (workflowJson.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Workflow tidak ditemukan',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          );
        }
        
        // Use workflow + dispo mapper to show complete timeline
        final authorities = SppWorkflowDispoToTimelineMapper.toApprovalAuthorities(
          workflowJson,
          dispo,
          dispoVoucher: dispoVoucher,
        );
        
        if (authorities.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Tidak ada data timeline',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          );
        }
        
        return ListView.builder(
          padding: const EdgeInsets.all(AppSizes.md),
          itemCount: authorities.length,
          itemBuilder: (context, index) {
            final authority = authorities[index];
            final isLast = index == authorities.length - 1;
            
            return _buildTimelineItem(authority, index, isLast);
          },
        );
      },
    );
  }

  Widget _buildPpabTimeline() {
    return FutureBuilder<PpabDetailItem>(
      future: _loadPpabDetail(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSizes.lg),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 48,
                    color: Colors.red.shade400,
                  ),
                  const SizedBox(height: AppSizes.sm),
                  Text(
                    'Error loading timeline: ${snapshot.error}',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }

        final detail = snapshot.data;
        if (detail == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Tidak ada data timeline',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          );
        }

        // Use workflow + dispo mapper to show complete timeline with filter for "Menerima PPAB dan PR"
        if (detail.document.workflow.isNotEmpty) {
          final timelineSteps = PpabWorkflowDispoToTimelineMapper.toApprovalSteps(
            workflowJson: detail.document.workflow,
            dispo: detail.dispo,
          );

          if (timelineSteps.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSizes.lg),
                child: Text(
                  'Tidak ada data timeline',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            );
          }

          // Convert ApprovalStep to ApprovalAuthority for compatibility
          final authorities = timelineSteps.map((step) {
            return ApprovalAuthority(
              role: step.role,
              name: step.name,
              isCompleted: step.status == 'approved' || step.status == 'done',
              isRejected: step.status == 'rejected',
              receivedTime: step.receivedTime.isNotEmpty 
                  ? DateTime.tryParse(step.receivedTime.replaceAll(' ', 'T'))
                  : null,
              actionTime: step.actionTime != null
                  ? DateTime.tryParse(step.actionTime!.replaceAll(' ', 'T'))
                  : null,
            );
          }).toList();

          final totalAging = _calculateTotalAging(authorities);

          return Column(
            children: [
              _buildTotalAgingCard(totalAging, 'PPAB & PR'),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    border: Border.all(color: Colors.grey.shade300),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(AppSizes.md),
                    itemCount: authorities.length,
                    itemBuilder: (context, index) {
                      final authority = authorities[index];
                      final isLast = index == authorities.length - 1;
                      return _buildTimelineItem(authority, index, isLast);
                    },
                  ),
                ),
              ),
            ],
          );
        }

        // Fallback to old method if workflow not available
        if (detail.dispo.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Tidak ada data timeline',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          );
        }

        final authorities = _ppabDispoToAuthorities(detail.dispo);
        final totalAging = _calculateTotalAging(authorities);
        
        return Column(
          children: [
            _buildTotalAgingCard(totalAging, 'PPAB & PR'),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  border: Border.all(color: Colors.grey.shade300),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListView.builder(
                  padding: const EdgeInsets.all(AppSizes.md),
                  itemCount: authorities.length,
                  itemBuilder: (context, index) {
                    final authority = authorities[index];
                    final isLast = index == authorities.length - 1;
                    return _buildTimelineItem(authority, index, isLast);
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<PpabDetailItem> _loadPpabDetail() async {
    final repo = PpabApprovalRepositoryImpl();
    return repo.getPpabDetail(item.id);
  }

  Future<HpsDetailItem> _loadHpsDetail() async {
    try {
      String? hpsId;
      
      // Gunakan hpsId dari item jika tersedia (baik untuk "Permohonan Saya" maupun "Riwayat Approval")
      if (item.hpsId != null && item.hpsId!.isNotEmpty) {
        hpsId = item.hpsId;
        print('Loading HPS detail with ID: $hpsId (from item.hpsId, PPAB ID: ${item.id})');
      } else {
        // Jika tidak ada di item, ambil dari PPAB detail
        final ppabRepo = PpabApprovalRepositoryImpl();
        final ppabDetail = await ppabRepo.getPpabDetail(item.id);
        
        // Use hpsId from PPAB if available, otherwise use item.id
        hpsId = ppabDetail.document.hpsId ?? item.id;
        
        print('Loading HPS detail with ID: $hpsId (from PPAB detail, PPAB ID: ${item.id})');
      }
      
      final hpsRepo = HpsDetailRepositoryImpl();
      return await hpsRepo.getHpsDetail(hpsId!);
    } catch (e) {
      print('Error loading HPS detail: $e');
      // If PPAB detail fails or hpsId not found, try with item.id directly
      print('Falling back to use item.id directly: ${item.id}');
      final hpsRepo = HpsDetailRepositoryImpl();
      return await hpsRepo.getHpsDetail(item.id);
    }
  }

  Widget _buildHpsTimeline() {
    return FutureBuilder<HpsDetailItem>(
      future: _loadHpsDetail(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSizes.lg),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data HPS belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final detail = snapshot.data;
        if (detail == null || detail.document.workflow.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data HPS belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // Gunakan mapper yang sudah memfilter step "Memproses" (pengadaan)
        // Timeline HPS hanya menampilkan: Penyusun, Mengetahui, Menyetujui
        List<ApprovalStep> hpsSteps = [];
        try {
          hpsSteps = HpsWorkflowDispoToTimelineMapper.toApprovalSteps(
            workflowJson: detail.document.workflow,
            dispo: detail.dispo,
          );
        } catch (e) {
          // Jika terjadi error saat mapping, tampilkan pesan "Data HPS belum ada"
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data HPS belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (hpsSteps.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data HPS belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // Convert ApprovalStep to ApprovalAuthority untuk menghitung total aging
        final hpsAuthorities = hpsSteps.map((step) {
          return ApprovalAuthority(
            role: step.role,
            name: step.name,
            isCompleted: step.status == 'approved',
            isRejected: step.status == 'rejected',
            receivedTime: step.receivedTime.isNotEmpty 
                ? DateTime.tryParse(step.receivedTime.replaceAll(' ', 'T'))
                : null,
            actionTime: step.actionTime != null
                ? DateTime.tryParse(step.actionTime!.replaceAll(' ', 'T'))
                : null,
          );
        }).toList();
        
        final totalAging = _calculateTotalAging(hpsAuthorities);

        return Column(
          children: [
            _buildTotalAgingCard(totalAging, 'HPS'),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  border: Border.all(color: Colors.grey.shade300),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListView.builder(
                  padding: const EdgeInsets.all(AppSizes.md),
                  itemCount: hpsAuthorities.length,
                  itemBuilder: (context, index) {
                    final authority = hpsAuthorities[index];
                    final isLast = index == hpsAuthorities.length - 1;
                    return _buildTimelineItem(authority, index, isLast);
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPengadaanTimeline() {
    // Pengadaan timeline hanya menampilkan step dengan hps_authorization = "Memproses"
    // (dimulai setelah TTD "Menyetujui" selesai)
    return FutureBuilder<HpsDetailItem>(
      future: _loadHpsDetail(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSizes.lg),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data Pengadaan belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final detail = snapshot.data;
        if (detail == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data Pengadaan belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // Timeline Pengadaan = dispo dengan "Memproses" / "Menerima PPAB, PR dan HPS" (Sutrisno → Amri → Fera)
        List<ApprovalStep> pengadaanSteps = [];
        try {
          pengadaanSteps = HpsWorkflowDispoToTimelineMapper.toPengadaanTimelineSteps(
            workflowJson: detail.document.workflow,
            dispo: detail.dispo,
          );
        } catch (e) {
          // Jika terjadi error saat mapping, tampilkan pesan "Data Pengadaan belum ada"
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data Pengadaan belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (pengadaanSteps.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Text(
                'Data Pengadaan belum ada',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // Convert ApprovalStep to ApprovalAuthority untuk menghitung total aging
        final pengadaanAuthorities = pengadaanSteps.map((step) {
          return ApprovalAuthority(
            role: step.role,
            name: step.name,
            isCompleted: step.status == 'approved',
            isRejected: step.status == 'rejected',
            receivedTime: step.receivedTime.isNotEmpty 
                ? DateTime.tryParse(step.receivedTime.replaceAll(' ', 'T'))
                : null,
            actionTime: step.actionTime != null
                ? DateTime.tryParse(step.actionTime!.replaceAll(' ', 'T'))
                : null,
          );
        }).toList();
        
        final totalAging = _calculateTotalAging(pengadaanAuthorities);

        return Column(
          children: [
            _buildTotalAgingCard(totalAging, 'Pengadaan'),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  border: Border.all(color: Colors.grey.shade300),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListView.builder(
                  padding: const EdgeInsets.all(AppSizes.md),
                  itemCount: pengadaanAuthorities.length,
                  itemBuilder: (context, index) {
                    final authority = pengadaanAuthorities[index];
                    final isLast = index == pengadaanAuthorities.length - 1;
                    return _buildTimelineItem(authority, index, isLast, hideStatusBadge: true);
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  List<ApprovalAuthority> _ppabDispoToAuthorities(List<PpabDisposition> dispo) {
    final List<PpabDisposition> sorted = [...dispo];
    sorted.sort((a, b) {
      final au = a.urutan;
      final bu = b.urutan;
      if (au != null && bu != null) return au.compareTo(bu);
      return a.createdAt.compareTo(b.createdAt);
    });

    // Filter out "Menerima PPAB dan PR" from timeline (dengan berbagai variasi penulisan)
    final filtered = sorted.where((d) {
      final auth = d.authorization.toLowerCase().trim();
      // Abaikan "Menerima PPAB dan PR" dengan berbagai variasi
      if (auth == 'menerima ppab dan pr' || 
          (auth.contains('menerima ppab') && auth.contains('pr'))) {
        return false;
      }
      return true;
    }).toList();

    return filtered.map((d) {
      final sign = d.authorizationSign.trim();
      final role = sign.isNotEmpty ? '${d.authorization} (${sign})' : d.authorization;

      final updatedBy = (d.updatedBy ?? '').trim();
      final isCompleted = d.status == '2' && updatedBy.isNotEmpty;
      final isRejected = d.status == '0';

      return ApprovalAuthority(
        role: role,
        name: (d.nama ?? '').trim(),
        isCompleted: isCompleted,
        isRejected: isRejected,
        receivedTime: d.createdAt, // waktu terima
        actionTime: (isCompleted || isRejected) ? d.updatedAt : null, // waktu aksi
      );
    }).toList();
  }
  
  Future<Map<String, dynamic>> _loadSppDetail() async {
    try {
      final repository = SppApprovalRepositoryImpl();
      final detailUseCase = GetSppDetailUseCase(repository);
      final detail = await detailUseCase(item.id);
      
      // Get workflow from item.sppWorkflow if available, otherwise from detail.document.workflow
      String workflowJson = item.sppWorkflow ?? detail.document.workflow;
      
      return {
        'workflow': workflowJson,
        'dispo': detail.dispo,
        'dispoVoucher': detail.dispoVoucher,
      };
    } catch (e) {
      print('Error loading SPP detail for timeline: $e');
      return {'workflow': '', 'dispo': <SppDisposition>[], 'dispoVoucher': <SppDisposition>[]};
    }
  }

  Widget _buildVoucherAuthorityList() {
    // For voucher, show simple list without status and time
    if (item.authorities.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
          child: Text(
            'Tidak ada data kewenangan',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
      );
    }
    
    return ListView.builder(
      padding: const EdgeInsets.all(AppSizes.md),
      itemCount: item.authorities.length,
      itemBuilder: (context, index) {
        final authority = item.authorities[index];
        final isLast = index == item.authorities.length - 1;
        return _buildVoucherAuthorityItem(authority, isLast);
      },
    );
  }

  Widget _buildVoucherAuthorityItem(ApprovalAuthority authority, bool isLast) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Green circle and line indicator
        Column(
          children: [
            // Green circle
            Container(
              width: 12,
              height: 12,
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
            ),
            // Green vertical line (hide for last item)
            if (!isLast)
              Container(
                width: 2,
                height: 60,
                color: Colors.green,
                margin: const EdgeInsets.symmetric(vertical: AppSizes.xs),
              ),
          ],
        ),
        const SizedBox(width: AppSizes.md),
        // Authority content
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: AppSizes.md),
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Authority name
                Text(
                  authority.name,
                  style: AppTextStyles.bodyLarge.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSizes.xs),
                // Role
                Text(
                  authority.role,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
  
  Widget _buildSubmissionAsApprovalItem() {
    Color statusColor;
    IconData statusIcon;
    String statusText;
    
    switch (item.status) {
      case ApprovalStatus.approved:
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        statusText = 'Approved';
        break;
      case ApprovalStatus.rejected:
        statusColor = Colors.red;
        statusIcon = Icons.cancel;
        statusText = 'Rejected';
        break;
      case ApprovalStatus.pending:
        statusColor = Colors.orange;
        statusIcon = Icons.pending;
        statusText = 'Pending';
        break;
      default:
        statusColor = Colors.grey;
        statusIcon = Icons.help_outline;
        statusText = 'Unknown';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Timeline indicator
        Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                shape: BoxShape.circle,
                border: Border.all(color: statusColor, width: 2),
              ),
              child: Icon(
                statusIcon,
                color: statusColor,
                size: 20,
              ),
            ),
            // No connecting line for single item
          ],
        ),
        
        const SizedBox(width: AppSizes.md),
        
        // Timeline content
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: AppSizes.lg),
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name and status
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Pembuat Pengajuan',
                        style: AppTextStyles.bodyLarge.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.sm,
                        vertical: AppSizes.xs,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      ),
                      child: Text(
                        statusText,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: AppSizes.xs),
                
                // Role/Type
                Text(
                  '${serviceType?.toUpperCase() ?? 'Permohonan'} Pengajuan',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                
                const SizedBox(height: AppSizes.sm),
                
                // Time information - same format as approval timeline
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.access_time,
                                size: 16,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: AppSizes.xs),
                              Text(
                                'Waktu Terima',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSizes.xs),
                          Text(
                            _formatDateTime(item.approvalTime),
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    const SizedBox(width: AppSizes.md),
                    
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 16,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: AppSizes.xs),
                              Text(
                                'Waktu Aksi',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSizes.xs),
                          Text(
                            _formatDateTime(item.approvalTime),
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }


  Widget _buildTimelineItem(ApprovalAuthority authority, int index, bool isLast, {bool hideStatusBadge = false}) {
    Color statusColor;
    IconData statusIcon;
    String statusText;
    
    if (authority.isCompleted) {
      statusColor = Colors.green;
      statusIcon = Icons.check_circle;
      statusText = 'Approved';
    } else if (authority.isRejected) {
      statusColor = Colors.red;
      statusIcon = Icons.cancel;
      statusText = 'Rejected';
    } else {
      statusColor = Colors.orange;
      statusIcon = Icons.pending;
      statusText = 'Pending';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Timeline indicator
        Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                shape: BoxShape.circle,
                border: Border.all(color: statusColor, width: 2),
              ),
              child: Icon(
                statusIcon,
                color: statusColor,
                size: 20,
              ),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 60,
                color: Colors.grey.shade300,
                margin: const EdgeInsets.symmetric(vertical: AppSizes.xs),
              ),
          ],
        ),
        
        const SizedBox(width: AppSizes.md),
        
        // Timeline content
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: AppSizes.lg),
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Authority name and role
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        authority.name,
                        style: AppTextStyles.bodyLarge.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // Sembunyikan badge untuk timeline pengadaan
                    if (!hideStatusBadge)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.sm,
                          vertical: AppSizes.xs,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                        ),
                        child: Text(
                          statusText,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                
                const SizedBox(height: AppSizes.xs),
                
                // Role with aging (jika ada receivedTime)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authority.role,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    // Tampilkan aging di bawah role jika ada receivedTime (baik pending maupun approved)
                    if (authority.receivedTime != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 14,
                            color: _calculateAgingColor(authority),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Aging: ${_calculateAging(authority)} hari',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: _calculateAgingColor(authority),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                
                const SizedBox(height: AppSizes.sm),
                
                // Time information
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.access_time,
                                size: 16,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: AppSizes.xs),
                              Text(
                                'Waktu Terima',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSizes.xs),
                          Text(
                            authority.receivedTime != null
                                ? _formatDateTime(authority.receivedTime!)
                                : '-',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    if (authority.isCompleted || authority.isRejected) ...[
                      const SizedBox(width: AppSizes.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 16,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(width: AppSizes.xs),
                                Text(
                                  'Waktu Aksi',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSizes.xs),
                            Text(
                              authority.actionTime != null
                                  ? _formatDateTime(authority.actionTime!)
                                  : '-',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _formatDateTime(DateTime dateTime) {
    // Format: DD-MM-YYYY HH:MM:SS
    return '${dateTime.day.toString().padLeft(2, '0')}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
  }

  int _calculateAging(ApprovalAuthority authority) {
    if (authority.receivedTime == null) return 0;
    
    // Jika sudah ada actionTime (approved/rejected), hitung dari receivedTime sampai actionTime
    // Jika masih pending, hitung dari receivedTime sampai sekarang
    final endTime = authority.actionTime ?? DateTime.now();
    final startTime = authority.receivedTime!;
    
    // Hitung berdasarkan hari kalender, bukan jam
    // Contoh: 2025-11-18 19:57:51 -> 2025-11-19 12:25:34 = 1 hari
    final startDate = DateTime(startTime.year, startTime.month, startTime.day);
    final endDate = DateTime(endTime.year, endTime.month, endTime.day);
    return endDate.difference(startDate).inDays;
  }

  Color _calculateAgingColor(ApprovalAuthority authority) {
    final aging = _calculateAging(authority);
    return aging > 7 ? Colors.red : Colors.orange;
  }

  // Hitung total aging dari list authorities (dari step pertama sampai terakhir)
  int _calculateTotalAging(List<ApprovalAuthority> authorities) {
    if (authorities.isEmpty) return 0;
    
    // Cari waktu terima step pertama
    final firstStep = authorities.first;
    if (firstStep.receivedTime == null) return 0;
    
    // Cari waktu aksi step terakhir (atau sekarang jika masih pending)
    final lastStep = authorities.last;
    final endTime = lastStep.actionTime ?? DateTime.now();
    
    // Hitung berdasarkan hari kalender
    final startDate = DateTime(
      firstStep.receivedTime!.year,
      firstStep.receivedTime!.month,
      firstStep.receivedTime!.day,
    );
    final endDate = DateTime(
      endTime.year,
      endTime.month,
      endTime.day,
    );
    
    return endDate.difference(startDate).inDays;
  }

  // Hitung total aging realisasi (PPAB & PR + HPS + Pengadaan)
  Future<int> _calculateTotalAgingRealisasi() async {
    try {
      int totalPpabPr = 0;
      int totalHps = 0;
      int totalPengadaan = 0;

      // Hitung PPAB & PR
      try {
        final ppabDetail = await _loadPpabDetail();
        if (ppabDetail.document.workflow.isNotEmpty) {
          final ppabSteps = PpabWorkflowDispoToTimelineMapper.toApprovalSteps(
            workflowJson: ppabDetail.document.workflow,
            dispo: ppabDetail.dispo,
          );
          final ppabAuthorities = ppabSteps.map((step) {
            return ApprovalAuthority(
              role: step.role,
              name: step.name,
              isCompleted: step.status == 'approved' || step.status == 'done',
              isRejected: step.status == 'rejected',
              receivedTime: step.receivedTime.isNotEmpty 
                  ? DateTime.tryParse(step.receivedTime.replaceAll(' ', 'T'))
                  : null,
              actionTime: step.actionTime != null
                  ? DateTime.tryParse(step.actionTime!.replaceAll(' ', 'T'))
                  : null,
            );
          }).toList();
          totalPpabPr = _calculateTotalAging(ppabAuthorities);
        }
      } catch (e) {
        print('Error calculating PPAB & PR aging: $e');
      }

      // Hitung HPS
      try {
        final hpsDetail = await _loadHpsDetail();
        if (hpsDetail.document.workflow.isNotEmpty) {
          final hpsSteps = HpsWorkflowDispoToTimelineMapper.toApprovalSteps(
            workflowJson: hpsDetail.document.workflow,
            dispo: hpsDetail.dispo,
          );
          final hpsAuthorities = hpsSteps.map((step) {
            return ApprovalAuthority(
              role: step.role,
              name: step.name,
              isCompleted: step.status == 'approved',
              isRejected: step.status == 'rejected',
              receivedTime: step.receivedTime.isNotEmpty 
                  ? DateTime.tryParse(step.receivedTime.replaceAll(' ', 'T'))
                  : null,
              actionTime: step.actionTime != null
                  ? DateTime.tryParse(step.actionTime!.replaceAll(' ', 'T'))
                  : null,
            );
          }).toList();
          totalHps = _calculateTotalAging(hpsAuthorities);
        }
      } catch (e) {
        print('Error calculating HPS aging: $e');
      }

      // Hitung Pengadaan
      try {
        final hpsDetail = await _loadHpsDetail();
        if (hpsDetail.document.workflow.isNotEmpty) {
          final pengadaanSteps = HpsWorkflowDispoToTimelineMapper.toPengadaanTimelineSteps(
            workflowJson: hpsDetail.document.workflow,
            dispo: hpsDetail.dispo,
          );
          final pengadaanAuthorities = pengadaanSteps.map((step) {
            return ApprovalAuthority(
              role: step.role,
              name: step.name,
              isCompleted: step.status == 'approved',
              isRejected: step.status == 'rejected',
              receivedTime: step.receivedTime.isNotEmpty 
                  ? DateTime.tryParse(step.receivedTime.replaceAll(' ', 'T'))
                  : null,
              actionTime: step.actionTime != null
                  ? DateTime.tryParse(step.actionTime!.replaceAll(' ', 'T'))
                  : null,
            );
          }).toList();
          totalPengadaan = _calculateTotalAging(pengadaanAuthorities);
        }
      } catch (e) {
        print('Error calculating Pengadaan aging: $e');
      }

      return totalPpabPr + totalHps + totalPengadaan;
    } catch (e) {
      print('Error calculating total aging realisasi: $e');
      return 0;
    }
  }

  // Widget untuk card Total Aging
  Widget _buildTotalAgingCard(int totalAging, String timelineName) {
    final color = totalAging > 7 ? Colors.red : Colors.orange;
    
    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(
          color: color.withOpacity(0.3),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.timeline,
            color: color,
            size: 24,
          ),
          const SizedBox(width: AppSizes.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Aging $timelineName',
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$totalAging hari',
                  style: AppTextStyles.h3.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
