class HpsDetailItem {
  final HpsDetailDocument document;
  final List<HpsDisposition> dispo;

  HpsDetailItem({
    required this.document,
    required this.dispo,
  });

  factory HpsDetailItem.fromJson(Map<String, dynamic> json) {
    // Handle different response structures
    Map<String, dynamic> data;
    
    if (json.containsKey('data')) {
      final dataValue = json['data'];
      if (dataValue is List && dataValue.isNotEmpty) {
        // If data is a list, take the first item
        data = dataValue[0] as Map<String, dynamic>;
      } else if (dataValue is Map<String, dynamic>) {
        // If data is a map, use it directly
        data = dataValue;
      } else {
        // Fallback to json itself
        data = json;
      }
    } else {
      // No 'data' key, use json directly
      data = json;
    }
    
    final docJson = data['document'] as Map<String, dynamic>? ?? {};
    final dispoJson = (data['dispo'] as List<dynamic>?) ?? const <dynamic>[];

    return HpsDetailItem(
      document: HpsDetailDocument.fromJson(docJson),
      dispo: dispoJson
          .map((e) => HpsDisposition.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class HpsDetailDocument {
  final String id;
  final String maker;
  final DateTime? hpsDate;
  final String? document; // dakung HPS name
  final String workflow; // workflow HPS (JSON string)
  final String dispositionId;
  final String? fileHpsBase64; // file (HPS pdf)

  final double total;
  final String description;
  final String? makerName;
  final String? namaBagian;

  // Link to PPAB/PR
  final String? ppabId;
  final String? ppabWorkflow;
  final String? filePrBase64;
  final String? filePpabBase64;
  final String? dakungPpab; // may exist but per requirement we will prefer PPAB detail

  // Current step info
  final String? authorization;
  final String? authorizationSign;
  final String? status;
  final String? info;
  final DateTime? dispoTime;

  HpsDetailDocument({
    required this.id,
    required this.maker,
    required this.hpsDate,
    required this.document,
    required this.workflow,
    required this.dispositionId,
    required this.fileHpsBase64,
    required this.total,
    required this.description,
    required this.makerName,
    required this.namaBagian,
    required this.ppabId,
    required this.ppabWorkflow,
    required this.filePrBase64,
    required this.filePpabBase64,
    required this.dakungPpab,
    required this.authorization,
    required this.authorizationSign,
    required this.status,
    required this.info,
    required this.dispoTime,
  });

  factory HpsDetailDocument.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      if (v is String) {
        final normalized = v.replaceFirst(' ', 'T');
        return DateTime.tryParse(normalized) ?? DateTime.tryParse(v);
      }
      if (v is Map && v.containsKey('date')) {
        var s = v['date']?.toString() ?? '';
        if (s.contains('.')) s = s.split('.').first;
        final normalized = s.replaceFirst(' ', 'T');
        return DateTime.tryParse(normalized) ?? DateTime.tryParse(s);
      }
      return null;
    }

    double toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '0') ?? 0.0;
    }

    return HpsDetailDocument(
      id: json['id']?.toString() ?? '',
      maker: json['maker']?.toString() ?? '',
      hpsDate: parseDate(json['hps_date']),
      document: json['document']?.toString(),
      workflow: json['workflow']?.toString() ?? '',
      dispositionId: json['disposition_id']?.toString() ?? '',
      fileHpsBase64: json['file']?.toString(),
      total: toDouble(json['total']),
      description: json['description']?.toString() ?? '',
      makerName: json['maker_name']?.toString(),
      namaBagian: json['nama_bagian']?.toString(),
      ppabId: json['ppab_id']?.toString() ?? json['id_ppab']?.toString(),
      ppabWorkflow: json['ppab_workflow']?.toString(),
      filePrBase64: json['file_pr']?.toString(),
      filePpabBase64: json['file_ppab']?.toString(),
      dakungPpab: json['dakung_ppab']?.toString(),
      authorization: json['authorization']?.toString(),
      authorizationSign: json['authorization_sign']?.toString(),
      status: json['status']?.toString(),
      info: json['info']?.toString(),
      dispoTime: parseDate(json['dispo_time']),
    );
  }
}

class HpsDisposition {
  final String id;
  final String documentType;
  final int documentId;
  final String from;
  final String to;
  final String authorization;
  final String authorizationSign;
  final String status;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? info;
  final int? urutan;
  final String? nama;

  HpsDisposition({
    required this.id,
    required this.documentType,
    required this.documentId,
    required this.from,
    required this.to,
    required this.authorization,
    required this.authorizationSign,
    required this.status,
    required this.createdAt,
    required this.createdBy,
    required this.updatedAt,
    required this.updatedBy,
    required this.info,
    required this.urutan,
    required this.nama,
  });

  factory HpsDisposition.fromJson(Map<String, dynamic> json) {
    DateTime parseDateTime(dynamic v) {
      if (v == null) return DateTime.now();
      if (v is Map && v.containsKey('date')) {
        var s = v['date']?.toString() ?? '';
        if (s.contains('.')) s = s.split('.').first;
        return DateTime.tryParse(s.replaceFirst(' ', 'T')) ?? DateTime.now();
      }
      if (v is String) {
        return DateTime.tryParse(v.replaceFirst(' ', 'T')) ?? DateTime.tryParse(v) ?? DateTime.now();
      }
      return DateTime.now();
    }

    return HpsDisposition(
      id: json['id']?.toString() ?? '',
      documentType: json['document_type']?.toString() ?? '',
      documentId: json['document_id'] is int
          ? json['document_id']
          : int.tryParse(json['document_id']?.toString() ?? '0') ?? 0,
      from: json['from']?.toString() ?? '',
      to: json['to']?.toString() ?? '',
      authorization: json['authorization']?.toString() ?? '',
      authorizationSign: json['authorization_sign']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      createdAt: parseDateTime(json['created_at']),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: json['updated_at'] != null ? parseDateTime(json['updated_at']) : null,
      updatedBy: json['updated_by']?.toString(),
      info: json['info']?.toString(),
      urutan: json['urutan'] is int ? json['urutan'] : int.tryParse(json['urutan']?.toString() ?? ''),
      nama: json['nama']?.toString(),
    );
  }
}


