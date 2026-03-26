class SppSubmitDispositionRequest {
  final String documentType; // Always "t_spp"
  final String documentId; // From dispo.document_id
  final String urutan; // From SppNeedApprovalItem.urutan or dispo.urutan
  final String id; // From dispo.id
  final String status; // "2" for approve, "0" for reject
  final String? info; // Optional, for rejection remarks
  final String to; // From SppNeedApprovalItem.to
  final String currentAuthorization; // From SppNeedApprovalItem.authorization
  final String currentAuthorizationSign; // From SppNeedApprovalItem.authorizationSign
  final String authorization; // From SppNeedApprovalItem.authorization (or empty for reject)
  final String authorizationSign; // From SppNeedApprovalItem.authorizationSign (or empty for reject)

  SppSubmitDispositionRequest({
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

