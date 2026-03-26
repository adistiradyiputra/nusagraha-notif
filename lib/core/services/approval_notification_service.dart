import 'dart:convert';
import '../constants/api_constants.dart';
import 'api_service.dart';

class ApprovalNotificationService {
  /// Send push notification to next approver by NIK
  /// 
  /// [nik] - NIK of the next approver (from "to" field in approve request)
  /// [approvalId] - ID of the approval (e.g., "123", "456")
  /// [serviceType] - Type of service: "spp", "ppab", "hps", "pr"
  /// [isApproved] - true if approved, false if rejected
  /// [documentNum] - Document number for title (optional)
  static Future<bool> sendNotificationToNextApprover({
    required String nik,
    required String approvalId,
    required String serviceType,
    required bool isApproved,
    String? documentNum,
  }) async {
    try {
      // Build title and body based on service type and action
      final serviceName = _getServiceName(serviceType);
      final title = isApproved 
          ? 'Approval Required' 
          : 'Dokumen Dikembalikan';
      
      final body = documentNum != null && documentNum.isNotEmpty
          ? '$serviceName $documentNum ${isApproved ? 'needs your approval' : 'has been returned'}'
          : '$serviceName #$approvalId ${isApproved ? 'needs your approval' : 'has been returned'}';

      // Build notification data
      final notificationData = {
        'type': '${serviceType}_approval',
        'id': approvalId,
        'serviceType': serviceType,
      };

      // Build request body
      final requestBody = {
        'nik': nik,
        'title': title,
        'body': body,
        'data': notificationData,
      };

      print('📤 Sending push notification to NIK: $nik');
      print('   Service: $serviceType, ID: $approvalId, Approved: $isApproved');
      print('   Title: $title');
      print('   Body: $body');

      // Call API
      final response = await ApiService.postDevice(
        ApiConstants.sendNotificationByNikEndpoint,
        requestBody,
      );

      // Check response
      if (response['success'] == true || 
          response['status'] == 200 || 
          response['status'] == 'success') {
        print('✅ Push notification sent successfully');
        print('   Response: ${json.encode(response)}');
        return true;
      } else {
        final message = response['message']?.toString() ?? 'Unknown error';
        print('⚠️ Push notification failed: $message');
        return false;
      }
    } catch (e) {
      print('❌ Error sending push notification: $e');
      // Don't throw error - notification failure shouldn't block approval
      return false;
    }
  }

  /// Get service name for notification
  static String _getServiceName(String serviceType) {
    switch (serviceType.toLowerCase()) {
      case 'spp':
        return 'SPP';
      case 'ppab':
      case 'pr':
        return 'PPAB';
      case 'hps':
        return 'HPS';
      default:
        return serviceType.toUpperCase();
    }
  }

  /// Kirim push notification Nusareka (surat masuk/keluar/disposisi).
  /// [nik] - NIK penerima (atau user_id / id_kar bila API mendukung).
  /// [documentId] - sm_id atau sk_id untuk navigasi ke detail.
  /// [type] - surat_masuk, disposisi, surat_keluar, koreksi_surat.
  static Future<bool> sendNusarekaNotification({
    required String nik,
    required String documentId,
    required String type,
    required String title,
    required String body,
    String? smId,
    String? skId,
    String? idKar,
  }) async {
    try {
      final notificationData = <String, dynamic>{
        'type': type,
        'id': documentId,
        'serviceType': 'nusareka',
      };
      if (smId != null && smId.isNotEmpty) notificationData['sm_id'] = smId;
      if (skId != null && skId.isNotEmpty) notificationData['sk_id'] = skId;

      final requestBody = <String, dynamic>{
        'nik': nik,
        'title': title,
        'body': body,
        'data': notificationData,
      };
      if (idKar != null && idKar.isNotEmpty) requestBody['id_kar'] = idKar;

      print('📤 Sending Nusareka push notification to NIK: $nik');
      print('   Type: $type, DocumentId: $documentId, Title: $title');

      final response = await ApiService.postDevice(
        ApiConstants.sendNotificationByNikEndpoint,
        requestBody,
      );

      if (response['success'] == true ||
          response['status'] == 200 ||
          response['status'] == 'success') {
        print('✅ Nusareka push notification sent successfully');
        return true;
      } else {
        print('⚠️ Nusareka push notification failed: ${response['message']}');
        return false;
      }
    } catch (e) {
      print('❌ Error sending Nusareka notification: $e');
      return false;
    }
  }
}
