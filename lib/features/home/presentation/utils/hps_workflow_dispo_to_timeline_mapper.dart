import 'dart:convert';

import '../../domain/entities/hps_detail_item.dart';
import '../widgets/approval_widget.dart';

class HpsWorkflowDispoToTimelineMapper {
  static List<ApprovalStep> toApprovalSteps({
    required String workflowJson,
    required List<HpsDisposition> dispo,
  }) {
    try {
      if (workflowJson.trim().isEmpty) return [];

      final workflowList = json.decode(workflowJson) as List<dynamic>;
      if (workflowList.isEmpty) return [];

      String normalizeAuthSign(String sign) {
        final s = sign.toLowerCase().trim();
        if (s == 'ttd' || s == 'tandatangan') return 'tandatangan';
        if (s == 'paraf') return 'paraf';
        return s;
      }

      String normalizeAuth(String auth) => auth.toLowerCase().trim();

      // key: to + hps_authorization + hps_authorization_sign
      String wfKey(Map<String, dynamic> wf) {
        final to = (wf['to']?.toString() ?? '').trim();
        final auth = (wf['hps_authorization']?.toString() ?? '').trim();
        final sign = (wf['hps_authorization_sign']?.toString() ?? '').trim();
        return '${to}_${normalizeAuth(auth)}_${normalizeAuthSign(sign)}';
      }

      String dispoKey(HpsDisposition d) {
        return '${d.to}_${normalizeAuth(d.authorization)}_${normalizeAuthSign(d.authorizationSign)}';
      }

      DateTime effectiveTime(HpsDisposition d) {
        final u = d.updatedAt;
        if (u != null && u.isAfter(d.createdAt)) return u;
        return d.createdAt;
      }

      final Map<String, HpsDisposition> dispoByKey = {};
      for (final d in dispo) {
        final key = dispoKey(d);
        final existing = dispoByKey[key];
        if (existing == null) {
          dispoByKey[key] = d;
          continue;
        }
        final tOld = effectiveTime(existing);
        final tNew = effectiveTime(d);
        if (tNew.isAfter(tOld)) {
          dispoByKey[key] = d;
        } else if (tNew.isAtSameMomentAs(tOld)) {
          if (existing.status != '1' && d.status == '1') {
            dispoByKey[key] = d;
          }
        }
      }

      String formatRole(Map<String, dynamic> wf) {
        final auth = (wf['hps_authorization']?.toString() ?? '').trim();
        final sign = (wf['hps_authorization_sign']?.toString() ?? '').trim();
        if (auth.isEmpty || auth == 'null') return '-';
        if (sign.isEmpty || sign == 'null') return '$auth HPS';
        return '$sign $auth HPS';
      }

      String formatDateTime(DateTime dt) {
        return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
      }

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

      // Filter hanya step dengan hps_authorization yang ada, bukan "Memproses", bukan "Menerima PPAB, PR dan HPS", bukan "Assign"
      // Timeline HPS menampilkan: Penyusun, Mengetahui, Menyetujui (sampai TTD Menyetujui saja)
      // Setelah Menyetujui → masuk Timeline Pengadaan (Assign, Memproses, dll)
      final hpsSteps = sortedWorkflow.where((step) {
        final wf = step as Map<String, dynamic>;
        final auth = (wf['hps_authorization']?.toString() ?? '').trim().toLowerCase();
        if (auth.isEmpty || auth == 'null') return false;
        if (auth == 'memproses') return false;
        if (auth == 'assign') return false;
        if (auth.contains('menerima ppab') || auth.contains('menerima ppab, pr dan hps')) return false;
        return true;
      }).toList();

      // Build timeline steps dengan logika stop setelah "Menyetujui" (ttd) yang sudah approved
      final timelineSteps = <ApprovalStep>[];
      bool shouldStop = false;
      
      for (final step in hpsSteps) {
        if (shouldStop) break;
        
        final wf = step as Map<String, dynamic>;
        final key = wfKey(wf);
        final matched = dispoByKey[key];

        String status = 'pending';
        DateTime? received;
        DateTime? action;
        int aging = 0;

        if (matched != null) {
          if (matched.status == '2') {
            status = 'approved';
          } else if (matched.status == '0') {
            status = 'rejected';
          } else {
            status = 'pending';
          }
          received = matched.createdAt;
          action = (matched.status == '2' || matched.status == '0') ? matched.updatedAt : null;
          aging = action != null ? action.difference(received).inDays : DateTime.now().difference(received).inDays;
        }

        final approvalStep = ApprovalStep(
          name: (wf['nama']?.toString() ?? '').trim(),
          role: formatRole(wf),
          receivedTime: received != null ? formatDateTime(received) : '',
          actionTime: action != null ? formatDateTime(action) : null,
          status: status,
          aging: aging,
          remarks: matched?.info,
        );
        
        timelineSteps.add(approvalStep);
        
        // Stop setelah "Menyetujui" (ttd) yang sudah approved
        // Setelah ini, semua step masuk ke timeline Pengadaan
        final stepAuth = (wf['hps_authorization']?.toString() ?? '').trim().toLowerCase();
        final stepSign = (wf['hps_authorization_sign']?.toString() ?? '').trim().toLowerCase();
        final isMenyetujuiTtd = stepAuth == 'menyetujui' && 
            (stepSign == 'ttd' || stepSign == 'tandatangan');
        
        if (isMenyetujuiTtd && status == 'approved' && matched != null) {
          shouldStop = true;
        }
      }
      
      return timelineSteps;
    } catch (e) {
      // Jika terjadi error saat parsing atau mapping, return empty list
      // Error akan ditangani di UI dengan menampilkan "Data HPS belum ada"
      return [];
    }
  }

