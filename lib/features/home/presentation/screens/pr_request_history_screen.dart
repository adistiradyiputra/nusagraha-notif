import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../widgets/approval_history_widget.dart';
import '../models/approval_history_models.dart';

class PRRequestHistoryScreen extends StatefulWidget {
  const PRRequestHistoryScreen({super.key});

  @override
  State<PRRequestHistoryScreen> createState() => _PRRequestHistoryScreenState();
}

class _PRRequestHistoryScreenState extends State<PRRequestHistoryScreen> {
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
          approvalTime: DateTime(2025, 10, 20, 9, 30, 0),
          number: '2301/PR/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: Permohonan Pengadaan ATK Kantor',
          item: 'Items: ATK Kantor Q4 2025',
          total: 15000000,
          status: ApprovalStatus.approved,
          authorities: [
            ApprovalAuthority(
              role: 'Paraf Pemohon',
              name: 'Current User',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 20, 9, 30, 0),
              actionTime: DateTime(2025, 10, 20, 9, 35, 0),
            ),
            ApprovalAuthority(
              role: 'Tandatangan Pemohon',
              name: 'Current User',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 20, 9, 35, 0),
              actionTime: DateTime(2025, 10, 20, 9, 40, 0),
            ),
            ApprovalAuthority(
              role: 'Tandatangan Mengetahui',
              name: 'Ahmad Wijaya',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 20, 9, 40, 0),
              actionTime: DateTime(2025, 10, 20, 10, 15, 0),
            ),
            ApprovalAuthority(
              role: 'Paraf Menyetujui',
              name: 'Budi Santoso',
              isCompleted: true,
              receivedTime: DateTime(2025, 10, 20, 10, 15, 0),
              actionTime: DateTime(2025, 10, 20, 11, 20, 0),
            ),
          ],
        ),
        ApprovalHistoryItem(
          id: '2',
          approvalTime: DateTime(2025, 10, 18, 14, 15, 0),
          number: '2299/PR/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: Permohonan Pembelian Laptop',
          item: 'Items: Laptop Dell Latitude 5420',
          total: 25000000,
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
              role: 'Tandatangan Mengetahui',
              name: 'Dewi Kartika',
              isCompleted: false,
            ),
            ApprovalAuthority(
              role: 'Paraf Menyetujui',
              name: 'Eko Prasetyo',
              isCompleted: false,
            ),
          ],
        ),
        ApprovalHistoryItem(
          id: '3',
          approvalTime: DateTime(2025, 10, 15, 11, 0, 0),
          number: '2285/PR/010301/10/2025',
          description: 'Pembuat: Current User\nPerihal: Permohonan Perbaikan AC',
          item: 'Items: Perbaikan AC Ruang Rapat',
          total: 8000000,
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
              role: 'Tandatangan Mengetahui',
              name: 'Sari Indah',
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
          'Riwayat Permohonan Saya PR & PPAB',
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
            serviceName: 'PR',
            serviceType: 'pr',
            items: _requestItems,
            onPrGenerated: () {
              // Refresh list after PR is generated
              _loadRequestHistory();
            },
          ),
        ),
      ),
    );
  }
}

