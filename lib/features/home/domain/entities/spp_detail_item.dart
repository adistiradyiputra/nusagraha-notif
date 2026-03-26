import 'dart:convert';
import 'spp_need_approval_item.dart';

class SppDetailItem {
  final SppNeedApprovalItem document;
  final String? fileBase64; // PDF base64 dari data.document.file
  final List<SppDisposition> dispo;
  final List<SppDisposition> dispoVoucher;

  SppDetailItem({
    required this.document,
    this.fileBase64,
    required this.dispo,
    required this.dispoVoucher,
  });

  factory SppDetailItem.fromJson(Map<String, dynamic> json) {
    final documentData = json['document'] as Map<String, dynamic>?;
    final document = SppNeedApprovalItem.fromJson(documentData ?? {});
    
    // Parse workflow to help fill urutan if null
    final workflowJson = document.workflow;
    List<Map<String, dynamic>>? workflowList;
    if (workflowJson.isNotEmpty) {
      try {
        workflowList = (jsonDecode(workflowJson) as List<dynamic>)
            .map((item) => item as Map<String, dynamic>)
            .toList();
      } catch (e) {
        print('Error parsing workflow in SppDetailItem: $e');
      }
    }
    
    // Parse dispo and fill urutan from workflow if null
    final dispoList = (json['dispo'] as List<dynamic>?)
        ?.map((item) {
          final dispoJson = item as Map<String, dynamic>;
          final dispo = SppDisposition.fromJson(dispoJson);
          
          // If urutan is null, try to find it from workflow
          if (dispo.urutan == null && workflowList != null) {
            final dKey = '${dispo.to}_${dispo.authorization.toLowerCase()}_${dispo.authorizationSign.toLowerCase()}';
            for (var wfStep in workflowList) {
              final wfTo = wfStep['to']?.toString() ?? '';
              final wfAuth = wfStep['authorization']?.toString() ?? '';
              final wfAuthSign = wfStep['authorization_sign']?.toString() ?? '';
              final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${wfAuthSign.toLowerCase()}';
              
              if (wfKey == dKey) {
                final wfUrutan = wfStep['urutan'];
                final urutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
                if (urutan != null) {
                  // Create new dispo with urutan filled
                  return SppDisposition(
                    id: dispo.id,
                    documentType: dispo.documentType,
                    documentId: dispo.documentId,
                    from: dispo.from,
                    to: dispo.to,
                    authorization: dispo.authorization,
                    authorizationSign: dispo.authorizationSign,
                    status: dispo.status,
                    createdAt: dispo.createdAt,
                    createdBy: dispo.createdBy,
                    updatedAt: dispo.updatedAt,
                    updatedBy: dispo.updatedBy,
                    info: dispo.info,
                    urutan: urutan, // Fill urutan from workflow
                    nama: dispo.nama,
                  );
                }
                break;
              }
            }
          }
          
          return dispo;
        })
        .toList() ?? [];
    
    return SppDetailItem(
      document: document,
      fileBase64: documentData?['file']?.toString(),
      dispo: dispoList,
      dispoVoucher: (json['dispoVoucher'] as List<dynamic>?)
              ?.map((item) => SppDisposition.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class SppDisposition {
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

  SppDisposition({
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

  factory SppDisposition.fromJson(Map<String, dynamic> json) {
    return SppDisposition(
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
      createdAt: json['created_at'] != null
          ? _parseDateTime(json['created_at'])
          : DateTime.now(),
      createdBy: json['created_by']?.toString() ?? '',
      updatedAt: json['updated_at'] != null
          ? _parseDateTime(json['updated_at'])
          : null,
      updatedBy: json['updated_by']?.toString(),
      info: json['info']?.toString(),
      urutan: json['urutan'] is int ? json['urutan'] : null,
      nama: json['nama']?.toString(),
    );
  }
  
  /// Helper function to parse DateTime from API response
  /// Handles both Map format with 'date' field and direct string format
  static DateTime _parseDateTime(dynamic dateData) {
    try {
      if (dateData == null) {
        return DateTime.now();
      }
      
      String dateString;
      if (dateData is Map && dateData.containsKey('date')) {
        dateString = dateData['date'].toString();
      } else if (dateData is String) {
        dateString = dateData;
      } else {
        return DateTime.now();
      }
      
      // Remove microseconds if present (format: "2025-12-01 04:17:06.000000")
      // DateTime.parse can handle this, but let's be explicit to avoid issues
      if (dateString.contains('.')) {
        final parts = dateString.split('.');
        dateString = parts[0]; // Take only the part before the dot
      }
      
      // Parse the date string - it should be in format "YYYY-MM-DD HH:mm:ss"
      final parsed = DateTime.parse(dateString);
      return parsed;
    } catch (e) {
      print('Error parsing DateTime: $dateData, error: $e');
      return DateTime.now();
    }
  }
}

