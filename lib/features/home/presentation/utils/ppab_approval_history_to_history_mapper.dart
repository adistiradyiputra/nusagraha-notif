import 'dart:convert';
import '../../domain/entities/ppab_need_approval_item.dart';
import '../models/approval_history_models.dart';

class PpabApprovalHistoryToHistoryMapper {
  static ApprovalHistoryItem toApprovalHistoryItem(
      PpabNeedApprovalItem ppabItem) {
    // Parse workflow untuk mendapatkan authorities
    final authorities = _parseWorkflow(
      workflowJson: ppabItem.workflow,
      currentAuthorization:
          (ppabItem.currentAuthorization ?? '').trim().isNotEmpty
              ? (ppabItem.currentAuthorization ?? '').trim()
              : ppabItem.authorization.trim(),
      currentAuthorizationSign:
          (ppabItem.currentAuthorizationSign ?? '').trim().isNotEmpty
              ? (ppabItem.currentAuthorizationSign ?? '').trim()
              : ppabItem.authorizationSign.trim(),
    );
    
    // Determine status dan status text
    ApprovalStatus status;
    String statusText;
    
    // Use current_* fields from API (these represent the real latest step in web),
    // fallback to legacy fields if missing.
    final currentAuth = ((ppabItem.currentAuthorization ?? ppabItem.authorization))
        .toLowerCase()
        .trim();
    final currentAuthSign = ((ppabItem.currentAuthorizationSign ?? ppabItem.authorizationSign))
        .toLowerCase()
        .trim();

    // Check jika dikembalikan
    // Bisa dari status PPAB atau statusHps
    if (ppabItem.status == '0' || 
        ppabItem.statusHps == '0' ||
        currentAuth == 'menerima kembali') {
      status = ApprovalStatus.rejected;
      statusText = 'Dikembalikan';
    } 
    // Check jika disetujui atau proses
    else if (ppabItem.status == '2') {
      final isCurrentTandatanganMenyetujui = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          currentAuth == 'menyetujui';
      final isCurrentArsip = currentAuth == 'arsip';
      // Check jika "Memproses" (bukan ttd) sudah selesai di HPS
      // "Memproses" adalah authorization terakhir sebelum masuk pengadaan
      // Jika authorizationHps adalah "Memproses" dan ada dispoTimeHps (ada updated_at), berarti sudah selesai
      final authorizationHpsLower = (ppabItem.authorizationHps ?? '').toLowerCase().trim();
      final isMemprosesSelesai = 
          authorizationHpsLower == 'memproses' && 
          ppabItem.dispoTimeHps != null; // Ada dispoTimeHps berarti ada updated_at
      
      // Check jika memproses ttd sudah selesai (di PPAB)
      final isMemprosesTtdSelesai = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          (currentAuth == 'memproses' || currentAuth.contains('memproses'));
      
      // Check jika penyusun ttd selesai
      final isPenyusunTtdSelesai = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          (currentAuth == 'penyusun' || currentAuth.contains('penyusun'));
      
      // Status "SELESAI" hanya jika memproses sudah selesai (authorization terakhir)
      // Setelah memproses selesai, baru masuk ke timeline pengadaan
      if (isMemprosesSelesai || isMemprosesTtdSelesai) {
        // Memproses adalah authorization terakhir, jika sudah selesai berarti SELESAI
        status = ApprovalStatus.approved;
        statusText = 'SELESAI';
      } else if (isCurrentTandatanganMenyetujui || isCurrentArsip || isPenyusunTtdSelesai) {
        status = ApprovalStatus.approved;
        // Jika penyusun ttd selesai, tampilkan SELESAI (sama seperti web)
        if (isPenyusunTtdSelesai) {
          statusText = 'SELESAI';
        } else {
          statusText = 'Menunggu Arsip';
        }
      } else {
        status = ApprovalStatus.inProgress;
        // Tampilkan status sebenarnya agar tidak bingung (mis. "Menunggu ttd Menerima PPAB dan PR")
        final authSignText = _getAuthSignText(currentAuthSign);
        final authLabel = currentAuth.isNotEmpty ? currentAuth : ppabItem.authorization;
        statusText = 'Menunggu $authSignText $authLabel';
      }
    } 
    // Check jika proses
    else if (ppabItem.status == '1') {
      // Check jika "Memproses" (bukan ttd) sudah selesai di HPS
      // "Memproses" adalah authorization terakhir sebelum masuk pengadaan
      // Jika authorizationHps adalah "Memproses" dan ada dispoTimeHps (ada updated_at), berarti sudah selesai
      final authorizationHpsLower = (ppabItem.authorizationHps ?? '').toLowerCase().trim();
      final isMemprosesSelesai = 
          authorizationHpsLower == 'memproses' && 
          ppabItem.dispoTimeHps != null; // Ada dispoTimeHps berarti ada updated_at
      
      // Check jika memproses ttd sudah selesai (di PPAB)
      final isMemprosesTtdSelesai = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          (currentAuth == 'memproses' || currentAuth.contains('memproses'));
      
      // Check jika penyusun ttd sudah selesai (ada updated_at di dispo meskipun status masih "1")
      final isPenyusunTtdSelesai = 
          (currentAuthSign == 'tandatangan' || currentAuthSign == 'ttd') &&
          (currentAuth == 'penyusun' || currentAuth.contains('penyusun'));
      
      // Check jika "Menerima PPAB dan PR" sudah selesai (ada updated_at meskipun status masih "1")
      final isMenerimaPpabDanPrSelesai = 
          (currentAuth == 'menerima ppab dan pr' || currentAuth.toLowerCase().contains('menerima ppab dan pr'));
      
      // Status "SELESAI" hanya jika memproses sudah selesai (authorization terakhir)
      // Setelah memproses selesai, baru masuk ke timeline pengadaan
      if (isMemprosesSelesai || isMemprosesTtdSelesai) {
        // Memproses adalah authorization terakhir, jika sudah selesai berarti SELESAI
        status = ApprovalStatus.approved;
        statusText = 'SELESAI';
      } else if (isPenyusunTtdSelesai || isMenerimaPpabDanPrSelesai) {
        // Penyusun ttd atau Menerima PPAB dan PR sudah selesai (ada updated_at di dispo meskipun status masih "1")
        status = ApprovalStatus.approved;
        statusText = 'SELESAI';
      } else {
        // Jika belum selesai, ikuti status terakhir dari item (dikembalikan atau sesuai response)
        // Check apakah statusHps menunjukkan dikembalikan
        if (ppabItem.statusHps == '0') {
          status = ApprovalStatus.rejected;
          statusText = 'Dikembalikan';
        } else {
          status = ApprovalStatus.inProgress;
          // Tampilkan status sebenarnya agar tidak bingung (mis. "Menunggu ttd Menerima PPAB dan PR")
          final authSignText = _getAuthSignText(currentAuthSign);
          final authLabel = currentAuth.isNotEmpty ? currentAuth : ppabItem.authorization;
          statusText = 'Menunggu $authSignText $authLabel';
        }
      }
    } 
    // Status lainnya → Pending
    else {
      status = ApprovalStatus.pending;
      statusText = 'Menunggu';
    }
    
    // Format description for UI section parsing.
    // UI expects lines like:
    // - "Pembuat: <nama>"
    // - "Perihal: <perihal>"
    final makerName = ppabItem.makerName.trim();
    final perihal = ppabItem.description.trim();
    final description = 'Pembuat: ${makerName.isNotEmpty ? makerName : '-'}\n'
        'Perihal: ${perihal.isNotEmpty ? perihal : '-'}';
    
    // Format items - join with semicolon and space
    final itemsText = ppabItem.items.isEmpty
        ? 'Tidak ada item'
        : ppabItem.items
            .map((item) => item.deskripsi)
            .join('; ');
    
    // Use dispoTime as the primary date
    final approvalTime = ppabItem.dispoTime ?? ppabItem.updatedAt ?? ppabItem.createdAt;
    
    final docNum = (ppabItem.documentNum ?? '').trim();

    return ApprovalHistoryItem(
      id: ppabItem.id,
      approvalTime: approvalTime,
      // document_num can be empty string; fallback to "#<id>" to match web list.
      number: docNum.isNotEmpty ? docNum : '#${ppabItem.id}',
      description: description,
      item: itemsText,
      total: ppabItem.total,
      status: status,
      statusText: statusText,
      info: ppabItem.info,
      authorities: authorities,
      // Store files for PPAB
      // file is PPAB PDF (base64), filePr is PR PDF (base64), document is document name for dakung
      sppDocumentName: ppabItem.document, // Document name for dakung API
      sppWorkflow: ppabItem.workflow, // Workflow JSON for timeline
      ppabFileBase64: ppabItem.file, // PPAB PDF base64
      prFileBase64: ppabItem.filePr, // PR PDF base64
      hpsId: ppabItem.hpsId, // HPS ID untuk mendapatkan timeline HPS dan pengadaan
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

  static List<ApprovalAuthority> _parseWorkflow({
    required String workflowJson,
    required String currentAuthorization,
    required String currentAuthorizationSign,
  }) {
    try {
      if (workflowJson.isEmpty) return [];
      final workflowList = json.decode(workflowJson) as List<dynamic>;

      String normalizeSign(String sign) {
        final s = sign.toLowerCase().trim();
        if (s == 'ttd' || s == 'tandatangan') return 'tandatangan';
        if (s == 'paraf') return 'paraf';
        return s;
      }

      final normalizedCurrentAuth = currentAuthorization.toLowerCase().trim();
      final normalizedCurrentSign = normalizeSign(currentAuthorizationSign);

      int? pendingUrutan;
      for (final step in workflowList) {
        final stepMap = step as Map<String, dynamic>;
        final auth = (stepMap['authorization']?.toString() ?? '').toLowerCase().trim();
        final sign = normalizeSign(stepMap['authorization_sign']?.toString() ?? '');
        if (auth == normalizedCurrentAuth && sign == normalizedCurrentSign) {
          final u = stepMap['urutan'];
          pendingUrutan = u is int ? u : int.tryParse(u?.toString() ?? '');
          break;
        }
      }

      // If we can't find pending step, default to include all (best effort).
      final includeUpTo = pendingUrutan;

      final List<ApprovalAuthority> authorities = [];
      for (final step in workflowList) {
        final stepMap = step as Map<String, dynamic>;
        final u = stepMap['urutan'];
        final urutan = u is int ? u : int.tryParse(u?.toString() ?? '') ?? 0;

        // Hide steps after current pending step (matches web timeline behavior)
        if (includeUpTo != null && urutan > includeUpTo) {
          continue;
        }

        final authorization = stepMap['authorization']?.toString() ?? '';
        final authorizationSign = stepMap['authorization_sign']?.toString() ?? '';
        final prAuthorization = stepMap['pr_authorization']?.toString() ?? '';
        final prAuthSign = stepMap['pr_authorization_sign']?.toString();

        // Determine role - prefer PR authorization if available
        String role = prAuthorization.isNotEmpty && prAuthorization != 'null'
            ? prAuthorization
            : authorization;

        // Determine sign type: prefer PR sign if available
        final signType = (prAuthSign != null && prAuthSign.isNotEmpty && prAuthSign != 'null')
            ? prAuthSign
            : authorizationSign;

        // Add sign type if available
        if (signType.isNotEmpty && signType != 'null') {
          role = '$role ($signType)';
        }

        final isCompleted = (includeUpTo != null) ? (urutan < includeUpTo) : false;
        final isPending = (includeUpTo != null) ? (urutan == includeUpTo) : false;

        authorities.add(ApprovalAuthority(
          role: role,
          name: stepMap['nama']?.toString() ?? '',
          // Completed steps are before the pending step
          isCompleted: isCompleted,
          isRejected: false,
          // We don't have per-step timestamps in this API response
          receivedTime: null,
          actionTime: isCompleted ? null : null,
        ));

        // If pendingUrutan is null (can't determine current step), we keep all steps and mark all as pending (best effort).
        if (includeUpTo == null) {
          // nothing else
        } else if (isPending) {
          // pending step should be pending (not completed) even if authorization_sign is "Tandatangan"
          // handled by isCompleted logic above
        }
      }

      return authorities;
    } catch (e) {
      print('Error parsing PPAB workflow: $e');
      return [];
    }
  }
  
  // Get PPAB item from ApprovalHistoryItem (for accessing filePr)
  // This is a helper to access PPAB-specific data
  static PpabNeedApprovalItem? getPpabItem(ApprovalHistoryItem item, List<PpabNeedApprovalItem> ppabItems) {
    try {
      return ppabItems.firstWhere((ppab) => ppab.id == item.id);
    } catch (e) {
      return null;
    }
  }
}

