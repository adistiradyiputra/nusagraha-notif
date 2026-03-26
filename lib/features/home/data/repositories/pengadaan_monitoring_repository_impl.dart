import 'dart:convert';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/pengadaan_monitoring_page.dart';

class PengadaanMonitoringRepositoryImpl {
  Future<PengadaanMonitoringPage> getMonitoringList({
    required String unitNama,
    required int page,
    required int perPage,
  }) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      final encodedUnit = Uri.encodeQueryComponent(unitNama);
      final endpoint =
          '${ApiConstants.pengadaanListEndpoint}?unit_nama=$encodedUnit&page=$page&per_page=$perPage';

      final response = await ApiService.getSpp(endpoint);

      // Some endpoints return numeric 200, some string "200"
      if (response['status'] == '200' || response['status'] == 200) {
        // Ensure we have Map<String, dynamic>
        final map = json.decode(json.encode(response)) as Map<String, dynamic>;
        return PengadaanMonitoringPage.fromJson(map);
      }

      final message = response['message']?.toString() ?? 'Gagal mengambil data monitoring pengadaan';
      throw Exception(message);
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      }
      if (errorMessage.contains('Session expired') || errorMessage.contains('login ulang')) {
        rethrow;
      }
      throw Exception('Gagal mengambil data monitoring pengadaan: $errorMessage');
    }
  }
}


