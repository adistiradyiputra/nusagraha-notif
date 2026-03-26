import 'dart:convert';
import '../widgets/approval_widget.dart';
import '../../domain/entities/ppab_need_approval_item.dart';

class PpabToApprovalMapper {
  static ApprovalItem toApprovalItem(PpabNeedApprovalItem ppabItem) {
    // Parse workflow JSON and determine pending step based on authorization
    List<ApprovalStep> timeline = _parseWorkflow(
      ppabItem.workflow, 
      ppabItem.dispoTime,
      // Prefer explicit current_* fields when available (these drive what the user sees as "Menunggu: ... (Paraf/TTD)")
      (ppabItem.currentAuthorization ?? '').isNotEmpty ? (ppabItem.currentAuthorization ?? '') : ppabItem.authorization,
      (ppabItem.currentAuthorizationSign ?? '').isNotEmpty
          ? (ppabItem.currentAuthorizationSign ?? '')
          : ppabItem.authorizationSign,
      ppabItem.urutan,
    );
    
    // Format date
    final dateStr = _formatDate(ppabItem.ppabDate);
    
    // Determine status
    final status = ppabItem.status == '1' ? 'Pending' : 'Pending';
    
    return ApprovalItem(
      id: ppabItem.id,
      title: ppabItem.description,
      description: ppabItem.items.isNotEmpty 
          ? ppabItem.items.map((item) => item.deskripsi).join('; ')
          : '',
      creator: ppabItem.makerName,
      date: dateStr,
      amount: ppabItem.total,
      status: status,
      timeline: timeline,
      document: ppabItem.document,
      serviceType: 'ppab',
      ppabFileBase64: ppabItem.file, // PPAB PDF base64
      prFileBase64: ppabItem.filePr, // PR PDF base64
    );
  }
  
  static List<ApprovalStep> _parseWorkflow(
    String workflowJson, 
    DateTime? dispoTime,
    String currentAuthorization,
    String currentAuthorizationSign,
    String currentUrutan,
  ) {
    try {
      if (workflowJson.isEmpty) return [];
      
      final workflowList = json.decode(workflowJson) as List<dynamic>;
      final currentUrutanInt = int.tryParse(currentUrutan) ?? -1;

      String normalizeSignLabel(String sign) {
        final s = sign.trim();
        if (s.isEmpty || s == 'null') return '';
        final lower = s.toLowerCase();
        if (lower == 'ttd' || lower == 'tandatangan') return 'Tandatangan';
        if (lower == 'paraf') return 'Paraf';
        // Keep as-is (but capitalize first letter for nicer UI)
        return s.length > 1 ? '${s[0].toUpperCase()}${s.substring(1)}' : s.toUpperCase();
      }

      // Match web role formatting: "Paraf Diperiksa PPAB, Tandatangan Pemohon PR"
      String formatRole(Map<String, dynamic> wf, {required bool isPending}) {
        final ppabAuth = (wf['authorization']?.toString() ?? '').trim();
        final ppabSignRaw = (wf['authorization_sign']?.toString() ?? '').trim();
        final prAuth = (wf['pr_authorization']?.toString() ?? '').trim();
        final prSignRaw = (wf['pr_authorization_sign']?.toString() ?? '').trim();

        final parts = <String>[];
        if (ppabAuth.isNotEmpty && ppabAuth != 'null') {
          // For the pending step, trust currentAuthorizationSign so list/detail stay consistent.
          final effectivePpabSign = (isPending && ppabAuth.toLowerCase() == currentAuthorization.toLowerCase())
              ? currentAuthorizationSign
              : ppabSignRaw;
          final sign = normalizeSignLabel(effectivePpabSign);
          parts.add(sign.isNotEmpty ? '$sign $ppabAuth PPAB' : '$ppabAuth PPAB');
        }
        if (prAuth.isNotEmpty && prAuth != 'null') {
          final sign = normalizeSignLabel(prSignRaw);
          parts.add(sign.isNotEmpty ? '$sign $prAuth PR' : '$prAuth PR');
        }
        return parts.isNotEmpty ? parts.join(', ') : '-';
      }
      
      return workflowList.map((step) {
        final stepMap = step as Map<String, dynamic>;
        final urutan = stepMap['urutan'];
        final urutanInt = urutan is int ? urutan : (urutan is String ? int.tryParse(urutan) : -1);
        
        final authorization = stepMap['authorization']?.toString() ?? '';
        final stepAuthorizationSign = stepMap['authorization_sign']?.toString() ?? '';
        final nama = stepMap['nama']?.toString() ?? '';
        
        // Check if this step is completed
        final isCompleted = stepAuthorizationSign.isNotEmpty &&
            stepAuthorizationSign != 'null' &&
            stepAuthorizationSign.toLowerCase() != 'pending' &&
            (currentUrutanInt >= 0 && urutanInt != null && urutanInt >= 0 && urutanInt < currentUrutanInt ||
                (urutanInt != null &&
                    urutanInt >= 0 &&
                    urutanInt == currentUrutanInt &&
                    authorization.toLowerCase() == currentAuthorization.toLowerCase() &&
                    stepAuthorizationSign.toLowerCase() == currentAuthorizationSign.toLowerCase()));
        
        // Check if this is the current pending step
        final isPending = urutanInt != null &&
            urutanInt == currentUrutanInt &&
            authorization.toLowerCase() == currentAuthorization.toLowerCase() &&
            stepAuthorizationSign.toLowerCase() == currentAuthorizationSign.toLowerCase();
        
        // Use web-like formatting for roles (e.g. "Paraf Diajukan PPAB, Tandatangan Pemohon PR")
        // For the current pending step, use currentAuthorizationSign to stay consistent with detail view.
        final role = formatRole(stepMap, isPending: isPending);
        
        return ApprovalStep(
          name: nama,
          role: role,
          receivedTime: dispoTime != null ? _formatDateTime(dispoTime) : '',
          actionTime: isCompleted ? (dispoTime != null ? _formatDateTime(dispoTime) : null) : null,
          status: isCompleted ? 'Approved' : (isPending ? 'Pending' : 'Pending'),
          aging: 0, // Calculate aging if needed
        );
      }).toList();
    } catch (e) {
      print('Error parsing PPAB workflow: $e');
      return [];
    }
  }
  
  static String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }
  
  static String _formatDateTime(DateTime date) {
    return '${date.day}/${date.month}/${date.year}, ${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}.${date.second.toString().padLeft(2, '0')}';
  }
}

