import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../widgets/approval_history_widget.dart';
import '../models/approval_history_models.dart';

class HPSRequestHistoryScreen extends StatefulWidget {
  const HPSRequestHistoryScreen({super.key});

  @override
  State<HPSRequestHistoryScreen> createState() => _HPSRequestHistoryScreenState();
}

class _HPSRequestHistoryScreenState extends State<HPSRequestHistoryScreen> {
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
          approvalTime: DateTime(2025, 10, 19, 10, 0, 0),
          number: '2401/HPS/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: HPS Pengadaan Komputer Server',
          item: 'Items: Server Dell PowerEdge R740',
          total: 85000000,
          status: ApprovalStatus.approved,
          authorities: [
            ApprovalAuthority(
              role: 'Paraf Pemohon',
              name: 'Current User',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 19, 10, 0, 0),
              actionTime: DateTime(2025, 10, 19, 10, 5, 0),
            ),
            ApprovalAuthority(
              role: 'Tandatangan Pemohon',
              name: 'Current User',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 19, 10, 5, 0),
              actionTime: DateTime(2025, 10, 19, 10, 10, 0),
            ),
            ApprovalAuthority(
              role: 'Paraf Menyetujui',
              name: 'Yuni Lestari',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 19, 10, 10, 0),
              actionTime: DateTime(2025, 10, 19, 11, 0, 0),
            ),
            ApprovalAuthority(
              role: 'Tandatangan Menyetujui',
              name: 'Rio Rianto',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 19, 11, 0, 0),
              actionTime: DateTime(2025, 10, 19, 13, 30, 0),
            ),
          ],
        ),
        ApprovalHistoryItem(
          id: '2',
          approvalTime: DateTime(2025, 10, 17, 13, 45, 0),
          number: '2398/HPS/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: HPS Renovasi Gedung Kantor',
          item: 'Items: Renovasi Lantai 2 Gedung A',
          total: 150000000,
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
              name: 'Bambang Sutrisno',
              isCompleted: false,
            ),
            ApprovalAuthority(
              role: 'Tandatangan Menyetujui',
              name: 'Maya Sari',
              isCompleted: false,
            ),
          ],
        ),
        ApprovalHistoryItem(
          id: '3',
          approvalTime: DateTime(2025, 10, 12, 8, 30, 0),
          number: '2375/HPS/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: HPS Pengadaan Furnitur Kantor',
          item: 'Items: Meja dan Kursi Kantor',
          total: 45000000,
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
              name: 'Rizki Pratama',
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
          'Riwayat Permohonan Saya HPS',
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
            serviceName: 'HPS',
            serviceType: 'hps',
            items: _requestItems,
          ),
        ),
      ),
    );
  }
}

