import '../entities/ppab_need_approval_item.dart';
import '../entities/ppab_detail_item.dart';

abstract class PpabApprovalRepository {
  Future<List<PpabNeedApprovalItem>> getNeedApprovalList();
  Future<String> getPpabDakungBase64(String dakungName);
  Future<List<PpabNeedApprovalItem>> getApprovalHistory({
    int limit = 50,
    int offset = 0,
  });
  Future<PpabDetailItem> getPpabDetail(String id);
  Future<Map<String, dynamic>> generatePr(Map<String, dynamic> payload);
  Future<Map<String, dynamic>> updatePpabFilePr(String id, String filePrBase64);
}

