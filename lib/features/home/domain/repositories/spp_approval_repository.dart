import '../entities/spp_need_approval_item.dart';
import '../entities/spp_detail_item.dart';
import '../entities/spp_approval_history_item.dart';
import '../entities/spp_submit_disposition_request.dart';

abstract class SppApprovalRepository {
  Future<List<SppNeedApprovalItem>> getNeedApprovalList();
  Future<SppDetailItem> getSppDetail(String id);
  Future<String> getSppDakungBase64(String dakungName);
  Future<List<SppApprovalHistoryItem>> getApprovalHistory({
    int limit = 50,
    int offset = 0,
  });
  Future<List<SppApprovalHistoryItem>> getMySubmissionsList();
  Future<void> submitDisposition(SppSubmitDispositionRequest request);
}

