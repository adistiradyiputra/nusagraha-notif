import '../widgets/approval_widget.dart';
import '../../domain/entities/hps_approval_history_item.dart';

class HpsApprovalHistoryToApprovalItemMapper {
  static ApprovalItem toApprovalItem(HpsApprovalHistoryItem item) {
    String toStatusText(String status) {
      switch (status) {
        case '2':
          return 'approved';
        case '0':
          return 'rejected';
        case '1':
          return 'pending';
        default:
          return 'in_progress';
      }
    }

    final number = (item.documentNum != null && item.documentNum!.trim().isNotEmpty)
        ? item.documentNum!.trim()
        : 'HPS #${item.id}';

    final date = item.dispoTime ?? item.hpsDate;
    final dateStr =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    return ApprovalItem(
      id: item.id,
      title: number,
      description: item.description,
      creator: item.makerName,
      date: dateStr,
      amount: item.total,
      status: toStatusText(item.status),
      timeline: const <ApprovalStep>[],
      document: item.document,
      serviceType: 'hps',
    );
  }
}


