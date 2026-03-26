class HpsApprovalHistoryItem {
  final String id;
  final DateTime hpsDate;
  final List<HpsApprovalHistoryLineItem> items;
  final String? documentNum;
  final String workflow; // JSON string
  final String description;
  final double total;
  final String? metode;
  final String status; // "2" approved, "0" rejected, etc
  final String authorization;
  final String authorizationSign;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? dispoTime;
  final String? currentStatus; // "1" pending, "0" rejected, etc
  final String? currentAuthorization;
  final String? currentAuthorizationSign;
  final String makerName;
  final String? ppabMakerName;
  final String namaBagian;
  final String? document; // dokumen pendukung HPS name
  final String? file; // base64 pdf HPS
  final String? dakung; // dokumen pendukung (budmgmt-dakung)
  final String? documentPengadaan; // dokumen pengadaan (budmgmt-dakung)
  final String? statusPengadaan;
  final DateTime? tglProsesPengadaan;
  final DateTime? tglSelesaiPengadaan;
  final String? ppabId;

  HpsApprovalHistoryItem({
    required this.id,
    required this.hpsDate,
    required this.items,
    required this.documentNum,
    required this.workflow,
    required this.description,
    required this.total,
    required this.metode,
    required this.status,
    required this.authorization,
    required this.authorizationSign,
    required this.createdAt,
    required this.updatedAt,
    required this.dispoTime,
    required this.currentStatus,
    required this.currentAuthorization,
    required this.currentAuthorizationSign,
    required this.makerName,
    required this.ppabMakerName,
    required this.namaBagian,
    required this.document,
    required this.file,
    required this.dakung,
    required this.documentPengadaan,
    required this.statusPengadaan,
    required this.tglProsesPengadaan,
    required this.tglSelesaiPengadaan,
    required this.ppabId,
  });

  factory HpsApprovalHistoryItem.fromJson(Map<String, dynamic> json) {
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

    return HpsApprovalHistoryItem(
      id: json['id']?.toString() ?? '',
      hpsDate: parseDate(json['hps_date']) ?? DateTime.now(),
      items: ((json['item'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => HpsApprovalHistoryLineItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      documentNum: json['document_num']?.toString(),
      workflow: json['workflow']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      total: toDouble(json['total']),
      metode: json['metode']?.toString(),
      status: json['status']?.toString() ?? '',
      authorization: json['authorization']?.toString() ?? '',
      authorizationSign: json['authorization_sign']?.toString() ?? '',
      createdAt: parseDate(json['created_at']),
      updatedAt: parseDate(json['updated_at']),
      dispoTime: parseDate(json['dispo_time']),
      currentStatus: json['current_status']?.toString(),
      currentAuthorization: json['current_authorization']?.toString(),
      currentAuthorizationSign: json['current_authorization_sign']?.toString(),
      makerName: json['maker_name']?.toString() ?? '',
      ppabMakerName: json['ppab_maker_name']?.toString(),
      namaBagian: json['nama_bagian']?.toString() ?? '',
      document: json['document']?.toString(),
      file: json['file']?.toString(),
      dakung: json['dakung']?.toString(),
      documentPengadaan: json['document_pengadaan']?.toString(),
      statusPengadaan: json['status_pengadaan']?.toString(),
      tglProsesPengadaan: parseDate(json['tgl_proses_pengadaan']),
      tglSelesaiPengadaan: parseDate(json['tgl_selesai_pengadaan']),
      ppabId: json['ppab_id']?.toString() ?? json['id_ppab']?.toString(),
    );
  }
}

class HpsApprovalHistoryLineItem {
  final String id;
  final String deskripsi;
  final String? satuan;
  final double? qty;
  final double? nominal;
  final double? subtotal;

  HpsApprovalHistoryLineItem({
    required this.id,
    required this.deskripsi,
    required this.satuan,
    required this.qty,
    required this.nominal,
    required this.subtotal,
  });

  factory HpsApprovalHistoryLineItem.fromJson(Map<String, dynamic> json) {
    double? toDoubleOrNull(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return HpsApprovalHistoryLineItem(
      id: json['id']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString() ?? '',
      satuan: json['satuan']?.toString(),
      qty: toDoubleOrNull(json['qty']),
      nominal: toDoubleOrNull(json['nominal']),
      subtotal: toDoubleOrNull(json['subtotal']),
    );
  }
}


