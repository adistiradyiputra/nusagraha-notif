import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/ppab_submit_disposition_request.dart';

class PpabDispositionRepositoryImpl {
  Future<void> submitDisposition(PpabSubmitDispositionRequest request) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      final response = await ApiService.postSpp(
        ApiConstants.ppabSubmitDispositionEndpoint,
        request.toJson(),
      );

      if (response['status'] == '200' || response['status'] == 200) {
        return;
      }

      final message =
          response['message']?.toString() ?? 'Gagal submit disposition PPAB';
      throw Exception(message);
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      }
      if (errorMessage.contains('Session expired') || errorMessage.contains('login ulang')) {
        rethrow;
      }
      throw Exception('Gagal submit disposition PPAB: $errorMessage');
    }
  }
}


