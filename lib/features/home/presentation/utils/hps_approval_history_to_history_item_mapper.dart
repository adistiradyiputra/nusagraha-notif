import 'dart:convert';

import '../../domain/entities/hps_approval_history_item.dart';
import '../models/approval_history_models.dart';

class HpsApprovalHistoryToHistoryItemMapper {
  static ApprovalHistoryItem toApprovalHistoryItem(HpsApprovalHistoryItem item) {
    ApprovalStatus mapStatus(String status) {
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

    final number = (item.documentNum != null && item.documentNum!.trim().isNotEmpty)
        ? item.documentNum!.trim()
        : 'HPS #${item.id}';

    final approvalTime = item.dispoTime ?? item.hpsDate;

    final description = 'Pembuat: ${item.makerName}\nPerihal: ${item.description}';

    final firstItem = item.items.isNotEmpty ? item.items.first.deskripsi : '';
    final itemLine = firstItem.isNotEmpty ? 'Items: $firstItem' : 'Items: -';

    final authorities = _workflowToAuthorities(
      workflowJson: item.workflow,
      currentAuthorization: item.currentAuthorization,
      currentAuthorizationSign: item.currentAuthorizationSign,
      currentStatus: item.currentStatus,
    );

    return ApprovalHistoryItem(
      id: item.id,
      approvalTime: approvalTime,
      number: number,
      description: description,
      item: itemLine,
      total: item.total,
      status: mapStatus(item.status),
      authorities: authorities,
      statusText: null,
      info: null,
    );
  }

  static List<ApprovalAuthority> _workflowToAuthorities({
    required String workflowJson,
    required String? currentAuthorization,
    required String? currentAuthorizationSign,
    required String? currentStatus,
  }) {
    if (workflowJson.trim().isEmpty) return const [];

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

    // Find current step index in workflow (if provided)
    int? currentUrutan;
    final curAuth = (currentAuthorization ?? '').trim();
    final curSign = normalizeSign((currentAuthorizationSign ?? '').trim());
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

    final curStatus = (currentStatus ?? '').trim();

    return sorted.map((step) {
      final wf = step as Map<String, dynamic>;
      final u = wf['urutan'];
      final uInt = u is int ? u : int.tryParse(u?.toString() ?? '') ?? 0;

      final isCompleted = currentUrutan != null ? uInt < currentUrutan : false;
      final isRejected = (curStatus == '0') && (currentUrutan != null) && (uInt == currentUrutan);

      return ApprovalAuthority(
        role: formatRole(wf),
        name: (wf['nama']?.toString() ?? '').trim(),
        isCompleted: isCompleted,
        isRejected: isRejected,
      );
    }).toList();
  }
}


