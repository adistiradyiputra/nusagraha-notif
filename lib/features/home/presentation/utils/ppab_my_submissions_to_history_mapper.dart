import '../models/approval_history_models.dart';
import '../../domain/entities/ppab_my_submission_item.dart';

class PpabMySubmissionsToHistoryMapper {
  static ApprovalHistoryItem toApprovalHistoryItem(PpabMySubmissionItem item) {
    final statusInfo = _mapStatus(
      status: item.status,
      currentStatus: item.currentStatus,
      currentAuthorization: item.currentAuthorization,
      currentAuthorizationSign: item.currentAuthorizationSign,
    );

    final itemsText = item.items.isEmpty
        ? 'Tidak ada item'
        : item.items.map((e) => e.deskripsi).where((s) => s.trim().isNotEmpty).join('; ');

    final approvalTime = item.updatedAt ?? item.createdAt ?? item.ppabDate ?? DateTime.now();

    return ApprovalHistoryItem(
      id: item.id,
      approvalTime: approvalTime,
      number: (item.documentNum != null && item.documentNum!.trim().isNotEmpty)
          ? item.documentNum!.trim()
          : item.id,
      description: (item.description ?? '').trim().isNotEmpty
          ? (item.description ?? '').trim()
          : '-',
      item: itemsText,
      total: item.total,
      status: statusInfo.status,
      statusText: statusInfo.statusText,
      info: item.info,
      authorities: const <ApprovalAuthority>[],
      // PDF / dokumen:
      // - PR & PPAB viewer butuh base64 di field khusus + dokumen pendukung name di sppDocumentName (dipakai ulang)
      ppabFileBase64: item.filePpabBase64,
      prFileBase64: item.filePrBase64,
      hpsFileBase64: item.fileHpsBase64,
      sppDocumentName: item.documentName,
      sppWorkflow: item.workflow,
      hpsId: item.hpsId,
    );
  }

  static _StatusMapping _mapStatus({
    required String? status,
    required String? currentStatus,
    required String? currentAuthorization,
    required String? currentAuthorizationSign,
  }) {
    final s = (status ?? '').trim();
    final cs = (currentStatus ?? '').trim();
    final ca = (currentAuthorization ?? '').trim();
    final caLower = ca.toLowerCase();

    // Dikembalikan / rejected
    if (s == '0' || cs == '0' || caLower.contains('dikembalikan') || caLower.contains('menerima kembali')) {
      return const _StatusMapping(status: ApprovalStatus.rejected, statusText: 'Dikembalikan');
    }

    // Completed / approved (heuristic)
    final isFinal =
        caLower.contains('arsip') || caLower.contains('selesai') || caLower.contains('final');
    
    // Check jika memproses ttd selesai atau penyusun ttd selesai
    // - memproses dengan ttd dan sudah selesai
    // - penyusun dengan ttd dan sudah selesai (penyusun PPAB sudah approve)
    // - Menerima PPAB dan PR sudah selesai (ada updated_at meskipun status masih "1")
    final currentAuthSignLower = (currentAuthorizationSign ?? '').toLowerCase().trim();
    final isMemprosesTtdSelesai = 
        (currentAuthSignLower == 'tandatangan' || currentAuthSignLower == 'ttd') &&
        (caLower.contains('memproses') || caLower == 'memproses');
    final isPenyusunTtdSelesai = 
        (currentAuthSignLower == 'tandatangan' || currentAuthSignLower == 'ttd') &&
        (caLower.contains('penyusun') || caLower == 'penyusun');
    final isMenerimaPpabDanPrSelesai = 
        caLower.contains('menerima ppab dan pr') || caLower == 'menerima ppab dan pr';
    
    if ((cs == '2' || (s == '2' && isFinal))) {
      // Jika memproses ttd selesai, penyusun ttd selesai, atau Menerima PPAB dan PR selesai, tampilkan SELESAI (sama seperti web)
      if (isMemprosesTtdSelesai || isPenyusunTtdSelesai || isMenerimaPpabDanPrSelesai) {
        return const _StatusMapping(status: ApprovalStatus.approved, statusText: 'SELESAI');
      }
      return const _StatusMapping(status: ApprovalStatus.approved, statusText: 'Selesai');
    }

    // In progress (most common for submissions)
    // Tapi jika sudah sampai memproses ttd, penyusun ttd, atau Menerima PPAB dan PR selesai, tampilkan SELESAI
    if (cs == '1' || s == '1' || s == '2') {
      // Jika sudah sampai memproses ttd, penyusun ttd, atau Menerima PPAB dan PR selesai, tampilkan SELESAI
      if (isMemprosesTtdSelesai || isPenyusunTtdSelesai || isMenerimaPpabDanPrSelesai) {
        return const _StatusMapping(status: ApprovalStatus.approved, statusText: 'SELESAI');
      }
      
      final sign = (currentAuthorizationSign ?? '').trim();
      final signText = sign.isNotEmpty ? _normalizeSign(sign) : '';
      final waitText = ca.isNotEmpty
          ? (signText.isNotEmpty ? 'Menunggu $signText $ca' : 'Menunggu $ca')
          : 'Diproses';
      return _StatusMapping(status: ApprovalStatus.inProgress, statusText: waitText);
    }

    return const _StatusMapping(status: ApprovalStatus.pending, statusText: 'Menunggu');
  }

  static String _normalizeSign(String sign) {
    final normalized = sign.toLowerCase().trim();
    if (normalized == 'paraf') return 'paraf';
    if (normalized == 'ttd' || normalized == 'tandatangan') return 'ttd';
    return sign;
  }
}

class _StatusMapping {
  final ApprovalStatus status;
  final String statusText;

  const _StatusMapping({
    required this.status,
    required this.statusText,
  });
}


