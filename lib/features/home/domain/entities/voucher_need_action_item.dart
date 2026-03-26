// VoucherItem class (shared with VoucherApprovalHistoryItem)
class VoucherItem {
  final int id;
  final String deskripsi;
  final String coaId;
  final String coa;
  final String nominal;
  final String qty;
  final double subtotal;

  VoucherItem({
    required this.id,
    required this.deskripsi,
    required this.coaId,
    required this.coa,
    required this.nominal,
    required this.qty,
    required this.subtotal,
  });

  factory VoucherItem.fromJson(Map<String, dynamic> json) {
    return VoucherItem(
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

class VoucherNeedActionItem {
  final String id;
  final int sppId;
  final int coaId;
  final String maker;
  final String location;
  final String counterpartyName;
  final String counterpartyAccount;
  final String transactionType;
  final String debitCredit;
  final double total;
  final String accountCat;
  final String description;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? cekgiroNo;
  final String dispositionId;
  final String? file; // Base64 PDF untuk Voucher Pengeluaran
  final List<VoucherItem> itemVoucher;
  final String counterpartyId;
  final String? workflowPenerimaan;
  final String? activityType;
  final String? verificationChecklist;
  final String? verificationNote;
  final String? verificationDocument;
  final String? authorization;
  final String? authorizationSign;
  final String status;
  final String? coa; // JSON string of COA details
  final String? spp; // JSON string of SPP details (untuk tab SPP dan Alur Kewenangan)
  final String? penerimaanId;
  final String? penerimaanLocation;
  final String? penerimaanFile; // Base64 PDF untuk Voucher Penerimaan
  final String? penerimaanDebitCredit;
  final String? penerimaanTransactionType;
  final String? penerimaanAccountCat;
  final String? penerimaanDescription;
  final String? penerimaanTotal;
  final String? penerimaanCreatedBy;
  final String? penerimaanCreatedAt;
  final String? penerimaanCekgiroNo;
  final String? counterpart; // JSON string of counterpart details
  final String? penerimaanStatus;
  final String? penerimaanDispositionId;
  final String? penerimaanFrom;
  final String? penerimaanTo;
  final String? penerimaanAuthorization;
  final String? penerimaanAuthorizationSign;
  final String? penerimaanSentDate;
  final String? penerimaanInfo;
  final String? paymentStatus;
  final String? currentStatus;
  final String? currentAuthorization;
  final String? currentAuthorizationSign;
  final DateTime? userReceiveTime;
  final DateTime? userActionTime;
  final String? puslit;

  VoucherNeedActionItem({
    required this.id,
    required this.sppId,
    required this.coaId,
    required this.maker,
    required this.location,
    required this.counterpartyName,
    required this.counterpartyAccount,
    required this.transactionType,
    required this.debitCredit,
    required this.total,
    required this.accountCat,
    required this.description,
    required this.createdAt,
    required this.createdBy,
    this.updatedAt,
    this.updatedBy,
    this.cekgiroNo,
    required this.dispositionId,
    this.file,
    required this.itemVoucher,
    required this.counterpartyId,
    this.workflowPenerimaan,
    this.activityType,
    this.verificationChecklist,
    this.verificationNote,
    this.verificationDocument,
    this.authorization,
    this.authorizationSign,
    required this.status,
    this.coa,
    this.spp,
    this.penerimaanId,
    this.penerimaanLocation,
    this.penerimaanFile,
    this.penerimaanDebitCredit,
    this.penerimaanTransactionType,
    this.penerimaanAccountCat,
    this.penerimaanDescription,
    this.penerimaanTotal,
    this.penerimaanCreatedBy,
    this.penerimaanCreatedAt,
    this.penerimaanCekgiroNo,
    this.counterpart,
    this.penerimaanStatus,
    this.penerimaanDispositionId,
    this.penerimaanFrom,
    this.penerimaanTo,
    this.penerimaanAuthorization,
    this.penerimaanAuthorizationSign,
    this.penerimaanSentDate,
    this.penerimaanInfo,
    this.paymentStatus,
    this.currentStatus,
    this.currentAuthorization,
    this.currentAuthorizationSign,
    this.userReceiveTime,
    this.userActionTime,
    this.puslit,
  });

  factory VoucherNeedActionItem.fromJson(Map<String, dynamic> json) {
    // Helper to parse DateTime from different formats
    DateTime? parseDateTime(dynamic date) {
      if (date == null) return null;
      if (date is String) {
        return DateTime.tryParse(date);
      } else if (date is Map && date.containsKey('date')) {
        return DateTime.tryParse(date['date']);
      }
      return null;
    }

    return VoucherNeedActionItem(
      id: json['id']?.toString() ?? '',
      sppId: json['spp_id'] is String
          ? int.tryParse(json['spp_id']) ?? 0
          : json['spp_id'] ?? 0,
      coaId: json['coa_id'] ?? 0,
      maker: json['maker']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      counterpartyName: json['counterparty_name']?.toString() ?? '',
      counterpartyAccount: json['counterparty_account']?.toString() ?? '',
      transactionType: json['transaction_type']?.toString() ?? '',
      debitCredit: json['debit_credit']?.toString() ?? '',
      total: (json['total'] is int)
          ? (json['total'] as int).toDouble()
          : (json['total'] is double)
              ? json['total']
              : double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      accountCat: json['account_cat']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      createdAt: parseDateTime(json['created_at']) ?? DateTime.now(),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: parseDateTime(json['updated_at']),
      updatedBy: json['updated_by']?.toString(),
      cekgiroNo: json['cekgiro_no']?.toString(),
      dispositionId: json['disposition_id']?.toString() ?? '',
      file: json['file']?.toString(),
      itemVoucher: (json['item_voucher'] as List<dynamic>?)
              ?.map((item) => VoucherItem.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      counterpartyId: json['counterparty_id']?.toString() ?? '',
      workflowPenerimaan: json['workflow_penerimaan']?.toString(),
      activityType: json['activity_type']?.toString(),
      verificationChecklist: json['verification_checklist']?.toString(),
      verificationNote: json['verification_note']?.toString(),
      verificationDocument: json['verification_document']?.toString(),
      authorization: json['authorization']?.toString(),
      authorizationSign: json['authorization_sign']?.toString(),
      status: json['status']?.toString() ?? '',
      coa: json['coa']?.toString(),
      spp: json['spp']?.toString(),
      penerimaanId: json['penerimaan_id']?.toString(),
      penerimaanLocation: json['penerimaan_location']?.toString(),
      penerimaanFile: json['penerimaan_file']?.toString(),
      penerimaanDebitCredit: json['penerimaan_debit_credit']?.toString(),
      penerimaanTransactionType: json['penerimaan_transaction_type']?.toString(),
      penerimaanAccountCat: json['penerimaan_account_cat']?.toString(),
      penerimaanDescription: json['penerimaan_description']?.toString(),
      penerimaanTotal: json['penerimaan_total']?.toString(),
      penerimaanCreatedBy: json['penerimaan_created_by']?.toString(),
      penerimaanCreatedAt: json['penerimaan_created_at']?.toString(),
      penerimaanCekgiroNo: json['penerimaan_cekgiro_no']?.toString(),
      counterpart: json['counterpart']?.toString(),
      penerimaanStatus: json['penerimaan_status']?.toString(),
      penerimaanDispositionId: json['penerimaan_disposition_id']?.toString(),
      penerimaanFrom: json['penerimaan_from']?.toString(),
      penerimaanTo: json['penerimaan_to']?.toString(),
      penerimaanAuthorization: json['penerimaan_authorization']?.toString(),
      penerimaanAuthorizationSign: json['penerimaan_authorization_sign']?.toString(),
      penerimaanSentDate: json['penerimaan_sent_date']?.toString(),
      penerimaanInfo: json['penerimaan_info']?.toString(),
      paymentStatus: json['payment_status']?.toString(),
      currentStatus: json['current_status']?.toString(),
      currentAuthorization: json['current_authorization']?.toString(),
      currentAuthorizationSign: json['current_authorization_sign']?.toString(),
      userReceiveTime: parseDateTime(json['user_receive_time']),
      userActionTime: parseDateTime(json['user_action_time']),
      puslit: json['puslit']?.toString(),
    );
  }
}

