import '../entities/voucher_approval_history_item.dart';
import '../entities/voucher_need_action_item.dart';
import '../entities/voucher_submit_disposition_request.dart';

abstract class VoucherApprovalRepository {
  Future<List<VoucherApprovalHistoryItem>> getApprovalHistory({
    int limit = 50,
    int offset = 0,
  });
  
  Future<List<VoucherNeedActionItem>> getNeedActionList();
  
  Future<void> submitDisposition(VoucherSubmitDispositionRequest request);
}

