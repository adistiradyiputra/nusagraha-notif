import '../entities/spp_approval_history_item.dart';
import '../repositories/spp_approval_repository.dart';

class GetSppApprovalHistoryUseCase {
  final SppApprovalRepository repository;

  GetSppApprovalHistoryUseCase(this.repository);

  Future<List<SppApprovalHistoryItem>> execute({
    int limit = 50,
    int offset = 0,
  }) async {
    return await repository.getApprovalHistory(
      limit: limit,
      offset: offset,
    );
  }
}