  /// Build timeline steps untuk Pengadaan.
  /// Timeline pengadaan = semua step SETELAH TTD "Menyetujui" HPS:
  /// - authorization "Assign" (Fera, Giftso, ...)
  /// - authorization "Memproses" (Sutrisno, Amri, ...)
  /// - authorization "Menerima PPAB, PR dan HPS" (Fera, ...)
  /// Dibangun dari dispo (bukan workflow) dan diurutkan menurut created_at.
  static List<ApprovalStep> toPengadaanTimelineSteps({
    required String workflowJson,
    required List<HpsDisposition> dispo,
  }) {
    try {
      String normalizeAuth(String auth) => auth.toLowerCase().trim();

      String formatDateTime(DateTime dt) {
        return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
      }

      // Cari step "Menyetujui" (ttd) untuk menentukan batas awal timeline Pengadaan
      // Timeline Pengadaan = semua step SETELAH "Menyetujui" HPS yang sudah approved
      HpsDisposition? menyetujuiDispo;
      for (final d in dispo) {
        final a = normalizeAuth(d.authorization);
        final sign = normalizeAuth(d.authorizationSign);
        if (a == 'menyetujui' && (sign == 'ttd' || sign == 'tandatangan') && d.status == '2') {
          menyetujuiDispo = d;
          break;
        }
      }

      // Ambil dispo dengan authorization "Assign", "Memproses", atau "Menerima PPAB, PR dan HPS"
      // Hanya yang created_at SETELAH "Menyetujui" HPS
      final pengadaanDispo = dispo.where((d) {
        final a = normalizeAuth(d.authorization);
        final isPengadaanAuth = a == 'assign' ||
            a == 'memproses' ||
            a == 'menerima ppab, pr dan hps' ||
            (a.contains('menerima ppab') && a.contains('hps'));
        
        // Jika ada "Menyetujui" HPS, hanya ambil step yang created_at SETELAH atau SAMA DENGAN updated_at "Menyetujui"
        // Ini memastikan semua step setelah "Menyetujui" terambil, termasuk yang created_at sama dengan updated_at "Menyetujui"
        if (menyetujuiDispo != null && menyetujuiDispo.updatedAt != null) {
          return isPengadaanAuth && (d.createdAt.isAfter(menyetujuiDispo.updatedAt!) || 
              d.createdAt.isAtSameMomentAs(menyetujuiDispo.updatedAt!));
        }
        
        // Jika tidak ada "Menyetujui", ambil semua step dengan authorization tersebut
        return isPengadaanAuth;
      }).toList();

      // Urutkan menurut created_at (Sutrisno → Amri → Fera)
      pengadaanDispo.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      return pengadaanDispo.map((d) {
        String status = 'pending';
        DateTime? action;
        
        if (d.status == '2') {
          status = 'approved';
          action = d.updatedAt;
        } else if (d.status == '0') {
          status = 'rejected';
          action = d.updatedAt;
        } else if (d.status == '1') {
          // Special case: "Memproses" dengan status "1" tapi ada updated_at berarti sudah selesai
          // Tampilkan sebagai approved (checklist hijau), bukan pending
          final isMemproses = normalizeAuth(d.authorization) == 'memproses';
          if (isMemproses && d.updatedAt != null) {
            status = 'approved';
            action = d.updatedAt;
          } else {
            status = 'pending';
            action = null;
          }
        }
        
        final received = d.createdAt;
        final aging = action != null
            ? action.difference(received).inDays
            : DateTime.now().difference(received).inDays;

        final auth = d.authorization.trim();
        // Format role sesuai web: "Assign", "Memproses", atau "Menerima PPAB, PR dan HPS"
        // Tidak perlu tambahkan "Pengadaan" di belakang
        final role = auth.isEmpty ? 'Pengadaan' : auth;

        return ApprovalStep(
          name: (d.nama ?? '').trim(),
          role: role,
          receivedTime: formatDateTime(received),
          actionTime: action != null ? formatDateTime(action) : null,
          status: status,
          aging: aging,
          remarks: d.info,
        );
      }).toList();
    } catch (e) {
      // Jika terjadi error saat parsing atau mapping, return empty list
      // Error akan ditangani di UI dengan menampilkan "Data HPS belum ada"
      return [];
    }
  }
}


