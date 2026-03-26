import '../entities/voucher_submit_disposition_request.dart';
import '../repositories/voucher_approval_repository.dart';

class SubmitVoucherDispositionUseCase {
  final VoucherApprovalRepository repository;

  SubmitVoucherDispositionUseCase(this.repository);

  Future<void> execute(VoucherSubmitDispositionRequest request) async {
    return await repository.submitDisposition(request);
  }
}

