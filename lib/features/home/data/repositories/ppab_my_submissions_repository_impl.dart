import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/ppab_my_submission_item.dart';

class PpabMySubmissionsRepositoryImpl {
  Future<List<PpabMySubmissionItem>> getMySubmissionsList() async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception(
          'SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.',
        );
      }

      final response = await ApiService.getSpp(
        ApiConstants.ppabMySubmissionsListEndpoint,
      );

      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        if (data == null || data.isEmpty) return [];

        return data
            .map((e) => PpabMySubmissionItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      final message =
          response['message']?.toString() ?? 'Gagal mengambil data PPAB Pengajuan Saya';
      throw Exception(message);
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception(
          'Server error (500). Pastikan token SPP valid dan coba lagi.',
        );
      }
      if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      }
      throw Exception('Gagal mengambil data PPAB Pengajuan Saya: $errorMessage');
    }
  }
}


