import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/hps_detail_item.dart';

class HpsDetailRepositoryImpl {
  Future<HpsDetailItem> getHpsDetail(String id) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      final endpoint = '${ApiConstants.hpsDetailEndpoint}?id=$id';
      print('Fetching HPS detail: $endpoint');
      final response = await ApiService.getSpp(endpoint);

      print('HPS Detail API Response received');
      print('Response type: ${response.runtimeType}');
      if (response is Map) {
        print('Response keys: ${response.keys.toList()}');
      }

      if (response['status'] == '200' || response['status'] == 200) {
        // Handle case where data might be List or Map
        final data = response['data'];
        print('HPS Detail data type: ${data.runtimeType}');
        
        Map<String, dynamic> dataMap;
        if (data is List) {
          if (data.isEmpty) {
            throw Exception('HPS detail tidak ditemukan (data kosong)');
          }
          // If data is a list, take the first item
          print('HPS Detail data is List with ${data.length} items, taking first item');
          if (data[0] is Map<String, dynamic>) {
            dataMap = data[0] as Map<String, dynamic>;
          } else {
            throw Exception('Format data HPS tidak valid: List item bukan Map');
          }
        } else if (data is Map<String, dynamic>) {
          // If data is already a map, use it directly
          print('HPS Detail data is Map');
          dataMap = data;
        } else if (data == null) {
          // If data is null, try to use response directly (some APIs return data at root level)
          print('HPS Detail data is null, using response directly');
          if (response is Map<String, dynamic>) {
            dataMap = response;
          } else {
            throw Exception('Format response HPS tidak valid');
          }
        } else {
          throw Exception('Format data HPS tidak valid: ${data.runtimeType}');
        }
        
        print('Parsing HPS Detail with dataMap keys: ${dataMap.keys.toList()}');
        return HpsDetailItem.fromJson(dataMap);
      }

      final message = response['message']?.toString() ?? 'Gagal mengambil detail HPS';
      throw Exception(message);
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      }
      if (errorMessage.contains('Session expired') || errorMessage.contains('login ulang')) {
        rethrow;
      }
      throw Exception('Gagal mengambil detail HPS: $errorMessage');
    }
  }
}


