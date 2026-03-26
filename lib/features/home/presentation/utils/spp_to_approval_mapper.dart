import 'dart:convert';
import '../widgets/approval_widget.dart';
import '../../domain/entities/spp_need_approval_item.dart';

class SppToApprovalMapper {
  static ApprovalItem toApprovalItem(SppNeedApprovalItem sppItem) {
    // Parse workflow JSON and determine pending step based on authorization
    List<ApprovalStep> timeline = _parseWorkflow(
      sppItem.workflow, 
      sppItem.dispoTime,
      sppItem.to,
      sppItem.authorization,
      sppItem.authorizationSign,
      sppItem.urutan,
    );
    
    // Format date
    final dateStr = _formatDate(sppItem.sppDate);
    
    // Determine status
    final status = sppItem.status == '1' ? 'Pending' : 'Pending';
    
    return ApprovalItem(
      id: sppItem.id,
      title: sppItem.subject,
      description: sppItem.description,
      creator: sppItem.makerName,
      date: dateStr,
      amount: sppItem.total,
      status: status,
      timeline: timeline,
      document: sppItem.document,
      serviceType: 'spp',
    );
  }
  
  static List<ApprovalStep> _parseWorkflow(
    String workflowJson, 
    DateTime? dispoTime,
    String currentTo,
    String currentAuthorization,
    String currentAuthorizationSign,
    int? currentUrutan,
  ) {
    try {
      final List<dynamic> workflow = json.decode(workflowJson);
      final List<ApprovalStep> steps = [];
      
      // Helper function to normalize authorization_sign
      String normalizeAuthSign(String sign) {
        final normalized = sign.toLowerCase().trim();
        if (normalized == 'ttd' || normalized == 'tandatangan') {
          return 'tandatangan';
        }
        return normalized;
      }
      
      // Find pending step urutan from workflow based on current authorization match
      // This is more accurate than using currentUrutan directly because currentUrutan might
      // refer to a different step if there are multiple steps with same urutan
      int? pendingUrutan;
      
      // First, try to match with 'to' field
      final currentKeyWithTo = '${currentTo}_${currentAuthorization.toLowerCase()}_${normalizeAuthSign(currentAuthorizationSign)}';
        for (var item in workflow) {
          final wfTo = item['to']?.toString() ?? '';
          final wfAuth = item['authorization']?.toString() ?? '';
          final wfAuthSign = item['authorization_sign']?.toString() ?? '';
          final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
          
        if (wfKey == currentKeyWithTo) {
          final wfUrutan = item['urutan'];
          pendingUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
          break;
        }
      }
      
      // If not found with 'to', try to match without 'to' (only authorization + authorization_sign)
      // This handles cases where 'to' from document differs from 'to' in dispo
      if (pendingUrutan == null) {
        final currentKeyWithoutTo = '${currentAuthorization.toLowerCase()}_${normalizeAuthSign(currentAuthorizationSign)}';
        for (var item in workflow) {
          final wfAuth = item['authorization']?.toString() ?? '';
          final wfAuthSign = item['authorization_sign']?.toString() ?? '';
          final wfKey = '${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
          
          if (wfKey == currentKeyWithoutTo) {
            final wfUrutan = item['urutan'];
            pendingUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
            break;
          }
        }
      }
      
      // If still not found, try to find by matching authorization without 'to'
      // Search through all workflow steps to find the one that matches current authorization
      if (pendingUrutan == null) {
        final currentAuthKey = '${currentAuthorization.toLowerCase()}_${normalizeAuthSign(currentAuthorizationSign)}';
        for (var item in workflow) {
          final wfAuth = item['authorization']?.toString() ?? '';
          final wfAuthSign = item['authorization_sign']?.toString() ?? '';
          final wfKey = '${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
          
          if (wfKey == currentAuthKey) {
            final wfUrutan = item['urutan'];
            pendingUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
            break;
          }
        }
      }
      
      // If still not found and currentUrutan exists, try currentUrutan and currentUrutan + 1
      if (pendingUrutan == null && currentUrutan != null) {
        // First check if currentUrutan matches
        for (var item in workflow) {
          final wfUrutan = item['urutan'];
          final wfUrutanInt = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
          if (wfUrutanInt == currentUrutan) {
            final wfAuth = item['authorization']?.toString() ?? '';
            final wfAuthSign = item['authorization_sign']?.toString() ?? '';
            final wfKey = '${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
            final currentKey = '${currentAuthorization.toLowerCase()}_${normalizeAuthSign(currentAuthorizationSign)}';
            if (wfKey == currentKey) {
              pendingUrutan = currentUrutan;
              break;
            }
          }
        }
        
        // If not found at currentUrutan, try currentUrutan + 1
        if (pendingUrutan == null) {
          for (var item in workflow) {
            final wfUrutan = item['urutan'];
            final wfUrutanInt = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
            if (wfUrutanInt == currentUrutan + 1) {
              final wfAuth = item['authorization']?.toString() ?? '';
              final wfAuthSign = item['authorization_sign']?.toString() ?? '';
              final wfKey = '${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
              final currentKey = '${currentAuthorization.toLowerCase()}_${normalizeAuthSign(currentAuthorizationSign)}';
              if (wfKey == currentKey) {
                pendingUrutan = currentUrutan + 1;
                break;
              }
            }
          }
        }
      }
      
      // Parse each workflow step
      for (var item in workflow) {
        final name = item['nama']?.toString() ?? '';
        final authorization = item['authorization']?.toString() ?? '';
        final authorizationSign = item['authorization_sign']?.toString() ?? '';
        final voucherAuth = item['voucher_authorization']?.toString() ?? '';
        final voucherAuthSign = item['voucher_authorization_sign']?.toString() ?? '';
        
        // Determine role
        String role;
        String signType;
        
        if (authorizationSign == '-' || authorizationSign.isEmpty || authorizationSign == 'null') {
          // Use voucher authorization if authorization_sign is "-" or empty
          role = voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-'
              ? voucherAuth
              : authorization.isNotEmpty && authorization != '-' && authorization != 'null'
                  ? authorization
                  : '';
          signType = voucherAuthSign.isNotEmpty && voucherAuthSign != 'null' && voucherAuthSign != '-'
              ? voucherAuthSign
              : '';
        } else {
          // Use regular authorization
          role = authorization.isNotEmpty && authorization != 'null'
              ? authorization
              : voucherAuth.isNotEmpty && voucherAuth != 'null'
                  ? voucherAuth
                  : '';
          signType = authorizationSign;
        }
        
        // Format role with sign type
        if (signType.isNotEmpty && signType != 'null' && signType != '-') {
          role = '$role (${signType.toLowerCase()})';
        }
        
        // Determine status based on urutan comparison
        // Only mark as approved if step urutan is BEFORE pending urutan
        // Steps at or after pending urutan should be pending
        final stepUrutan = item['urutan'];
        final stepUrutanInt = stepUrutan is int ? stepUrutan : (stepUrutan is String ? int.tryParse(stepUrutan) : null);
        
        String status;
        if (pendingUrutan != null && stepUrutanInt != null) {
          if (stepUrutanInt < pendingUrutan) {
            status = 'approved'; // Step before pending → completed
          } else {
            status = 'pending'; // Step at or after pending → pending or not started
          }
        } else {
          status = 'pending'; // Default to pending if urutan not available
        }
        
        // Calculate aging
        final aging = dispoTime != null 
            ? DateTime.now().difference(dispoTime).inDays
            : 0;
        
        steps.add(ApprovalStep(
          name: name,
          role: role,
          receivedTime: dispoTime != null 
              ? _formatDateTime(dispoTime)
              : '', // Jangan pakai DateTime.now() — tampilkan hanya dari API
          status: status,
          aging: aging,
        ));
      }
      
      return steps;
    } catch (e) {
      print('Error parsing workflow: $e');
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