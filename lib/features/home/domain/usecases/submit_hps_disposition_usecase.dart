import '../entities/hps_submit_disposition_request.dart';
import '../../data/repositories/hps_disposition_repository_impl.dart';

class SubmitHpsDispositionUseCase {
  final HpsDispositionRepositoryImpl repository;

  SubmitHpsDispositionUseCase(this.repository);

  Future<void> execute(HpsSubmitDispositionRequest request) async {
    return repository.submitDisposition(request);
  }
}


