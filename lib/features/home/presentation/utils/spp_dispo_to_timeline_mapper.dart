import '../../domain/entities/spp_detail_item.dart';
import '../widgets/approval_widget.dart';
import '../models/approval_history_models.dart';

class SppDispoToTimelineMapper {
  /// Convert SPP dispo to ApprovalStep for ApprovalWidget
  static List<ApprovalStep> toApprovalSteps(List<SppDisposition> dispo) {
    return dispo.map((d) {
      // Determine status
      String status;
      if (d.status == '2') {
        status = 'approved';
      } else if (d.status == '0') {
        status = 'rejected';
      } else {
        status = 'pending';
      }
      
      // Format role
      String role = d.authorization;
      if (d.authorizationSign.isNotEmpty && d.authorizationSign != 'null') {
        role = '$role (${d.authorizationSign})';
      }
      
      // Format times
      final receivedTime = _formatDateTime(d.createdAt);
      final actionTime = d.updatedAt != null ? _formatDateTime(d.updatedAt!) : null;
      
      // Calculate aging (days between received and action, or current time if pending)
      final aging = d.updatedAt != null
          ? d.updatedAt!.difference(d.createdAt).inDays
          : DateTime.now().difference(d.createdAt).inDays;
      
      return ApprovalStep(
        name: d.nama ?? '',
        role: role,
        receivedTime: receivedTime,
        actionTime: actionTime,
        status: status,
        aging: aging,
        remarks: d.info,
      );
    }).toList();
  }
  
  /// Convert SPP dispo to ApprovalAuthority for ApprovalHistoryWidget
  static List<ApprovalAuthority> toApprovalAuthorities(List<SppDisposition> dispo) {
    return dispo.map((d) {
      // Determine status
      final isCompleted = d.status == '2';
      final isRejected = d.status == '0';
      
      // Format role
      String role = d.authorization;
      if (d.authorizationSign.isNotEmpty && d.authorizationSign != 'null') {
        role = '$role (${d.authorizationSign})';
      }
      
      return ApprovalAuthority(
        role: role,
        name: d.nama ?? '',
        isCompleted: isCompleted,
        isRejected: isRejected,
        receivedTime: d.createdAt,
        actionTime: d.updatedAt,
      );
    }).toList();
  }
  
  /// Format: tanggal-bulan-tahun jam (dd-MM-yyyy HH:mm:ss)
  static String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day.toString().padLeft(2, '0')}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
  }
}

