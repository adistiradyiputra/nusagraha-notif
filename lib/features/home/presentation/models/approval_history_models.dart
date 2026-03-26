class ApprovalHistoryItem {
  final String id;
  final DateTime approvalTime;
  final String number;
  final String description;
  final String item;
  final double total;
  final List<ApprovalAuthority> authorities;
  final ApprovalStatus status;
  final String? statusText; // Detailed status text like "Menunggu paraf Menyetujui"
  final String? info; // Info/keterangan dari API (untuk status dikembalikan)
  // SPP specific fields
  final String? sppFileBase64; // PDF base64 from response
  final String? sppDocumentName; // Document name for dakung API
  final String? sppWorkflow; // Workflow JSON for timeline
  // PPAB/PR specific fields
  final String? ppabFileBase64; // PPAB PDF base64 from response
  final String? prFileBase64; // PR PDF base64 from response (file_pr)
  final String? hpsFileBase64; // HPS PDF base64 from response (file_hps)
  final String? hpsId; // HPS ID untuk mendapatkan timeline HPS dan pengadaan

  ApprovalHistoryItem({
    required this.id,
    required this.approvalTime,
    required this.number,
    required this.description,
    required this.item,
    required this.total,
    required this.authorities,
    required this.status,
    this.statusText,
    this.info,
    this.sppFileBase64,
    this.sppDocumentName,
    this.sppWorkflow,
    this.ppabFileBase64,
    this.prFileBase64,
    this.hpsFileBase64,
    this.hpsId,
  });
}

class ApprovalAuthority {
  final String role;
  final String name;
  final bool isCompleted;
  final bool isRejected;
  final DateTime? receivedTime;
  final DateTime? actionTime;

  ApprovalAuthority({
    required this.role,
    required this.name,
    this.isCompleted = false,
    this.isRejected = false,
    this.receivedTime,
    this.actionTime,
  });
}

enum ApprovalStatus {
  pending,
  approved,
  rejected,
  inProgress,
}
