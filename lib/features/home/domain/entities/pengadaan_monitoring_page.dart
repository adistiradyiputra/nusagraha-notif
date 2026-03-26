class PengadaanMonitoringPage {
  final List<PengadaanMonitoringItem> data;
  final PengadaanPagination pagination;

  PengadaanMonitoringPage({
    required this.data,
    required this.pagination,
  });

  factory PengadaanMonitoringPage.fromJson(Map<String, dynamic> json) {
    final root = json['data'] as Map<String, dynamic>? ?? {};
    final listWrapper = root['data'] as List<dynamic>? ?? const <dynamic>[];
    final paginationJson = root['pagination'] as Map<String, dynamic>? ?? {};

    return PengadaanMonitoringPage(
      data: listWrapper
          .map((e) => PengadaanMonitoringItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      pagination: PengadaanPagination.fromJson(paginationJson),
    );
  }
}

class PengadaanPagination {
  final int currentPage;
  final int perPage;
  final int totalRecords;
  final int totalPages;
  final bool hasNext;
  final bool hasPrev;

  PengadaanPagination({
    required this.currentPage,
    required this.perPage,
    required this.totalRecords,
    required this.totalPages,
    required this.hasNext,
    required this.hasPrev,
  });

  factory PengadaanPagination.fromJson(Map<String, dynamic> json) {
    int toInt(dynamic v, {int fallback = 0}) {
      if (v is int) return v;
      return int.tryParse(v?.toString() ?? '') ?? fallback;
    }

    bool toBool(dynamic v) {
      if (v is bool) return v;
      final s = (v?.toString() ?? '').toLowerCase().trim();
      return s == 'true' || s == '1';
    }

    return PengadaanPagination(
      currentPage: toInt(json['current_page'], fallback: 1),
      perPage: toInt(json['per_page'], fallback: 10),
      totalRecords: toInt(json['total_records'], fallback: 0),
      totalPages: toInt(json['total_pages'], fallback: 1),
      hasNext: toBool(json['has_next']),
      hasPrev: toBool(json['has_prev']),
    );
  }
}

class PengadaanMonitoringItem {
  final String id;
  final String documentNum;
  final String department;
  final String metode;
  final DateTime? pengadaanDate;
  final String dispositionId;
  final double total;
  final String ppabId;
  final double tax;
  final double totalTax;
  final String? document; // Dokumen Pengadaan
  final String workflow; // JSON string
  final String description;
  final String status;
  final DateTime? hpsDate;
  final String? hpsItemJson; // JSON string
  final String? hpsDocument; // HPS document name (pdf)
  final String? hpsTotal;
  final String? dakung; // dokumen pendukung
  final String unitName; // used as unit_nama param
  final String departmentName;
  final String nomorPpab;
  final String taggingCode;

  PengadaanMonitoringItem({
    required this.id,
    required this.documentNum,
    required this.department,
    required this.metode,
    required this.pengadaanDate,
    required this.dispositionId,
    required this.total,
    required this.ppabId,
    required this.tax,
    required this.totalTax,
    required this.document,
    required this.workflow,
    required this.description,
    required this.status,
    required this.hpsDate,
    required this.hpsItemJson,
    required this.hpsDocument,
    required this.hpsTotal,
    required this.dakung,
    required this.unitName,
    required this.departmentName,
    required this.nomorPpab,
    required this.taggingCode,
  });

  factory PengadaanMonitoringItem.fromJson(Map<String, dynamic> json) {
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

    return PengadaanMonitoringItem(
      id: json['id']?.toString() ?? '',
      documentNum: json['document_num']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      metode: json['metode']?.toString() ?? '',
      pengadaanDate: parseDate(json['pengadaan_date']),
      dispositionId: json['disposition_id']?.toString() ?? '',
      total: toDouble(json['total']),
      ppabId: json['ppab_id']?.toString() ?? '',
      tax: toDouble(json['tax']),
      totalTax: toDouble(json['total_tax']),
      document: json['document']?.toString(),
      workflow: json['workflow']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      hpsDate: parseDate(json['hps_date']),
      hpsItemJson: json['hps_item']?.toString(),
      hpsDocument: json['hps_document']?.toString(),
      hpsTotal: json['hps_total']?.toString(),
      dakung: json['dakung']?.toString(),
      unitName: json['unit_name']?.toString() ?? '',
      departmentName: json['department_name']?.toString() ?? '',
      nomorPpab: json['nomor_ppab']?.toString() ?? '',
      taggingCode: json['tagging_code']?.toString() ?? '',
    );
  }
}


