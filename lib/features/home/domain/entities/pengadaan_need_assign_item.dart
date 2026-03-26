class PengadaanNeedAssignItem {
  final String id;
  final String dispositionId; // `disposition_id`
  final DateTime? hpsDate;
  final List<PengadaanNeedAssignLineItem> items;

  // documents
  final String? fileHpsBase64; // `file`
  final String? filePrBase64; // `file_pr`
  final String? dakung; // supporting docs filename
  final String? ppabId;
  final String? ppabDocumentNum;

  // meta
  final String description;
  final String? metode;
  final double total;
  final double tax;
  final double totalTax;
  final String? puslit;
  final String? namaBagian;
  final String makerName;

  // workflow
  final String workflow; // JSON string
  final String? currentAuthorization;
  final String? currentAuthorizationSign;
  final String status; // e.g. "1"

  // times
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? dispoTime;

  PengadaanNeedAssignItem({
    required this.id,
    required this.dispositionId,
    required this.hpsDate,
    required this.items,
    required this.fileHpsBase64,
    required this.filePrBase64,
    required this.dakung,
    required this.ppabId,
    required this.ppabDocumentNum,
    required this.description,
    required this.metode,
    required this.total,
    required this.tax,
    required this.totalTax,
    required this.puslit,
    required this.namaBagian,
    required this.makerName,
    required this.workflow,
    required this.currentAuthorization,
    required this.currentAuthorizationSign,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.dispoTime,
  });

  factory PengadaanNeedAssignItem.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '0') ?? 0.0;
    }

    DateTime? parseDate(dynamic value) {
      if (value == null) return null;
      if (value is String) {
        final normalized = value.replaceFirst(' ', 'T');
        return DateTime.tryParse(normalized) ?? DateTime.tryParse(value);
      }
      if (value is Map && value.containsKey('date')) {
        var s = value['date']?.toString() ?? '';
        if (s.contains('.')) s = s.split('.').first;
        final normalized = s.replaceFirst(' ', 'T');
        return DateTime.tryParse(normalized) ?? DateTime.tryParse(s);
      }
      return null;
    }

    return PengadaanNeedAssignItem(
      id: json['id']?.toString() ?? '',
      dispositionId: json['disposition_id']?.toString() ?? '',
      hpsDate: parseDate(json['hps_date']),
      items: ((json['item'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => PengadaanNeedAssignLineItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      fileHpsBase64: json['file']?.toString(),
      filePrBase64: json['file_pr']?.toString(),
      dakung: json['dakung']?.toString(),
      ppabId: (json['ppab_id']?.toString() ?? json['id_ppab']?.toString()),
      ppabDocumentNum: json['ppab_document_num']?.toString(),
      description: json['description']?.toString() ?? '',
      metode: json['metode']?.toString(),
      total: toDouble(json['total']),
      tax: toDouble(json['tax']),
      totalTax: toDouble(json['total_tax']),
      puslit: json['puslit']?.toString(),
      namaBagian: json['nama_bagian']?.toString(),
      makerName: json['maker_name']?.toString() ?? '',
      workflow: json['workflow']?.toString() ?? '',
      currentAuthorization: json['authorization']?.toString(),
      currentAuthorizationSign: json['authorization_sign']?.toString(),
      status: json['status']?.toString() ?? '',
      createdAt: parseDate(json['created_at']),
      updatedAt: parseDate(json['updated_at']),
      dispoTime: parseDate(json['dispo_time']),
    );
  }
}

class PengadaanNeedAssignLineItem {
  final String id;
  final String deskripsi;
  final String? satuan;
  final double? qty;
  final double? nominal;
  final double? subtotal;

  PengadaanNeedAssignLineItem({
    required this.id,
    required this.deskripsi,
    required this.satuan,
    required this.qty,
    required this.nominal,
    required this.subtotal,
  });

  factory PengadaanNeedAssignLineItem.fromJson(Map<String, dynamic> json) {
    double? toDoubleOrNull(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return PengadaanNeedAssignLineItem(
      id: json['id']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString() ?? '',
      satuan: json['satuan']?.toString(),
      qty: toDoubleOrNull(json['qty']),
      nominal: toDoubleOrNull(json['nominal']),
      subtotal: toDoubleOrNull(json['subtotal']),
    );
  }
}


