class PpabMySubmissionItem {
  final String id;
  final String maker;
  final String department;
  final DateTime? ppabDate;
  final String? budgetYear;
  final bool isDeleted;

  final List<PpabMySubmissionLineItem> items;

  /// Dokumen pendukung name (dipakai untuk endpoint budmgmt-dakung)
  final String? documentName;

  /// Base64 PDF (PPAB)
  final String? filePpabBase64;

  /// Base64 PDF (PR)
  final String? filePrBase64;

  /// Base64 PDF (HPS)
  final String? fileHpsBase64;

  /// Nomor dokumen (mis. 0725/12/2025/PPAB-Opex/RPN/01)
  final String? documentNum;

  /// Workflow JSON string
  final String? workflow;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  final double total;
  final String? description;
  final String? info;

  /// Status dari API (string numeric biasanya: 0/1/2)
  final String? status;
  final String? currentStatus;
  final String? currentAuthorization;
  final String? currentAuthorizationSign;

  /// HPS ID untuk mendapatkan timeline HPS dan pengadaan
  final String? hpsId;

  PpabMySubmissionItem({
    required this.id,
    required this.maker,
    required this.department,
    required this.ppabDate,
    required this.budgetYear,
    required this.isDeleted,
    required this.items,
    required this.documentName,
    required this.filePpabBase64,
    required this.filePrBase64,
    required this.fileHpsBase64,
    required this.documentNum,
    required this.workflow,
    required this.createdAt,
    required this.updatedAt,
    required this.total,
    required this.description,
    required this.info,
    required this.status,
    required this.currentStatus,
    required this.currentAuthorization,
    required this.currentAuthorizationSign,
    this.hpsId,
  });

  factory PpabMySubmissionItem.fromJson(Map<String, dynamic> json) {
    final itemsList = (json['item'] as List<dynamic>?)
            ?.map((e) => PpabMySubmissionLineItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <PpabMySubmissionLineItem>[];

    final createdAt = _parseDateTime(json['created_at']);
    final updatedAt = _parseDateTime(json['updated_at']);
    final ppabDate = _parseDateTime(json['ppab_date']);

    final totalRaw = json['total'];
    final total = totalRaw is num ? totalRaw.toDouble() : double.tryParse(totalRaw?.toString() ?? '') ?? 0.0;

    final isDeletedRaw = json['is_deleted']?.toString().trim();
    final isDeleted = isDeletedRaw == '1' || isDeletedRaw?.toLowerCase() == 'true';

    return PpabMySubmissionItem(
      id: json['id']?.toString() ?? '',
      maker: json['maker']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      ppabDate: ppabDate,
      budgetYear: json['budget_year']?.toString(),
      isDeleted: isDeleted,
      items: itemsList,
      documentName: json['document']?.toString(),
      filePpabBase64: json['file']?.toString(),
      filePrBase64: json['file_pr']?.toString(),
      fileHpsBase64: json['file_hps']?.toString(),
      documentNum: json['document_num']?.toString(),
      workflow: json['workflow']?.toString(),
      createdAt: createdAt,
      updatedAt: updatedAt,
      total: total,
      description: json['description']?.toString(),
      info: json['info']?.toString(),
      status: json['status']?.toString(),
      currentStatus: json['current_status']?.toString(),
      currentAuthorization: json['current_authorization']?.toString(),
      currentAuthorizationSign: json['current_authorization_sign']?.toString(),
      hpsId: json['hps_id']?.toString(),
    );
  }

  static DateTime? _parseDateTime(dynamic value) {
    try {
      if (value == null) return null;
      if (value is String) {
        // "2025-12-17 00:00:00"
        final normalized = value.replaceFirst(' ', 'T');
        return DateTime.tryParse(normalized) ?? DateTime.tryParse(value);
      }
      if (value is Map && value.containsKey('date')) {
        var dateString = value['date']?.toString() ?? '';
        if (dateString.contains('.')) {
          dateString = dateString.split('.').first;
        }
        // "2025-12-16 10:05:12" -> ISO
        final normalized = dateString.replaceFirst(' ', 'T');
        return DateTime.tryParse(normalized) ?? DateTime.tryParse(dateString);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

class PpabMySubmissionLineItem {
  final String id;
  final String jenis;
  final String deskripsi;
  final String satuan;
  final String? anggaranId;
  final String? anggaranUraian;
  final double nominal;
  final double qty;
  final double subtotal;
  final double subtotalTax;
  final String? keterangan;
  final String? pajak;

  PpabMySubmissionLineItem({
    required this.id,
    required this.jenis,
    required this.deskripsi,
    required this.satuan,
    required this.anggaranId,
    required this.anggaranUraian,
    required this.nominal,
    required this.qty,
    required this.subtotal,
    required this.subtotalTax,
    required this.keterangan,
    required this.pajak,
  });

  factory PpabMySubmissionLineItem.fromJson(Map<String, dynamic> json) {
    double _toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '') ?? 0.0;
    }

    return PpabMySubmissionLineItem(
      id: json['id']?.toString() ?? '',
      jenis: json['jenis']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString() ?? '',
      satuan: json['satuan']?.toString() ?? '',
      anggaranId: json['anggaran_id']?.toString(),
      anggaranUraian: json['anggaran_uraian']?.toString(),
      nominal: _toDouble(json['nominal']),
      qty: _toDouble(json['qty']),
      subtotal: _toDouble(json['subtotal']),
      subtotalTax: _toDouble(json['subtotaltax']),
      keterangan: json['keterangan']?.toString(),
      pajak: json['pajak']?.toString(),
    );
  }
}


