class PpabNeedApprovalItem {
  final String id;
  final String maker;
  final String department;
  final DateTime ppabDate;
  final List<PpabItem> items;
  final String? document; // Document name for dakung
  final DateTime createdAt;
  final String createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? documentNum;
  final String workflow;
  final String dispositionId;
  final String? file; // Base64 PDF for PPAB
  final double total;
  final String budgetType;
  final String description;
  final int tax;
  final double totalTax;
  final double ope;
  final String? filePr; // Base64 PDF for PR
  final String budgetYear;
  final String isDeleted;
  final DateTime? deletedAt;
  final String? deletedBy;
  final String? originId;
  final String? hpsId;
  final String? hpsItem;
  final String makerName;
  final String namaBagian;
  final String urutan;
  final String authorization;
  final String authorizationSign;
  final String status;
  final String? info;
  final DateTime? dispoTime;
  final String? dispoNama;
  final String? dispoJab;
  final String? dispoBagian;
  final String? authorizationHps;
  final String? authorizationSignHps;
  final String? statusHps;
  final String? infoHps;
  final DateTime? dispoTimeHps;
  final String? dispoHpsNama;
  final String? dispoHpsJab;
  final String? dispoHpsBagian;
  // Current step info (needed to mark pending/approved correctly in timeline)
  final String? currentAuthorization;
  final String? currentAuthorizationSign;
  final String? currentStatus;

  PpabNeedApprovalItem({
    required this.id,
    required this.maker,
    required this.department,
    required this.ppabDate,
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
    required this.budgetType,
    required this.description,
    required this.tax,
    required this.totalTax,
    required this.ope,
    this.filePr,
    required this.budgetYear,
    required this.isDeleted,
    this.deletedAt,
    this.deletedBy,
    this.originId,
    this.hpsId,
    this.hpsItem,
    required this.makerName,
    required this.namaBagian,
    required this.urutan,
    required this.authorization,
    required this.authorizationSign,
    required this.status,
    this.info,
    this.dispoTime,
    this.dispoNama,
    this.dispoJab,
    this.dispoBagian,
    this.authorizationHps,
    this.authorizationSignHps,
    this.statusHps,
    this.infoHps,
    this.dispoTimeHps,
    this.dispoHpsNama,
    this.dispoHpsJab,
    this.dispoHpsBagian,
    this.currentAuthorization,
    this.currentAuthorizationSign,
    this.currentStatus,
  });

