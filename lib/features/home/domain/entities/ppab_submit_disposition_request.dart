class PpabSubmitDispositionRequest {
  /// API expects "ppab" (per user requirement)
  final String documentType;

  /// PPAB document id (string)
  final String documentId;

  /// Disposition id (from detail.dispo[].id)
  final String id;

  /// Workflow order (string number)
  final String urutan;

  /// "2" approve, "0" reject
  final String status;

  /// Optional notes. If empty on reject, caller can send "-" (not mandatory).
  final String? info;

  /// Target user id
  final String to;

  /// Next step authorization label (e.g. "Diajukan")
  final String authorization;

  /// Next step sign label (e.g. "Tandatangan")
  final String authorizationSign;

  PpabSubmitDispositionRequest({
    required this.documentType,
    required this.documentId,
    required this.id,
    required this.urutan,
    required this.status,
    this.info,
    required this.to,
    required this.authorization,
    required this.authorizationSign,
  });

  Map<String, dynamic> toJson() {
    return {
      'document-type': documentType,
      'document-id': documentId,
      'id': id,
      'urutan': urutan,
      'status': status,
      if (info != null && info!.isNotEmpty) 'info': info,
      'to': to,
      'authorization': authorization,
      'authorization-sign': authorizationSign,
    };
  }
}


