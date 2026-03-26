class SppNeedApprovalItem {
  final String id;
  final int coaId;
  final String maker;
  final String department;
  final String to;
  final DateTime sppDate;
  final String subject;
  final String description;
  final List<SppItem> items;
  final String accountCat;
  final String? document;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final double total;
  final String location;
  final String? documentNum;
  final String? pbjPjk;
  final String workflow;
  final String dispositionId;
  final String? debitCredit;
  final String? activityType;
  final String makerName;
  final String authorization;
  final String authorizationSign;
  final String status;
  final String? info;
  final DateTime? dispoTime;
  final int? urutan;

  SppNeedApprovalItem({
    required this.id,
    required this.coaId,
    required this.maker,
    required this.department,
    required this.to,
    required this.sppDate,
    required this.subject,
    required this.description,
    required this.items,
    required this.accountCat,
    this.document,
    required this.createdAt,
    required this.createdBy,
    this.updatedAt,
    this.updatedBy,
    required this.total,
    required this.location,
    this.documentNum,
    this.pbjPjk,
    required this.workflow,
    required this.dispositionId,
    this.debitCredit,
    this.activityType,
    required this.makerName,
    required this.authorization,
    required this.authorizationSign,
    required this.status,
    this.info,
    this.dispoTime,
    this.urutan,
  });

  /// Parse tanggal/jam dari API: string (Y-m-d H:i:s) atau object {date: "..."}. Agar tampil sesuai API.
  static DateTime? _parseDateTimeFromApi(dynamic value) {
    if (value == null) return null;
    String dateString;
    if (value is String) {
      dateString = value.trim();
    } else if (value is Map && value.containsKey('date')) {
      dateString = value['date'].toString().trim();
    } else {
      return null;
    }
    if (dateString.isEmpty) return null;
    if (dateString.contains('.')) {
      dateString = dateString.substring(0, dateString.indexOf('.'));
    }
    return DateTime.tryParse(dateString);
  }

  factory SppNeedApprovalItem.fromJson(Map<String, dynamic> json) {
    return SppNeedApprovalItem(
      id: json['id']?.toString() ?? '',
      coaId: json['coa_id'] ?? 0,
      maker: json['maker']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      to: json['to']?.toString() ?? '',
      sppDate: _parseDateTimeFromApi(json['spp_date']) ?? DateTime.now(),
      subject: json['subject']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      items: (json['item'] as List<dynamic>?)
              ?.map((item) => SppItem.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      accountCat: json['account_cat']?.toString() ?? '',
      document: json['document']?.toString(),
      createdAt: _parseDateTimeFromApi(json['created_at']) ?? DateTime.now(),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: _parseDateTimeFromApi(json['updated_at']),
      updatedBy: json['updated_by']?.toString(),
      total: (json['total'] is int)
          ? (json['total'] as int).toDouble()
          : (json['total'] is double)
              ? json['total']
              : double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      location: json['location']?.toString() ?? '',
      documentNum: json['document_num']?.toString(),
      pbjPjk: json['pbj_pjk']?.toString(),
      workflow: json['workflow']?.toString() ?? '',
      dispositionId: json['disposition_id']?.toString() ?? '',
      debitCredit: json['debit_credit']?.toString(),
      activityType: json['activity_type']?.toString(),
      makerName: json['maker_name']?.toString() ?? '',
      authorization: json['authorization']?.toString() ?? '',
      authorizationSign: json['authorization_sign']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      info: json['info']?.toString(),
      dispoTime: _parseDateTimeFromApi(json['dispo_time']),
      urutan: json['urutan'] is int ? json['urutan'] : null,
    );
  }
}

class SppItem {
  final int id;
  final String deskripsi;
  final String coaId;
  final String coa;
  final String nominal;
  final String qty;
  final double subtotal;

  SppItem({
    required this.id,
    required this.deskripsi,
    required this.coaId,
    required this.coa,
    required this.nominal,
    required this.qty,
    required this.subtotal,
  });

  factory SppItem.fromJson(Map<String, dynamic> json) {
    return SppItem(
      id: json['id'] ?? 0,
      deskripsi: json['deskripsi']?.toString() ?? '',
      coaId: json['coa_id']?.toString() ?? '',
      coa: json['coa']?.toString() ?? '',
      nominal: json['nominal']?.toString() ?? '',
      qty: json['qty']?.toString() ?? '',
      subtotal: (json['subtotal'] is int)
          ? (json['subtotal'] as int).toDouble()
          : (json['subtotal'] is double)
              ? json['subtotal']
              : double.tryParse(json['subtotal']?.toString() ?? '0') ?? 0.0,
    );
  }
}