  factory PpabNeedApprovalItem.fromJson(Map<String, dynamic> json) {
    return PpabNeedApprovalItem(
      id: json['id']?.toString() ?? '',
      maker: json['maker']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      ppabDate: json['ppab_date'] != null
          ? DateTime.parse(json['ppab_date'].toString().replaceAll(' 00:00:00', ''))
          : DateTime.now(),
      items: (json['item'] as List<dynamic>?)
              ?.map((item) => PpabItem.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      document: json['document']?.toString(),
      createdAt: _parseDateTime(json['created_at']) ?? DateTime.now(),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: json['updated_at'] != null
          ? _parseDateTime(json['updated_at'])
          : null,
      updatedBy: json['updated_by']?.toString(),
      documentNum: json['document_num']?.toString(),
      workflow: json['workflow']?.toString() ?? '',
      dispositionId: json['disposition_id']?.toString() ?? '',
      file: json['file']?.toString(), // Base64 PDF
      total: (json['total'] is int)
          ? (json['total'] as int).toDouble()
          : (json['total'] is double)
              ? json['total']
              : double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      budgetType: json['budget_type']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      tax: json['tax'] is int
          ? json['tax']
          : int.tryParse(json['tax']?.toString() ?? '0') ?? 0,
      totalTax: (json['total_tax'] is int)
          ? (json['total_tax'] as int).toDouble()
          : (json['total_tax'] is double)
              ? json['total_tax']
              : double.tryParse(json['total_tax']?.toString() ?? '0') ?? 0.0,
      ope: (json['ope'] is int)
          ? (json['ope'] as int).toDouble()
          : (json['ope'] is double)
              ? json['ope']
              : double.tryParse(json['ope']?.toString() ?? '0') ?? 0.0,
      filePr: json['file_pr']?.toString(), // Base64 PDF for PR
      budgetYear: json['budget_year']?.toString() ?? '',
      isDeleted: json['is_deleted']?.toString() ?? '0',
      deletedAt: json['deleted_at'] != null
          ? _parseDateTime(json['deleted_at'])
          : null,
      deletedBy: json['deleted_by']?.toString(),
      originId: json['origin_id']?.toString(),
      hpsId: json['hps_id']?.toString(),
      hpsItem: json['hps_item']?.toString(),
      makerName: json['maker_name']?.toString() ?? '',
      namaBagian: json['nama_bagian']?.toString() ?? '',
      urutan: json['urutan']?.toString() ?? '',
      authorization: json['authorization']?.toString() ?? '',
      authorizationSign: json['authorization_sign']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      info: json['info']?.toString(),
      dispoTime: json['dispo_time'] != null
          ? DateTime.tryParse(json['dispo_time'].toString())
          : null,
      dispoNama: json['dispo_nama']?.toString(),
      dispoJab: json['dispo_jab']?.toString(),
      dispoBagian: json['dispo_bagian']?.toString(),
      authorizationHps: json['authorization_hps']?.toString(),
      authorizationSignHps: json['authorization_sign_hps']?.toString(),
      statusHps: json['status_hps']?.toString(),
      infoHps: json['info_hps']?.toString(),
      dispoTimeHps: json['dispo_time_hps'] != null
          ? DateTime.tryParse(json['dispo_time_hps'].toString())
          : null,
      dispoHpsNama: json['dispo_hps_nama']?.toString(),
      dispoHpsJab: json['dispo_hps_jab']?.toString(),
      dispoHpsBagian: json['dispo_hps_bagian']?.toString(),
      currentAuthorization: json['current_authorization']?.toString(),
      currentAuthorizationSign: json['current_authorization_sign']?.toString(),
      currentStatus: json['current_status']?.toString(),
    );
  }

  static DateTime? _parseDateTime(dynamic date) {
    if (date == null) return null;
    if (date is String) {
      return DateTime.tryParse(date);
    } else if (date is Map && date.containsKey('date')) {
      String dateString = date['date'].toString();
      if (dateString.contains('.')) {
        dateString = dateString.substring(0, dateString.indexOf('.'));
      }
      return DateTime.tryParse(dateString);
    }
    return null;
  }
}

class PpabItem {
  final int id;
  final String jenis;
  final String deskripsi;
  final String satuan;
  final String anggaranId;
  final String anggaranUraian;
  final String anggaranCapaian;
  final int anggaranSisa;
  final String anggaran;
  final double nominal;
  final String pajak;
  final int qty;
  final double subtotal;
  final double subtotaltax;
  final String keterangan;

  PpabItem({
    required this.id,
    required this.jenis,
    required this.deskripsi,
    required this.satuan,
    required this.anggaranId,
    required this.anggaranUraian,
    required this.anggaranCapaian,
    required this.anggaranSisa,
    required this.anggaran,
    required this.nominal,
    required this.pajak,
    required this.qty,
    required this.subtotal,
    required this.subtotaltax,
    required this.keterangan,
  });

  factory PpabItem.fromJson(Map<String, dynamic> json) {
    return PpabItem(
      id: json['id'] is int
          ? json['id']
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      jenis: json['jenis']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString() ?? '',
      satuan: json['satuan']?.toString() ?? '',
      anggaranId: json['anggaran_id']?.toString() ?? '',
      anggaranUraian: json['anggaran_uraian']?.toString() ?? '',
      anggaranCapaian: json['anggaran_capaian']?.toString() ?? '0.00',
      anggaranSisa: json['anggaran_sisa'] is int
          ? json['anggaran_sisa']
          : int.tryParse(json['anggaran_sisa']?.toString() ?? '0') ?? 0,
      anggaran: json['anggaran']?.toString() ?? '',
      nominal: (json['nominal'] is int)
          ? (json['nominal'] as int).toDouble()
          : (json['nominal'] is double)
              ? json['nominal']
              : double.tryParse(json['nominal']?.toString() ?? '0') ?? 0.0,
      pajak: json['pajak']?.toString() ?? '',
      qty: json['qty'] is int
          ? json['qty']
          : int.tryParse(json['qty']?.toString() ?? '0') ?? 0,
      subtotal: (json['subtotal'] is int)
          ? (json['subtotal'] as int).toDouble()
          : (json['subtotal'] is double)
              ? json['subtotal']
              : double.tryParse(json['subtotal']?.toString() ?? '0') ?? 0.0,
      subtotaltax: (json['subtotaltax'] is int)
          ? (json['subtotaltax'] as int).toDouble()
          : (json['subtotaltax'] is double)
              ? json['subtotaltax']
              : double.tryParse(json['subtotaltax']?.toString() ?? '0') ?? 0.0,
      keterangan: json['keterangan']?.toString() ?? '',
    );
  }
}

