import 'ppab_need_approval_item.dart';

class PpabDetailItem {
  final PpabNeedApprovalItem document;
  final List<PpabDisposition> dispo;

  PpabDetailItem({
    required this.document,
    required this.dispo,
  });

  factory PpabDetailItem.fromJson(Map<String, dynamic> json) {
    final documentData = json['document'] as Map<String, dynamic>?;
    final document = PpabNeedApprovalItem.fromJson(documentData ?? {});

    final dispoList = (json['dispo'] as List<dynamic>?)
            ?.map((item) => PpabDisposition.fromJson(item as Map<String, dynamic>))
            .toList() ??
        <PpabDisposition>[];

    return PpabDetailItem(
      document: document,
      dispo: dispoList,
    );
  }
}

class PpabDisposition {
  final String id;
  final String documentType;
  final int documentId;
  final String from;
  final String to;
  final String authorization;
  final String authorizationSign;
  final String status;
  final DateTime createdAt; // Waktu Terima
  final String createdBy;
  final DateTime? updatedAt; // Waktu Aksi (kalau sudah ada)
  final String? updatedBy; // kosong => belum aksi (pending)
  final String? info;
  final int? urutan;
  final String? nama;

  PpabDisposition({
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
    this.updatedAt,
    this.updatedBy,
    this.info,
    this.urutan,
    this.nama,
  });

  factory PpabDisposition.fromJson(Map<String, dynamic> json) {
    return PpabDisposition(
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
      createdAt: json['created_at'] != null ? _parseDateTime(json['created_at']) : DateTime.now(),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: json['updated_at'] != null ? _parseDateTime(json['updated_at']) : null,
      updatedBy: json['updated_by']?.toString(),
      info: json['info']?.toString(),
      urutan: json['urutan'] is int ? json['urutan'] : int.tryParse(json['urutan']?.toString() ?? ''),
      nama: json['nama']?.toString(),
    );
  }

  static DateTime _parseDateTime(dynamic dateData) {
    try {
      if (dateData == null) return DateTime.now();
      String dateString;
      if (dateData is Map && dateData.containsKey('date')) {
        dateString = dateData['date'].toString();
      } else if (dateData is String) {
        dateString = dateData;
      } else {
        return DateTime.now();
      }
      if (dateString.contains('.')) {
        dateString = dateString.split('.').first;
      }
      return DateTime.parse(dateString);
    } catch (_) {
      return DateTime.now();
    }
  }
}


