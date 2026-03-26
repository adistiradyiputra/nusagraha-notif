import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../widgets/approval_history_widget.dart';
import '../models/approval_history_models.dart';

class PengadaanRequestHistoryScreen extends StatefulWidget {
  const PengadaanRequestHistoryScreen({super.key});

  @override
  State<PengadaanRequestHistoryScreen> createState() => _PengadaanRequestHistoryScreenState();
}

class _PengadaanRequestHistoryScreenState extends State<PengadaanRequestHistoryScreen> {
  List<ApprovalHistoryItem> _requestItems = [];

  @override
  void initState() {
    super.initState();
    _loadRequestHistory();
  }

  void _loadRequestHistory() {
    // Sample data - replace with actual API call
    setState(() {
      _requestItems = [
        ApprovalHistoryItem(
          id: '1',
          approvalTime: DateTime(2025, 10, 21, 8, 0, 0),
          number: '2501/PENGADAAN/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: Pengadaan Kendaraan Operasional',
          item: 'Items: Toyota Avanza 1.3 G MT',
          total: 225000000,
          status: ApprovalStatus.approved,
          authorities: [
            ApprovalAuthority(
              role: 'Paraf Pemohon',
              name: 'Current User',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 21, 8, 0, 0),
              actionTime: DateTime(2025, 10, 21, 8, 10, 0),
            ),
            ApprovalAuthority(
              role: 'Tandatangan Pemohon',
              name: 'Current User',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 21, 8, 10, 0),
              actionTime: DateTime(2025, 10, 21, 8, 20, 0),
            ),
            ApprovalAuthority(
              role: 'Paraf Menyetujui',
              name: 'Tri Aditya Darmadi',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 21, 8, 20, 0),
              actionTime: DateTime(2025, 10, 21, 9, 15, 0),
            ),
            ApprovalAuthority(
              role: 'Tandatangan Menyetujui',
              name: 'Zulfikri Dahlan Lubis',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 21, 9, 15, 0),
              actionTime: DateTime(2025, 10, 21, 10, 30, 0),
            ),
          ],
        ),
        ApprovalHistoryItem(
          id: '2',
          approvalTime: DateTime(2025, 10, 16, 15, 0, 0),
          number: '2495/PENGADAAN/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: Pengadaan Alat Kesehatan',
          item: 'Items: Alat Kesehatan Laboratorium',
          total: 175000000,
          status: ApprovalStatus.inProgress,
          authorities: [
            ApprovalAuthority(
              role: 'Paraf Pemohon',
              name: 'Current User',
              isCompleted: true,
            ),
            ApprovalAuthority(
              role: 'Tandatangan Pemohon',
              name: 'Current User',
              isCompleted: true,
            ),
            ApprovalAuthority(
              role: 'Paraf Menyetujui',
              name: 'Siti Nurhaliza',
              isCompleted: true,
            ),
            ApprovalAuthority(
              role: 'Tandatangan Menyetujui',
              name: 'John Doe',
              isCompleted: false,
            ),
          ],
        ),
        ApprovalHistoryItem(
          id: '3',
          approvalTime: DateTime(2025, 10, 10, 9, 0, 0),
          number: '2470/PENGADAAN/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: Pengadaan Software Akuntansi',
          item: 'Items: Software ERP dan Akuntansi',
          total: 95000000,
          status: ApprovalStatus.rejected,
          authorities: [
            ApprovalAuthority(
              role: 'Paraf Pemohon',
              name: 'Current User',
              isCompleted: true,
            ),
            ApprovalAuthority(
              role: 'Tandatangan Pemohon',
              name: 'Current User',
              isCompleted: true,
            ),
            ApprovalAuthority(
              role: 'Paraf Menyetujui',
              name: 'Drogba',
              isRejected: true,
            ),
          ],
        ),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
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
          'Riwayat Permohonan Saya Pengadaan',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: ApprovalHistoryWidget(
            serviceName: 'Pengadaan',
            serviceType: 'pengadaan',
            items: _requestItems,
          ),
        ),
      ),
    );
  }
}

