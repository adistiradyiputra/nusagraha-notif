import '../../domain/entities/spp_need_approval_item.dart';
import '../../domain/entities/spp_detail_item.dart';
import '../../domain/entities/spp_approval_history_item.dart';
import '../../domain/entities/spp_submit_disposition_request.dart';
import '../../domain/repositories/spp_approval_repository.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import 'spp_rejected_cache.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class SppApprovalRepositoryImpl implements SppApprovalRepository {
  @override
  Future<List<SppNeedApprovalItem>> getNeedApprovalList() async {
    try {
      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching SPP need approval list...');
      print('SPP Token length: ${ApiService.sppToken?.length ?? 0}');
      
      final response = await ApiService.getSpp(
        ApiConstants.sppNeedApprovalListEndpoint,
      );

      print('SPP API Response received: ${response['status']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        
        if (data == null || data.isEmpty) {
          print('SPP data is empty');
          return [];
        }

        print('SPP data count: ${data.length}');
        final list = data
            .map((item) => SppNeedApprovalItem.fromJson(
                item as Map<String, dynamic>))
            .where((item) => !_isSppDikembalikan(item))
            .toList();
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil data SPP';
        print('SPP API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching SPP need approval list: $e');
      // Re-throw dengan pesan yang lebih jelas
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil data SPP: $errorMessage');
      }
    }
  }

  @override
  Future<SppDetailItem> getSppDetail(String id) async {
    try {
      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching SPP detail for ID: $id');
      
      final response = await ApiService.getSpp(
        '${ApiConstants.sppDetailEndpoint}?id=$id',
      );

      print('SPP Detail API Response received: ${response['status']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as Map<String, dynamic>?;
        
        if (data == null) {
          throw Exception('Data detail SPP tidak ditemukan');
        }

        _registerRejectedIfAny(data);
        return SppDetailItem.fromJson(data);
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil detail SPP';
        print('SPP Detail API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching SPP detail: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil detail SPP: $errorMessage');
      }
    }
  }

  @override
  Future<String> getSppDakungBase64(String dakungName) async {
    try {
      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching SPP dakung for: $dakungName');
      
      final endpoint = ApiConstants.getSppDakungEndpoint(dakungName);
      final url = Uri.parse('${ApiConstants.sppBaseUrl}$endpoint');
      final headers = ApiService.getSppHeaders();
      
      final response = await http.get(url, headers: headers);
      
      print('SPP Dakung API Response Status: ${response.statusCode}');
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final base64 = data['base64']?.toString();
        
        if (base64 == null || base64.isEmpty) {
          throw Exception('Base64 data tidak ditemukan');
        }
        
        return base64;
      } else {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      print('Error fetching SPP dakung: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil dokumen pendukung: $errorMessage');
      }
    }
  }

  @override
  Future<List<SppApprovalHistoryItem>> getApprovalHistory({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching SPP approval history with limit=$limit, offset=$offset');
      
      final endpoint = '${ApiConstants.sppApprovalHistoryEndpoint}?limit=$limit&offset=$offset';
      print('SPP Approval History Endpoint: $endpoint');
      
      final response = await ApiService.getSpp(endpoint);

      print('SPP Approval History API Response received');
      print('Response status: ${response['status']}');
      print('Response message: ${response['message']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        
        if (data == null || data.isEmpty) {
          print('SPP approval history data is empty');
          return [];
        }

        print('SPP approval history data count: ${data.length}');
        print('First item sample: ${data.isNotEmpty ? data[0] : 'N/A'}');

        // Isi cache rejected untuk N item pertama agar list langsung tampil Ditolak tanpa perlu tap Timeline
        await _enrichRejectedCacheFromDetails(data, maxItems: 15);

        try {
          final items = data
              .map((item) {
                try {
                  final raw = item as Map<String, dynamic>;
                  // Bila list API bungkus per item dalam "data" (sama seperti response detail)
                  final toNormalize = raw['data'] is Map
                      ? raw['data'] as Map<String, dynamic>
                      : raw;
                  final map = _normalizeSppHistoryItem(toNormalize);
                  return SppApprovalHistoryItem.fromJson(map);
                } catch (e) {
                  print('Error parsing item: $e');
                  print('Item data: $item');
                  rethrow;
                }
              })
              .toList();

          print('Successfully parsed ${items.length} items');
          items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return items;
        } catch (e) {
          print('Error parsing SPP approval history items: $e');
          rethrow;
        }
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil riwayat approval SPP';
        print('SPP Approval History API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching SPP approval history: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil riwayat approval SPP: $errorMessage');
      }
    }
  }

  @override
  Future<List<SppApprovalHistoryItem>> getMySubmissionsList() async {
    try {
      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching SPP my submissions list...');
      print('SPP Token length: ${ApiService.sppToken?.length ?? 0}');
      
      final response = await ApiService.getSpp(
        ApiConstants.sppMySubmissionsListEndpoint,
      );

      print('SPP My Submissions API Response received: ${response['status']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        
        if (data == null || data.isEmpty) {
          print('SPP my submissions data is empty');
          return [];
        }

        print('SPP my submissions data count: ${data.length}');

        // Isi cache rejected agar list Pengajuan Saya juga langsung tampil Ditolak
        await _enrichRejectedCacheFromDetails(data, maxItems: 15);

        final list = data
            .map((item) {
              try {
                final raw = item as Map<String, dynamic>;
                final toNormalize = raw['data'] is Map
                    ? raw['data'] as Map<String, dynamic>
                    : raw;
                final normalized = _normalizeSppHistoryItem(toNormalize);
                if (normalized['maker_name'] == null || normalized['maker_name'].toString().isEmpty) {
                  normalized['maker_name'] = _extractMakerNameFromWorkflow(normalized['workflow']?.toString() ?? '');
                }
                return SppApprovalHistoryItem.fromJson(normalized);
              } catch (e) {
                print('Error parsing SPP my submission item: $e');
                print('Item data: $item');
                rethrow;
              }
            })
            .toList();
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil data SPP Pengajuan Saya';
        print('SPP My Submissions API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching SPP my submissions list: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil data SPP Pengajuan Saya: $errorMessage');
      }
    }
  }

  /// Item yang sudah dikembalikan/ditolak (authorization "Menerima kembali" atau status 0) jangan tampil di Perlu Approval — sama seperti web.
  bool _isSppDikembalikan(SppNeedApprovalItem item) {
    final auth = item.authorization.trim().toLowerCase();
    if (auth == 'menerima kembali') return true;
    final st = item.status.trim();
    if (st == '0') return true;
    return false;
  }

  /// Normalize list item: flatten nested document jika ada, dan set status='0' bila ada dispo/dispoVoucher dengan status reject agar list tampil Ditolak (merah).
  Map<String, dynamic> _normalizeSppHistoryItem(Map<String, dynamic> item) {
    Map<String, dynamic> map;
    if (item.containsKey('document') && item['document'] is Map) {
      final doc = item['document'] as Map<String, dynamic>;
      map = Map<String, dynamic>.from(doc);
    } else {
      map = Map<String, dynamic>.from(item);
    }
    bool hasRejected = false;
    final dispoList = (item['dispo'] ?? map['dispo']) as List<dynamic>?;
    final dispoVoucherList = (item['dispoVoucher'] ?? map['dispoVoucher']) as List<dynamic>?;
    if (dispoList != null) {
      for (var d in dispoList) {
        if (d is! Map) continue;
        final s = d['status'];
        if (s == '0' || s == 0) {
          hasRejected = true;
          break;
        }
      }
    }
    if (!hasRejected && dispoVoucherList != null) {
      for (var d in dispoVoucherList) {
        if (d is! Map) continue;
        final s = d['status'];
        if (s == '0' || s == 0) {
          hasRejected = true;
          break;
        }
      }
    }
    if (hasRejected) {
      map['status'] = '0';
      map['current_status'] = 'rejected';
    }
    // Pakai cache: dokumen yang pernah dibuka dan di timeline ada rejected → tampil Ditolak di list
    final id = map['id']?.toString() ?? '';
    if (id.isNotEmpty && SppRejectedCache.contains(id)) {
      map['status'] = '0';
      map['current_status'] = 'rejected';
    }
    return map;
  }

  /// Ambil id dokumen dari raw item list (item atau item['data'] atau item['document']['id']).
  static String? _getIdFromListItem(dynamic rawItem) {
    if (rawItem is! Map<String, dynamic>) return null;
    final toNorm = rawItem['data'] is Map
        ? rawItem['data'] as Map<String, dynamic>
        : rawItem;
    final id = toNorm['id']?.toString().trim();
    if (id != null && id.isNotEmpty) return id;
    final doc = toNorm['document'];
    if (doc is Map) return doc['id']?.toString().trim();
    return null;
  }

  /// Fetch detail untuk N item pertama list (parallel); isi SppRejectedCache supaya list langsung tampil Ditolak.
  Future<void> _enrichRejectedCacheFromDetails(List<dynamic> data, {int maxItems = 15}) async {
    final ids = <String>[];
    final n = data.length < maxItems ? data.length : maxItems;
    for (var i = 0; i < n; i++) {
      final id = _getIdFromListItem(data[i]);
      if (id != null && id.isNotEmpty) ids.add(id);
    }
    if (ids.isEmpty) return;
    try {
      await Future.wait(ids.map((id) => getSppDetail(id)));
    } catch (e) {
      print('SPP enrich rejected cache (detail fetch): $e');
      // Jangan gagalkan list; list tetap ditampilkan
    }
  }

  /// Dari response detail SPP, bila ada dispo/dispoVoucher dengan status 0 (rejected), daftarkan id ke cache.
  void _registerRejectedIfAny(Map<String, dynamic> data) {
    final doc = data['document'];
    if (doc is! Map) return;
    final id = doc['id']?.toString() ?? '';
    if (id.isEmpty) return;
    for (final list in [data['dispo'], data['dispoVoucher']]) {
      if (list is! List) continue;
      for (final e in list) {
        if (e is Map && (e['status'] == '0' || e['status'] == 0)) {
          SppRejectedCache.add(id);
          return;
        }
      }
    }
  }

  /// Extract maker name from workflow JSON
  String _extractMakerNameFromWorkflow(String workflowJson) {
    try {
      if (workflowJson.isEmpty) return '';
      final workflowList = json.decode(workflowJson) as List<dynamic>;
      if (workflowList.isNotEmpty) {
        final firstStep = workflowList[0] as Map<String, dynamic>;
        return firstStep['nama']?.toString() ?? '';
      }
    } catch (e) {
      print('Error extracting maker name from workflow: $e');
    }
    return '';
  }

  @override
  Future<void> submitDisposition(SppSubmitDispositionRequest request) async {
    try {
      // Jaga dari frontend: jangan kirim urutan kosong ke backend
      if (request.urutan.trim().isEmpty) {
        throw Exception(
          'Urutan approval kosong. Tidak dapat submit. Pastikan data workflow dan dispo valid.',
        );
      }

      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Submitting SPP disposition...');
      print('Request: ${request.toJson()}');
      
      final response = await ApiService.postSpp(
        ApiConstants.sppSubmitDispositionEndpoint,
        request.toJson(),
      );

      print('SPP Submit Disposition API Response received: ${response['status']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        print('SPP disposition submitted successfully');
        return;
      } else {
        final message = response['message']?.toString() ?? 'Gagal submit disposition SPP';
        print('SPP Submit Disposition API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error submitting SPP disposition: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal submit disposition SPP: $errorMessage');
      }
    }
  }
}

