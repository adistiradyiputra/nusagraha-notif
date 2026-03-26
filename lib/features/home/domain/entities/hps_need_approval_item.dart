class HpsNeedApprovalItem {
  final String id;
  final String maker;
  final String department;
  final DateTime hpsDate;
  final List<HpsItem> items;
  final String? document; // dokumen pendukung name
  final DateTime createdAt;
  final String createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? documentNum;
  final String workflow; // JSON string
  final String dispositionId;
  final String? file; // base64 PDF HPS
  final double total;
  final String? metode;
  final String description;
  final String? ppabId;
  final int tax;
  final double totalTax;
  final String status; // "1" pending etc
  final String? info;
  final DateTime? dispoTime;
  final String makerName;
  final String namaBagian;
  final String authorization;
  final String authorizationSign;
  final String isDeleted;

  HpsNeedApprovalItem({
    required this.id,
    required this.maker,
    required this.department,
    required this.hpsDate,
    required this.items,
    this.document,
    required this.createdAt,
    required this.createdBy,
    this.updatedAt,
    this.updatedBy,
    this.documentNum,
    required this.workflow,
    required this.dispositionId,
    this.file,
    required this.total,
    this.metode,
    required this.description,
    this.ppabId,
    required this.tax,
    required this.totalTax,
    required this.status,
    this.info,
    this.dispoTime,
    required this.makerName,
    required this.namaBagian,
    required this.authorization,
    required this.authorizationSign,
    required this.isDeleted,
  });

  factory HpsNeedApprovalItem.fromJson(Map<String, dynamic> json) {
    final itemsList = (json['item'] as List<dynamic>?)
            ?.map((e) => HpsItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <HpsItem>[];

    return HpsNeedApprovalItem(
      id: json['id']?.toString() ?? '',
      maker: json['maker']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      hpsDate: _parseDate(json['hps_date']) ?? DateTime.now(),
      items: itemsList,
      document: json['document']?.toString(),
      createdAt: _parseDateTime(json['created_at']) ?? DateTime.now(),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: _parseDateTime(json['updated_at']),
      updatedBy: json['updated_by']?.toString(),
      documentNum: json['document_num']?.toString(),
      workflow: json['workflow']?.toString() ?? '',
      dispositionId: json['disposition_id']?.toString() ?? '',
      file: json['file']?.toString(),
      total: (json['total'] is num)
          ? (json['total'] as num).toDouble()
          : double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      metode: json['metode']?.toString(),
      description: json['description']?.toString() ?? '',
      ppabId: json['ppab_id']?.toString() ?? json['id_ppab']?.toString(),
      tax: json['tax'] is int ? json['tax'] : int.tryParse(json['tax']?.toString() ?? '0') ?? 0,
      totalTax: (json['total_tax'] is num)
          ? (json['total_tax'] as num).toDouble()
          : double.tryParse(json['total_tax']?.toString() ?? '0') ?? 0.0,
      status: json['status']?.toString() ?? '',
      info: json['info']?.toString(),
      dispoTime: _parseDate(json['dispo_time']),
      makerName: json['maker_name']?.toString() ?? '',
      namaBagian: json['nama_bagian']?.toString() ?? '',
      authorization: json['authorization']?.toString() ?? '',
      authorizationSign: json['authorization_sign']?.toString() ?? '',
      isDeleted: json['is_deleted']?.toString() ?? '0',
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      final normalized = value.replaceFirst(' ', 'T');
      return DateTime.tryParse(normalized) ?? DateTime.tryParse(value);
    }
    return null;
  }

  static DateTime? _parseDateTime(dynamic date) {
    if (date == null) return null;
    if (date is String) {
      final normalized = date.replaceFirst(' ', 'T');
      return DateTime.tryParse(normalized) ?? DateTime.tryParse(date);
    } else if (date is Map && date.containsKey('date')) {
      String dateString = date['date'].toString();
      if (dateString.contains('.')) {
        dateString = dateString.split('.').first;
      }
      final normalized = dateString.replaceFirst(' ', 'T');
      return DateTime.tryParse(normalized) ?? DateTime.tryParse(dateString);
    }
    return null;
  }
}

class HpsItem {
  final String id;
  final String deskripsi;
  final String satuan;
  final int qty;
  final double nominal;
  final double subtotal;
  final int tax;
  final double subtotalWithTax;
  final double nominalHps;
  final double subtotalHps;

  HpsItem({
    required this.id,
    required this.deskripsi,
    required this.satuan,
    required this.qty,
    required this.nominal,
    required this.subtotal,
    required this.tax,
    required this.subtotalWithTax,
    required this.nominalHps,
    required this.subtotalHps,
  });

  factory HpsItem.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '0') ?? 0.0;
    }

    int toInt(dynamic v) {
      if (v is int) return v;
      return int.tryParse(v?.toString() ?? '0') ?? 0;
    }

    return HpsItem(
      id: json['id']?.toString() ?? json['item_id']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString() ?? '',
      satuan: json['satuan']?.toString() ?? '',
      qty: toInt(json['qty']),
      nominal: toDouble(json['nominal']),
      subtotal: toDouble(json['subtotal']),
      tax: toInt(json['tax']),
      subtotalWithTax: toDouble(json['subtotal_with_tax']),
      nominalHps: toDouble(json['nominal_hps']),
      subtotalHps: toDouble(json['subtotal_hps']),
    );
  }
}


