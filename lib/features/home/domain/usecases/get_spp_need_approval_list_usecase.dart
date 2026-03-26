import '../entities/spp_need_approval_item.dart';
import '../repositories/spp_approval_repository.dart';

class GetSppNeedApprovalListUseCase {
  final SppApprovalRepository repository;

  GetSppNeedApprovalListUseCase(this.repository);

  Future<List<SppNeedApprovalItem>> execute() async {
    return await repository.getNeedApprovalList();
  }
}

