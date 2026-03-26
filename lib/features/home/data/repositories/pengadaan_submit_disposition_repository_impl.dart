import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';

class PengadaanSubmitDispositionRepositoryImpl {
  Future<void> submit({
    required String documentId,
    required String dispositionId,
    required String toNik,
    required String authorization,
    required String status,
  }) async {
    if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
      throw Exception('SPP Token tidak tersedia. Silakan login ulang.');
    }

    final body = <String, dynamic>{
      'document-type': 'hps',
      'document-id': documentId,
      'id': dispositionId,
      'status': status,
      'info': '',
      'to': toNik,
      'authorization': authorization,
      'authorization-sign': '',
    };

    final response = await ApiService.postSpp(ApiConstants.ppabSubmitDispositionEndpoint, body);

    if (response['status'] == '200' || response['status'] == 200) {
      return;
    }

    final msg = response['message']?.toString() ?? 'Gagal submit disposition pengadaan';
    throw Exception(msg);
  }
}


