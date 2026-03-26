import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/pengadaan_need_assign_item.dart';

class PengadaanNeedAssignRepositoryImpl {
  Future<List<PengadaanNeedAssignItem>> getNeedAssignList() async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang.');
      }

      final response = await ApiService.getSpp(ApiConstants.pengadaanNeedAssignListEndpoint);

      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        if (data == null || data.isEmpty) return [];
        return data.map((e) => PengadaanNeedAssignItem.fromJson(e as Map<String, dynamic>)).toList();
      }

      final message = response['message']?.toString() ?? 'Gagal mengambil data Perlu Assign Pengadaan';
      throw Exception(message);
    } catch (e) {
      final msg = e.toString().replaceAll('Exception: ', '');
      if (msg.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token Orbid valid dan coba lagi.');
      }
      rethrow;
    }
  }
}


