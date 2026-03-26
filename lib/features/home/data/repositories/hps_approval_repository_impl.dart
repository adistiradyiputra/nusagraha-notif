import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/hps_need_approval_item.dart';

class HpsApprovalRepositoryImpl {
  Future<List<HpsNeedApprovalItem>> getNeedApprovalList() async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      final response = await ApiService.getSpp(
        ApiConstants.hpsNeedApprovalListEndpoint,
      );

      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        if (data == null || data.isEmpty) return [];

        return data
            .map((e) => HpsNeedApprovalItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      final message = response['message']?.toString() ?? 'Gagal mengambil data HPS';
      throw Exception(message);
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      }
      if (errorMessage.contains('Session expired') || errorMessage.contains('login ulang')) {
        rethrow;
      }
      throw Exception('Gagal mengambil data HPS: $errorMessage');
    }
  }
}


