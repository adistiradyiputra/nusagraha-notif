import 'dart:convert';
import '../../domain/entities/spp_approval_history_item.dart';
import '../models/approval_history_models.dart';

class SppApprovalHistoryToHistoryMapper {
  static ApprovalHistoryItem toApprovalHistoryItem(
      SppApprovalHistoryItem sppItem) {
    // Parse workflow untuk mendapatkan authorities
    final authorities = _parseWorkflow(sppItem.workflow);
    
    // Determine status dan status text berdasarkan kondisi:
    // - Ditolak/Dikembalikan: status = '0' ATAU currentStatus = rejected ATAU currentAuthorization = "Menerima kembali"
    //   (alur di-reject/dikembalikan → tidak lanjut ke approval berikutnya, tampil Reject bukan Menunggu)
    // - Disetujui: status = '2' DAN step final sudah completed
    // - Proses: status = '1' ATAU status = '2' tapi current step belum final
    // - Pending: selain itu
    ApprovalStatus status;
    String statusText;
    
    final currentAuth = sppItem.currentAuthorization.toLowerCase().trim();
    final currentStatusNorm = sppItem.currentStatus.toLowerCase().trim();
    final statusStr = sppItem.status.toString().trim();
    final isRejectedByApi = statusStr == '0' ||
        currentStatusNorm == '0' ||
        currentStatusNorm == 'rejected' ||
        currentStatusNorm == 'ditolak';
    // Fallback: bila API tidak set status/current_status tapi isi info dengan kata ditolak/rejected
    final infoNorm = (sppItem.info ?? '').toLowerCase();
    final isRejectedByInfo = infoNorm.contains('ditolak') || infoNorm.contains('rejected');
    
    // Check jika ditolak/dikembalikan - prioritas pertama (alur reject = tampil Reject, bukan Menunggu)
    if (isRejectedByApi || isRejectedByInfo || currentAuth == 'menerima kembali') {
      status = ApprovalStatus.rejected;
      statusText = (currentAuth == 'menerima kembali') ? 'Dikembalikan' : 'Ditolak';
    } 
    // Check jika disetujui atau proses
    else if (sppItem.status == '2') {
      // Cek current step
      final currentAuthSign = sppItem.currentAuthorizationSign.toLowerCase().trim();
      
      print('SPP Approval History Status Check:');
      print('  - status: ${sppItem.status}');
      print('  - currentAuthorizationSign: ${sppItem.currentAuthorizationSign}');
      print('  - currentAuthorization: ${sppItem.currentAuthorization}');
      
      // Disetujui jika:
      // 1. Current step adalah "Tandatangan Menyetujui" (step final approval sudah completed)
      // 2. Current authorization adalah "Arsip" (semua approval sudah selesai, menunggu arsip)
      final isCurrentTandatanganMenyetujui = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          currentAuth == 'menyetujui';
      final isCurrentArsip = currentAuth == 'arsip';
      
      if (isCurrentTandatanganMenyetujui || isCurrentArsip) {
        print('  → Status: Disetujui (current step is final: Tandatangan Menyetujui or Arsip)');
        status = ApprovalStatus.approved; // Disetujui
        statusText = 'Menunggu Arsip';
      } else {
        // status = '2' tapi current step belum final → masih Proses
        // (artinya masih ada step yang pending sebelum step final)
        print('  → Status: Proses (current step is not final)');
        status = ApprovalStatus.inProgress; // Proses
        
        // Generate status text based on current authorization
        final authSignText = _getAuthSignText(sppItem.currentAuthorizationSign);
        statusText = 'Menunggu $authSignText ${sppItem.currentAuthorization}';
      }
    } 
    // Check jika proses
    else if (sppItem.status == '1') {
      status = ApprovalStatus.inProgress; // Proses
      final authSignText = _getAuthSignText(sppItem.currentAuthorizationSign);
      statusText = 'Menunggu $authSignText ${sppItem.currentAuthorization}';
    } 
    // Status lainnya → Pending
    else {
      status = ApprovalStatus.pending; // Pending
      statusText = 'Menunggu';
    }
    
    // Format description
    // For "Permohonan Saya" (My Submissions), only show description field directly
    // For "Riwayat Approval" (Approval History), show "Pembuat: ... Perihal: ..."
    final description = sppItem.description.trim().isNotEmpty
        ? sppItem.description.trim()
        : sppItem.subject.trim();
    
    // Format items - join with semicolon and space like in web
    final itemsText = sppItem.items.isEmpty
        ? 'Tidak ada item'
        : sppItem.items
            .map((item) => item.deskripsi)
            .join('; ');
    
    // Use dispoTime (time from last completed dispo) as the primary date for "Permohonan Saya"
    // This represents the last approval action time
    // If dispoTime is not available, fall back to updatedAt, then createdAt
    final approvalTime = sppItem.dispoTime ?? sppItem.updatedAt ?? sppItem.createdAt;
    
    return ApprovalHistoryItem(
      id: sppItem.id,
      approvalTime: approvalTime,
      number: sppItem.documentNum ?? sppItem.id,
      description: description,
      item: itemsText,
      total: sppItem.total,
      status: status,
      statusText: statusText,
      info: sppItem.info, // Store info/keterangan
      authorities: authorities,
      sppFileBase64: sppItem.file, // Store base64 PDF
      sppDocumentName: sppItem.document, // Store document name for dakung
      sppWorkflow: sppItem.workflow, // Store workflow JSON for timeline
    );
  }
  
  // Helper function to get authorization sign text
  static String _getAuthSignText(String authSign) {
    final normalized = authSign.toLowerCase().trim();
    if (normalized == 'paraf') {
      return 'paraf';
    } else if (normalized == 'ttd' || normalized == 'tandatangan') {
      return 'ttd';
    }
    return authSign;
  }

  static List<ApprovalAuthority> _parseWorkflow(String workflowJson) {
    try {
      final workflowList = json.decode(workflowJson) as List<dynamic>;
      return workflowList.map((step) {
        final stepMap = step as Map<String, dynamic>;
        final authorization = stepMap['authorization']?.toString() ?? '';
        final authorizationSign = stepMap['authorization_sign']?.toString() ?? '';
        final voucherAuth = stepMap['voucher_authorization']?.toString() ?? '';
        
        // Determine role - prefer voucher authorization if available
        String role = voucherAuth.isNotEmpty && voucherAuth != 'null'
            ? voucherAuth
            : authorization;
        
        // Add sign type if available
        if (authorizationSign.isNotEmpty && authorizationSign != 'null') {
          role = '$role ($authorizationSign)';
        }
        
        // Determine if completed (simplified - you may need to adjust based on actual status)
        final isCompleted = authorizationSign.isNotEmpty && 
                           authorizationSign != 'null' &&
                           authorizationSign.toLowerCase() != 'pending';
        
        return ApprovalAuthority(
          role: role,
          name: stepMap['nama']?.toString() ?? '',
          isCompleted: isCompleted,
          isRejected: false, // You may need to determine this from actual data
        );
      }).toList();
    } catch (e) {
      print('Error parsing workflow: $e');
      return [];
    }
  }
}

