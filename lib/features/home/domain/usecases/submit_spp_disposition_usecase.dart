import '../entities/spp_submit_disposition_request.dart';
import '../repositories/spp_approval_repository.dart';

class SubmitSppDispositionUseCase {
  final SppApprovalRepository repository;

  SubmitSppDispositionUseCase(this.repository);

  Future<void> execute(SppSubmitDispositionRequest request) async {
    return await repository.submitDisposition(request);
  }
}

