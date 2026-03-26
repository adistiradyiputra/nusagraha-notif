import 'dart:convert';
import '../../domain/entities/voucher_approval_history_item.dart';
import '../models/approval_history_models.dart';

class VoucherApprovalHistoryToHistoryMapper {
  static ApprovalHistoryItem toApprovalHistoryItem(
      VoucherApprovalHistoryItem voucherItem) {
    // Parse workflow untuk mendapatkan authorities
    // Prioritas: workflow_penerimaan > spp (workflow)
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
    
    final List<ApprovalAuthority> authorities = workflowJson != null && workflowJson.isNotEmpty
        ? _parseWorkflow(workflowJson)
        : <ApprovalAuthority>[];
    
    // Determine status dan status text berdasarkan kondisi:
    ApprovalStatus status;
    String statusText;
    
    // Check jika dikembalikan - prioritas pertama
    final currentAuth = (voucherItem.currentAuthorization ?? '').toLowerCase().trim();
    if (voucherItem.status == '0' || currentAuth == 'menerima kembali') {
      status = ApprovalStatus.rejected; // Dikembalikan
      statusText = 'Dikembalikan';
    } 
    // Check jika disetujui atau proses
    else if (voucherItem.status == '2') {
      // Cek current step
      final currentAuthSign = (voucherItem.currentAuthorizationSign ?? '').toLowerCase().trim();
      
      print('Voucher Approval History Status Check:');
      print('  - status: ${voucherItem.status}');
      print('  - currentAuthorizationSign: ${voucherItem.currentAuthorizationSign}');
      print('  - currentAuthorization: ${voucherItem.currentAuthorization}');
      
      // Disetujui jika current step adalah "Tandatangan Menyetujui" atau "Arsip"
      final isCurrentTandatanganMenyetujui = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          (currentAuth == 'menyetujui' || currentAuth == 'arsip');
      
      if (isCurrentTandatanganMenyetujui || currentAuth == 'arsip' || currentAuth == 'register') {
        print('  → Status: Disetujui (current step is final)');
        status = ApprovalStatus.approved; // Disetujui
        statusText = 'Menunggu Arsip';
      } else {
        // status = '2' tapi current step belum final → masih Proses
        print('  → Status: Proses (current step is not final)');
        status = ApprovalStatus.inProgress; // Proses
        
        // Generate status text based on current authorization
        final authSignText = _getAuthSignText(voucherItem.currentAuthorizationSign ?? '');
        statusText = 'Menunggu $authSignText ${voucherItem.currentAuthorization ?? ''}';
      }
    } 
    // Check jika proses
    else if (voucherItem.status == '1') {
      status = ApprovalStatus.inProgress; // Proses
      final authSignText = _getAuthSignText(voucherItem.currentAuthorizationSign ?? '');
      statusText = 'Menunggu $authSignText ${voucherItem.currentAuthorization ?? ''}';
    } 
    // Status lainnya → Pending
    else {
      status = ApprovalStatus.pending; // Pending
      statusText = 'Menunggu';
    }
    
    // Format description
    final description = voucherItem.description.trim().isNotEmpty
        ? voucherItem.description.trim()
        : voucherItem.activityType ?? '';
    
    // Format items - join with semicolon and space like in web
    final itemsText = voucherItem.itemVoucher.isEmpty
        ? 'Tidak ada item'
        : voucherItem.itemVoucher
            .map((item) => item.deskripsi)
            .join('; ');
    
    // Use createdAt as the primary date
    final approvalTime = voucherItem.createdAt;
    
    // Get info/keterangan - prefer penerimaan_info, fallback to empty
    final info = voucherItem.penerimaanInfo?.trim().isNotEmpty == true
        ? voucherItem.penerimaanInfo
        : null;
    
    // Get file and document:
    // - Dokumen Voucher: dari field 'file' di response (bukan dari spp)
    // - Dokumen Pendukung: dari field 'spp' JSON (karena voucher tidak punya data pendukung sendiri)
    String? fileBase64;
    String? documentName;
    String? documentNum;
    
    // Dokumen Voucher diambil dari field 'file' di response
    fileBase64 = voucherItem.file?.isNotEmpty == true
        ? voucherItem.file
        : voucherItem.penerimaanFile;
    
    // Dokumen Pendukung diambil dari field 'spp' JSON (karena voucher tidak punya data pendukung sendiri)
    if (voucherItem.spp != null && voucherItem.spp!.isNotEmpty) {
      try {
        final sppList = json.decode(voucherItem.spp!) as List<dynamic>;
        if (sppList.isNotEmpty) {
          final sppData = sppList.first as Map<String, dynamic>;
          
          // Extract document (path) untuk dokumen pendukung dari SPP
          documentName = sppData['document']?.toString();
          
          // Extract document_num untuk nomor dokumen
          documentNum = sppData['document_num']?.toString();
        }
      } catch (e) {
        print('Error parsing spp JSON for supporting document: $e');
      }
    }
    
    return ApprovalHistoryItem(
      id: voucherItem.id,
      approvalTime: approvalTime,
      number: documentNum ?? voucherItem.id,
      description: description,
      item: itemsText,
      total: voucherItem.total,
      status: status,
      statusText: statusText,
      info: info,
      authorities: authorities,
      sppFileBase64: fileBase64, // Dokumen Voucher (base64 PDF dari field 'file' di response)
      sppDocumentName: documentName, // Dokumen Pendukung (path dari spp[0].document, karena voucher tidak punya data pendukung sendiri)
      sppWorkflow: workflowJson,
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
      final List<ApprovalAuthority> authorities = [];
      
      for (final step in workflowList) {
        final stepMap = step as Map<String, dynamic>;
        final authorization = stepMap['authorization']?.toString() ?? '';
        final authorizationSign = stepMap['authorization_sign']?.toString() ?? '';
        final voucherAuth = stepMap['voucher_authorization']?.toString() ?? '';
        
        // Determine role - prefer voucher authorization if available
        String role = voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-'
            ? voucherAuth
            : (authorization.isNotEmpty && authorization != 'null' && authorization != '-'
                ? authorization
                : '');
        
        // Add sign type if available
        if (authorizationSign.isNotEmpty && authorizationSign != 'null' && authorizationSign != '-') {
          if (role.isNotEmpty) {
            role = '$role ($authorizationSign)';
          } else {
            role = authorizationSign;
          }
        }
        
        // Determine if completed (simplified - you may need to adjust based on actual status)
        final isCompleted = authorizationSign.isNotEmpty && 
                           authorizationSign != 'null' &&
                           authorizationSign != '-' &&
                           authorizationSign.toLowerCase() != 'pending';
        
        authorities.add(ApprovalAuthority(
          role: role.isNotEmpty ? role : 'Unknown',
          name: stepMap['nama']?.toString() ?? '',
          isCompleted: isCompleted,
          isRejected: false, // You may need to determine this from actual data
        ));
      }
      
      return authorities;
    } catch (e) {
      print('Error parsing voucher workflow: $e');
      return [];
    }
  }
}

