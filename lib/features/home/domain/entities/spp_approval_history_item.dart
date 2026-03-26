import 'spp_need_approval_item.dart';

class SppApprovalHistoryItem {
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
  final String? bankAccount;
  final String counterpartId;
  final String counterpart;
  final String? file; // Base64 PDF
  final String authorization;
  final String makerName;
  final String authorizationSign;
  final String status;
  final DateTime? dispoTime;
  final String currentStatus;
  final String currentAuthorization;
  final String currentAuthorizationSign;
  final String? info;

  SppApprovalHistoryItem({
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
    this.bankAccount,
    required this.counterpartId,
    required this.counterpart,
    this.file,
    required this.authorization,
    required this.makerName,
    required this.authorizationSign,
    required this.status,
    this.dispoTime,
    required this.currentStatus,
    required this.currentAuthorization,
    required this.currentAuthorizationSign,
    this.info,
  });

  factory SppApprovalHistoryItem.fromJson(Map<String, dynamic> json) {
    return SppApprovalHistoryItem(
      id: json['id']?.toString() ?? '',
      coaId: json['coa_id'] ?? 0,
      maker: json['maker']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      to: json['to']?.toString() ?? '',
      sppDate: _parseDateTimeFromApi(json['spp_date']) ?? DateTime(2000, 1, 1),
      subject: json['subject']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      items: (json['item'] as List<dynamic>?)
              ?.map((item) => SppItem.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      accountCat: json['account_cat']?.toString() ?? '',
      document: json['document']?.toString(),
      createdAt: _parseDateTimeFromApi(json['created_at']) ?? DateTime(2000, 1, 1),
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
      bankAccount: json['bank_account']?.toString(),
      counterpartId: json['counterpart_id']?.toString() ?? '0',
      counterpart: json['counterpart']?.toString() ?? '',
      file: json['file']?.toString(),
      authorization: json['authorization']?.toString() ?? '',
      makerName: json['maker_name']?.toString() ?? '',
      authorizationSign: json['authorization_sign']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      dispoTime: _parseDateTime(json['dispo_time']),
      currentStatus: json['current_status']?.toString() ?? '',
      currentAuthorization: json['current_authorization']?.toString() ?? '',
      currentAuthorizationSign: json['current_authorization_sign']?.toString() ?? '',
      info: json['info']?.toString(),
    );
  }
  
  /// Parse tanggal/jam dari API: string (Y-m-d H:i:s) atau object {date: "..."}. Agar tampil sesuai API, bukan jam device.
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

