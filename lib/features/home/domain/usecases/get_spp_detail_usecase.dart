import '../entities/spp_detail_item.dart';
import '../repositories/spp_approval_repository.dart';

class GetSppDetailUseCase {
  final SppApprovalRepository repository;

  GetSppDetailUseCase(this.repository);

  Future<SppDetailItem> call(String id) async {
    return await repository.getSppDetail(id);
  }
}

