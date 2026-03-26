class VoucherSubmitDispositionRequest {
  final String documentType; // Always "t_voucher"
  final String documentId; // From voucher id
  final String urutan; // From workflow based on current authorization
  final String id; // From disposition_id
  final String status; // "2" for approve, "0" for reject
  final String? info; // Optional, for rejection remarks
  final String to; // From next step in workflow (approve) or current step's from (reject)
  final String currentAuthorization; // From current_authorization (converted)
  final String currentAuthorizationSign; // From current_authorization_sign
  final String authorization; // From next step in workflow (approve) or empty (reject)
  final String authorizationSign; // From next step in workflow (approve) or empty (reject)

  VoucherSubmitDispositionRequest({
    required this.documentType,
    required this.documentId,
    required this.urutan,
    required this.id,
    required this.status,
    this.info,
    required this.to,
    required this.currentAuthorization,
    required this.currentAuthorizationSign,
    required this.authorization,
    required this.authorizationSign,
  });

  Map<String, dynamic> toJson() {
    return {
      'document-type': documentType,
      'document-id': documentId,
      'urutan': urutan,
      'id': id,
      'status': status,
      if (info != null && info!.isNotEmpty) 'info': info,
      'to': to,
      'current-authorization': currentAuthorization,
      'current-authorization-sign': currentAuthorizationSign,
      'authorization': authorization,
      'authorization-sign': authorizationSign,
    };
  }
}

