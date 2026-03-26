import 'dart:convert';

import '../../domain/entities/ppab_detail_item.dart';
import '../widgets/approval_widget.dart';

/// Build timeline steps for PPAB/PR based on workflow (source of truth),
/// enriched by dispo for received/action times and status.
///
/// This fixes duplicated/incorrect timeline when dispo.urutan is wrong or repeated.
class PpabWorkflowDispoToTimelineMapper {
  static List<ApprovalStep> toApprovalSteps({
    required String workflowJson,
    required List<PpabDisposition> dispo,
  }) {
    if (workflowJson.trim().isEmpty) return [];

    final workflowList = json.decode(workflowJson) as List<dynamic>;
    if (workflowList.isEmpty) return [];

    // Normalize helper
    String normalizeAuthSign(String sign) {
      final s = sign.toLowerCase().trim();
      if (s == 'ttd' || s == 'tandatangan') return 'tandatangan';
      if (s == 'paraf') return 'paraf';
      return s;
    }

    String normalizeAuth(String auth) => auth.toLowerCase().trim();

    // Build dispo map keyed by workflow match key; keep the latest per key.
    // Important: some backends send odd updated_at for pending records; we prioritize
    // effective time = max(createdAt, updatedAt) and prefer pending when tie.
    final Map<String, PpabDisposition> dispoByKey = {};
    for (final d in dispo) {
      final key = '${d.to}_${normalizeAuth(d.authorization)}_${normalizeAuthSign(d.authorizationSign)}';
      final existing = dispoByKey[key];
      if (existing == null) {
        dispoByKey[key] = d;
        continue;
      }
      DateTime effectiveTime(PpabDisposition x) {
        final u = x.updatedAt;
        if (u != null && u.isAfter(x.createdAt)) return u;
        return x.createdAt;
      }

      final existingTime = effectiveTime(existing);
      final newTime = effectiveTime(d);
      if (newTime.isAfter(existingTime)) {
        dispoByKey[key] = d;
      } else if (newTime.isAtSameMomentAs(existingTime)) {
        // Prefer pending record for the same step if times collide
        if (existing.status != '1' && d.status == '1') {
          dispoByKey[key] = d;
        }
      }
    }

    // Helper: format role like web "Paraf Diajukan PPAB, Tandatangan Pemohon PR"
    // Juga bisa menggunakan dispo sebagai fallback jika workflow tidak memiliki authorization
    String formatRole(Map<String, dynamic> wf, PpabDisposition? matchedDispo) {
      final ppabAuth = (wf['authorization']?.toString() ?? '').trim();
      final ppabSign = (wf['authorization_sign']?.toString() ?? '').trim();
      final prAuth = (wf['pr_authorization']?.toString() ?? '').trim();
      final prSign = (wf['pr_authorization_sign']?.toString() ?? '').trim();

      final parts = <String>[];
      if (ppabAuth.isNotEmpty && ppabAuth != 'null') {
        if (ppabSign.isNotEmpty && ppabSign != 'null') {
          parts.add('$ppabSign $ppabAuth PPAB');
        } else {
          parts.add('$ppabAuth PPAB');
        }
      }
      if (prAuth.isNotEmpty && prAuth != 'null') {
        if (prSign.isNotEmpty && prSign != 'null') {
          parts.add('$prSign $prAuth PR');
        } else {
          parts.add('$prAuth PR');
        }
      }
      
      // Jika tidak ada authorization di workflow, coba ambil dari dispo sebagai fallback
      if (parts.isEmpty && matchedDispo != null) {
        final dispoAuth = matchedDispo.authorization.trim();
        final dispoSign = matchedDispo.authorizationSign.trim();
        if (dispoAuth.isNotEmpty) {
          if (dispoSign.isNotEmpty) {
            parts.add('$dispoSign $dispoAuth PPAB');
          } else {
            parts.add('$dispoAuth PPAB');
          }
        }
      }
      
      // Pastikan tidak return '-' (strip) - gunakan fallback yang lebih informatif
      if (parts.isEmpty) {
        return 'PPAB';
      }
      return parts.join(', ');
    }

    String formatDateTime(DateTime dateTime) {
      return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
          '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
    }

    // Sort workflow by urutan
    final sortedWorkflow = [...workflowList];
    sortedWorkflow.sort((a, b) {
      final am = a as Map<String, dynamic>;
      final bm = b as Map<String, dynamic>;
      final au = am['urutan'];
      final bu = bm['urutan'];
      final aInt = au is int ? au : int.tryParse(au?.toString() ?? '') ?? 0;
      final bInt = bu is int ? bu : int.tryParse(bu?.toString() ?? '') ?? 0;
      return aInt.compareTo(bInt);
    });

    // Filter out "Menerima PPAB dan PR" dan "Penyusun PPAB" dari timeline
    // Timeline PPAB & PR hanya sampai "Diketahui Pelaksanaannya" (Yabani)
    final filteredWorkflow = sortedWorkflow.where((step) {
      final wf = step as Map<String, dynamic>;
      final stepAuth = (wf['authorization']?.toString() ?? '').trim();
      final normalizedAuth = normalizeAuth(stepAuth);
      // Exclude "Menerima PPAB dan PR" (dengan berbagai variasi penulisan) dari PPAB & PR timeline
      if (normalizedAuth == 'menerima ppab dan pr' || 
          normalizedAuth.contains('menerima ppab') && normalizedAuth.contains('pr')) {
        return false;
      }
      // Exclude "Penyusun" dari PPAB & PR timeline
      if (normalizedAuth == 'penyusun' || normalizedAuth.contains('penyusun')) {
        return false;
      }
      return true;
    }).toList();

    // Build timeline steps with matched dispo
    // Store steps with their order info for sorting
    // Timeline PPAB & PR hanya sampai "Diketahui Pelaksanaannya" (Yabani) - step terakhir yang completed
    final stepsWithOrder = <({ApprovalStep step, int? urutan, DateTime createdAt})>[];
    
    for (final step in filteredWorkflow) {
      final wf = step as Map<String, dynamic>;
      final stepTo = (wf['to']?.toString() ?? '').trim();
      final stepAuth = (wf['authorization']?.toString() ?? '').trim();
      final stepSign = (wf['authorization_sign']?.toString() ?? '').trim();
      final wfKey = '${stepTo}_${normalizeAuth(stepAuth)}_${normalizeAuthSign(stepSign)}';

      final matchedDispo = dispoByKey[wfKey];

      // Determine status:
      // - if dispo exists: status from dispo.status
      // - else: pending (not started yet)
      String status;
      DateTime? received;
      DateTime? action;
      int aging = 0;

      if (matchedDispo != null) {
        received = matchedDispo.createdAt;
        
        // Special case: Jika penyusun dengan ttd sudah ada updated_at, 
        // berarti sudah selesai meskipun status masih "1"
        final isPenyusunTtd = normalizeAuth(stepAuth) == 'penyusun' && 
            (normalizeAuthSign(stepSign) == 'tandatangan' || normalizeAuthSign(stepSign) == 'ttd');
        
        // Special case: "Menerima PPAB dan PR" akan selalu status "1", 
        // tapi jika ada updated_at berarti sudah selesai PPAB
        final isMenerimaPpabDanPr = normalizeAuth(stepAuth) == 'menerima ppab dan pr';
        
        if (matchedDispo.status == '2') {
          status = 'approved';
          action = matchedDispo.updatedAt;
        } else if (matchedDispo.status == '0') {
          status = 'rejected';
          action = matchedDispo.updatedAt;
        } else if (isPenyusunTtd && matchedDispo.updatedAt != null) {
          // Penyusun ttd sudah ada updated_at, berarti sudah selesai
          status = 'approved';
          action = matchedDispo.updatedAt;
        } else if (isMenerimaPpabDanPr && matchedDispo.updatedAt != null) {
          // Menerima PPAB dan PR sudah ada updated_at, berarti sudah selesai PPAB
          // Status "done" untuk menampilkan badge "Done" di timeline
          status = 'done';
          action = matchedDispo.updatedAt;
        } else {
          status = 'pending';
          action = null;
        }
        
        aging = action != null
            ? action.difference(received).inDays
            : DateTime.now().difference(received).inDays;
      } else {
        status = 'pending';
      }

      final name = (wf['nama']?.toString() ?? '').trim();
      
      // Skip step yang tidak memiliki matchedDispo untuk menghindari data kosong/strip
      // Hanya tampilkan step yang sudah ada di dispo (sudah ada aktivitas)
      if (matchedDispo == null) {
        continue;
      }

      final approvalStep = ApprovalStep(
        name: name,
        role: formatRole(wf, matchedDispo),
        receivedTime: received != null ? formatDateTime(received) : '',
        actionTime: action != null ? formatDateTime(action) : null,
        status: status,
        aging: aging,
        remarks: matchedDispo.info,
      );
      
      stepsWithOrder.add((
        step: approvalStep,
        urutan: matchedDispo.urutan,
        createdAt: matchedDispo.createdAt,
      ));
      
      // Stop setelah "Diketahui Pelaksanaannya" yang sudah completed (status approved)
      // Ini memastikan timeline hanya sampai Yabani, tidak menampilkan step setelahnya
      final isDiketahuiPelaksanaannya = normalizeAuth(stepAuth) == 'diketahui pelaksanaannya' ||
          normalizeAuth(stepAuth).contains('diketahui pelaksanaannya');
      if (isDiketahuiPelaksanaannya && status == 'approved') {
        // Setelah Yabani (Diketahui Pelaksanaannya) yang sudah approved, stop
        break;
      }
    }

    // Sort timeline steps berdasarkan created_at terlebih dahulu, lalu urutan sebagai fallback
    // Ini memastikan urutan timeline sesuai dengan waktu sebenarnya dari dispo
    stepsWithOrder.sort((a, b) {
      // Prioritaskan created_at untuk menentukan urutan yang benar
      final timeCompare = a.createdAt.compareTo(b.createdAt);
      if (timeCompare != 0) {
        return timeCompare;
      }
      
      // Jika created_at sama, gunakan urutan sebagai fallback
      if (a.urutan != null && b.urutan != null) {
        return a.urutan!.compareTo(b.urutan!);
      }
      
      return 0;
    });

    // Extract sorted steps
    return stepsWithOrder.map((item) => item.step).toList();
  }
}


