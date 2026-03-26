import 'dart:convert';
import '../../domain/entities/voucher_need_action_item.dart';
import '../widgets/approval_widget.dart';

class VoucherToApprovalMapper {
  static ApprovalItem toApprovalItem(VoucherNeedActionItem voucherItem) {
    // Parse workflow untuk mendapatkan timeline
    List<ApprovalStep> timeline = [];
    String? workflowJson = voucherItem.workflowPenerimaan;
    if (workflowJson == null || workflowJson.isEmpty) {
      // Try to extract workflow from spp JSON
      if (voucherItem.spp != null && voucherItem.spp!.isNotEmpty) {
        try {
          final sppList = json.decode(voucherItem.spp!) as List<dynamic>;
          if (sppList.isNotEmpty) {
            final sppData = sppList.first as Map<String, dynamic>;
            workflowJson = sppData['workflow']?.toString();
          }
        } catch (e) {
          print('Error parsing spp workflow: $e');
        }
      }
    }

    if (workflowJson != null && workflowJson.isNotEmpty) {
      timeline = _parseWorkflowToTimeline(
        workflowJson,
        currentAuthorization: voucherItem.currentAuthorization,
        currentAuthorizationSign: voucherItem.currentAuthorizationSign,
      );
    }

    // Format items - join with semicolon and space
    final itemsText = voucherItem.itemVoucher.isEmpty
        ? 'Tidak ada item'
        : voucherItem.itemVoucher
            .map((item) => item.deskripsi)
            .join('; ');

    // Determine creator name from workflow or maker
    String creatorName = '';
    if (workflowJson != null && workflowJson.isNotEmpty) {
      try {
        final workflowList = json.decode(workflowJson) as List<dynamic>;
        if (workflowList.isNotEmpty) {
          final firstStep = workflowList.first as Map<String, dynamic>;
          creatorName = firstStep['nama']?.toString() ?? '';
        }
      } catch (e) {
        print('Error parsing workflow for creator name: $e');
      }
    }
    if (creatorName.isEmpty) {
      creatorName = voucherItem.maker;
    }

    // Format date
    final dateStr = '${voucherItem.createdAt.year}-${voucherItem.createdAt.month.toString().padLeft(2, '0')}-${voucherItem.createdAt.day.toString().padLeft(2, '0')}';

    return ApprovalItem(
      id: voucherItem.id,
      title: voucherItem.description,
      description: itemsText,
      creator: creatorName,
      date: dateStr,
      amount: voucherItem.total,
      status: 'Pending',
      timeline: timeline,
      document: voucherItem.file, // Base64 PDF untuk Voucher Pengeluaran
      serviceType: 'voucher',
    );
  }

  static List<ApprovalStep> _parseWorkflowToTimeline(
    String workflowJson, {
    String? currentAuthorization,
    String? currentAuthorizationSign,
  }) {
    try {
      final workflowList = json.decode(workflowJson) as List<dynamic>;
      final currentAuth = currentAuthorization?.toLowerCase().trim() ?? '';
      final currentAuthSign = currentAuthorizationSign?.toLowerCase().trim() ?? '';
      
      return workflowList.map((step) {
        final stepMap = step as Map<String, dynamic>;
        final authorization = stepMap['authorization']?.toString() ?? '';
        final authorizationSign = stepMap['authorization_sign']?.toString() ?? '';
        final voucherAuth = stepMap['voucher_authorization']?.toString() ?? '';
        final voucherAuthSign = stepMap['voucher_authorization_sign']?.toString() ?? '';

        // Determine role - prefer voucher authorization if available
        String role = '';
        if (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-') {
          if (voucherAuthSign.isNotEmpty && voucherAuthSign != 'null' && voucherAuthSign != '-') {
            role = '$voucherAuthSign $voucherAuth';
          } else {
            role = voucherAuth;
          }
        } else if (authorization.isNotEmpty && authorization != 'null' && authorization != '-') {
          if (authorizationSign.isNotEmpty && authorizationSign != 'null' && authorizationSign != '-') {
            role = '$authorizationSign $authorization';
          } else {
            role = authorization;
          }
        }

        // Determine status based on current authorization
        String status = 'pending';
        if (currentAuth.isNotEmpty && currentAuthSign.isNotEmpty) {
          final stepAuth = (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-')
              ? voucherAuth.toLowerCase().trim()
              : authorization.toLowerCase().trim();
          final stepAuthSign = (voucherAuthSign.isNotEmpty && voucherAuthSign != 'null' && voucherAuthSign != '-')
              ? voucherAuthSign.toLowerCase().trim()
              : authorizationSign.toLowerCase().trim();

          // Check if this is the current pending step
          if (stepAuth == currentAuth && stepAuthSign == currentAuthSign) {
            status = 'pending'; // Current step
          } else {
            // For simplicity, assume steps before current are completed
            // This is a simplified logic - you may need to adjust based on actual workflow
            status = 'approved';
          }
        }

        return ApprovalStep(
          name: stepMap['nama']?.toString() ?? '',
          role: role.isNotEmpty ? role : 'Unknown',
          receivedTime: stepMap['received_time']?.toString() ?? DateTime.now().toString(),
          actionTime: stepMap['action_time']?.toString(),
          status: status,
          aging: 0,
        );
      }).toList();
    } catch (e) {
      print('Error parsing voucher workflow to timeline: $e');
      return [];
    }
  }
}

