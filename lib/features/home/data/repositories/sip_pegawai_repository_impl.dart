import '../../../../core/services/api_service.dart';
import '../../domain/entities/sip_pegawai_item.dart';

class SipPegawaiRepositoryImpl {
  Future<List<SipPegawaiItem>> searchPegawaiByNama(String query) async {
    final q = query.trim();
    if (q.length < 4) return [];

    if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
      throw Exception('SPP Token tidak tersedia. Silakan login ulang.');
    }

    final endpoint = '/sip/search/pegawai.nama/$q';
    final response = await ApiService.getSpp(endpoint);

    if (response['status'] == 200 || response['status'] == '200') {
      final data = response['data'] as List<dynamic>?;
      if (data == null || data.isEmpty) return [];
      return data.map((e) => SipPegawaiItem.fromJson(e as Map<String, dynamic>)).toList();
    }

    final msg = response['message']?.toString() ?? 'Gagal mencari pegawai';
    throw Exception(msg);
  }
}


