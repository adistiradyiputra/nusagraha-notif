import '../entities/ppab_submit_disposition_request.dart';
import '../../data/repositories/ppab_disposition_repository_impl.dart';

class SubmitPpabDispositionUseCase {
  final PpabDispositionRepositoryImpl repository;

  SubmitPpabDispositionUseCase(this.repository);

  Future<void> execute(PpabSubmitDispositionRequest request) async {
    return repository.submitDisposition(request);
  }
}


