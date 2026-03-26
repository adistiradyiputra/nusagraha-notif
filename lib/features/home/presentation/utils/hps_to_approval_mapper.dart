import '../widgets/approval_widget.dart';
import '../../domain/entities/hps_need_approval_item.dart';

class HpsToApprovalMapper {
  static ApprovalItem toApprovalItem(HpsNeedApprovalItem hpsItem) {
    final dateStr = _formatDate(hpsItem.hpsDate);

    final itemsText = hpsItem.items.isEmpty
        ? ''
        : hpsItem.items.map((e) => e.deskripsi).where((s) => s.trim().isNotEmpty).join('; ');

    return ApprovalItem(
      id: hpsItem.id,
      title: hpsItem.description,
      description: itemsText,
      creator: hpsItem.makerName,
      date: dateStr,
      amount: hpsItem.total,
      status: 'Pending',
      timeline: const <ApprovalStep>[],
      document: hpsItem.document,
      serviceType: 'hps',
      // Reuse PPAB/PR fields not needed here; file is available in entity if later needed.
    );
  }

  static String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }
}


