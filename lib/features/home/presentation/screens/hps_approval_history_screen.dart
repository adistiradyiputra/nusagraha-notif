import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/hps_approval_history_repository_impl.dart';
import '../models/approval_history_models.dart';
import '../utils/hps_approval_history_to_history_item_mapper.dart';
import '../widgets/approval_history_widget.dart';

class HPSApprovalHistoryScreen extends StatefulWidget {
  const HPSApprovalHistoryScreen({super.key});

  @override
  State<HPSApprovalHistoryScreen> createState() => _HPSApprovalHistoryScreenState();
}

class _HPSApprovalHistoryScreenState extends State<HPSApprovalHistoryScreen> {
  List<ApprovalHistoryItem> _uiItems = [];
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadApprovalHistory();
  }

  Future<void> _loadApprovalHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repo = HpsApprovalHistoryRepositoryImpl();
      final items = await repo.getApprovalHistoryList();
      setState(() {
        _uiItems = items.map((e) => HpsApprovalHistoryToHistoryItemMapper.toApprovalHistoryItem(e)).toList();
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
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
          'Riwayat Approval HPS',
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
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Text(
                        _error!,
                        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ApprovalHistoryWidget(
                      serviceName: 'HPS',
                      serviceType: 'hps',
                      items: _uiItems,
                    ),
        ),
      ),
    );
  }
}
