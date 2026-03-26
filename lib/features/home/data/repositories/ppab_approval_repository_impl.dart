import '../../domain/entities/ppab_need_approval_item.dart';
import '../../domain/repositories/ppab_approval_repository.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../domain/entities/ppab_detail_item.dart';

class PpabApprovalRepositoryImpl implements PpabApprovalRepository {
  // Cache to avoid re-downloading full list on every "load more"
  // (backend sometimes ignores limit/offset and returns all items).
  static List<dynamic>? _approvalHistoryCache;
  static String? _approvalHistoryCacheToken;
  static int lastApprovalHistoryTotalCount = 0;
  static int lastApprovalHistoryPageSize = 0;

  static void clearApprovalHistoryCache() {
    _approvalHistoryCache = null;
    _approvalHistoryCacheToken = null;
    lastApprovalHistoryTotalCount = 0;
    lastApprovalHistoryPageSize = 0;
  }

  @override
  Future<List<PpabNeedApprovalItem>> getNeedApprovalList() async {
    try {
      // Check if SPP token is available (using same token as SPP)
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching PPAB need approval list...');
      print('SPP Token length: ${ApiService.sppToken?.length ?? 0}');
      
      final response = await ApiService.getSpp(
        ApiConstants.ppabNeedApprovalListEndpoint,
      );

      print('PPAB API Response received: ${response['status']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;
        
        if (data == null || data.isEmpty) {
          print('PPAB data is empty');
          return [];
        }

        print('PPAB data count: ${data.length}');
        return data
            .map((item) {
              try {
                return PpabNeedApprovalItem.fromJson(
                    item as Map<String, dynamic>);
              } catch (e) {
                print('Error parsing PPAB item: $e');
                print('Item data: $item');
                rethrow;
              }
            })
            .toList();
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil data PPAB';
        print('PPAB API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching PPAB need approval list: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil data PPAB: $errorMessage');
      }
    }
  }

  @override
  Future<String> getPpabDakungBase64(String dakungName) async {
    try {
      // Check if SPP token is available (using same token as SPP)
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Fetching PPAB dakung for: $dakungName');
      
      final endpoint = ApiConstants.getPpabDakungEndpoint(dakungName);
      final url = Uri.parse('${ApiConstants.sppBaseUrl}$endpoint');
      final headers = ApiService.getSppHeaders();
      
      final response = await http.get(url, headers: headers);
      
      print('PPAB Dakung API Response Status: ${response.statusCode}');
      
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
      print('Error fetching PPAB dakung: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil dokumen pendukung PPAB: $errorMessage');
      }
    }
  }

  @override
  Future<List<PpabNeedApprovalItem>> getApprovalHistory({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      // Check if SPP token is available (using same token as SPP)
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      final currentToken = ApiService.sppToken;
      final shouldRefreshCache = offset == 0 ||
          _approvalHistoryCache == null ||
          _approvalHistoryCacheToken != currentToken;

      if (shouldRefreshCache) {
        print('Fetching PPAB approval history (refresh cache) with limit=$limit, offset=$offset');

        final endpoint = '${ApiConstants.ppabApprovalHistoryEndpoint}?limit=$limit&offset=$offset';
        print('PPAB Approval History Endpoint: $endpoint');

        final response = await ApiService.getSpp(endpoint);

        print('PPAB Approval History API Response received');
        print('Response status: ${response['status']}');
        print('Response message: ${response['message']}');

        if (response['status'] == '200' || response['status'] == 200) {
          final allData = response['data'] as List<dynamic>?;
        
          if (allData == null || allData.isEmpty) {
            print('PPAB approval history data is empty');
            _approvalHistoryCache = <dynamic>[];
            _approvalHistoryCacheToken = currentToken;
            lastApprovalHistoryTotalCount = 0;
            lastApprovalHistoryPageSize = 0;
            return [];
          }

          _approvalHistoryCache = allData;
          _approvalHistoryCacheToken = currentToken;
          lastApprovalHistoryTotalCount = allData.length;
          print('PPAB approval history total data count: ${allData.length}');
          print('First item sample: ${allData.isNotEmpty ? allData[0] : 'N/A'}');
        } else {
          final message = response['message']?.toString() ?? 'Gagal mengambil riwayat approval PPAB';
          print('PPAB Approval History API Error: $message');
          throw Exception(message);
        }
      } else {
        print('Using cached PPAB approval history data (total=${_approvalHistoryCache?.length ?? 0})');
      }

      final cached = _approvalHistoryCache ?? <dynamic>[];
      lastApprovalHistoryTotalCount = cached.length;

      if (cached.isEmpty) {
        lastApprovalHistoryPageSize = 0;
        return [];
      }

      // Always page based on requested limit (mobile wants fast initial load).
      // Backend may ignore limit/offset and return all; we still slice client-side.
      final int effectiveLimit = limit > 0 ? limit : cached.length;
      lastApprovalHistoryPageSize = effectiveLimit;

      final start = offset < 0 ? 0 : offset;
      if (start >= cached.length) {
        return [];
      }
      final end = (start + effectiveLimit) > cached.length ? cached.length : (start + effectiveLimit);
      final pageData = cached.sublist(start, end);
      print('PPAB approval history page slice: start=$start end=$end (effectiveLimit=$effectiveLimit offset=$offset total=${cached.length})');
        
      try {
        final items = pageData
            .map((item) {
              try {
                return PpabNeedApprovalItem.fromJson(
                    item as Map<String, dynamic>);
              } catch (e) {
                print('Error parsing PPAB approval history item: $e');
                print('Item data: $item');
                rethrow;
              }
            })
            .toList();
        
        print('Successfully parsed ${items.length} PPAB approval history items');
        return items;
      } catch (e) {
        print('Error parsing PPAB approval history items: $e');
        rethrow;
      }
    } catch (e) {
      print('Error fetching PPAB approval history: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil riwayat approval PPAB: $errorMessage');
      }
    }
  }

  @override
  Future<PpabDetailItem> getPpabDetail(String id) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      final endpoint = '${ApiConstants.ppabDetailEndpoint}?id=$id';
      print('Fetching PPAB detail: $endpoint');

      final response = await ApiService.getSpp(endpoint);
      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as Map<String, dynamic>?;
        if (data == null) {
          throw Exception('Data detail PPAB kosong');
        }
        return PpabDetailItem.fromJson(data);
      }

      final message = response['message']?.toString() ?? 'Gagal mengambil detail PPAB';
      throw Exception(message);
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      }
      throw Exception('Gagal mengambil detail PPAB: $errorMessage');
    }
  }

  @override
  Future<Map<String, dynamic>> generatePr(Map<String, dynamic> payload) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      print('Generating PR with payload: ${json.encode(payload)}');
      
      // Use postOrbid instead of postSpp because endpoint is on orbid.rpn.co.id
      final response = await ApiService.postOrbid(
        ApiConstants.prGenerateEndpoint,
        payload,
      );

      print('PR Generate API Response: ${response['status']}');
      
      // Orbid API returns status: "success" instead of "200"
      if (response['status'] == 'success' || response['status'] == '200' || response['status'] == 200) {
        return response;
      } else {
        final message = response['message']?.toString() ?? 'Gagal Reload PDF';
        print('PR Generate API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error generating PR: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      }
      throw Exception('Gagal Reload PDF: $errorMessage');
    }
  }

  @override
  Future<Map<String, dynamic>> updatePpabFilePr(String id, String filePrBase64) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      print('Updating PPAB file PR for id: $id');
      
      // Build payload for update API
      final payload = {
        'id': id,
        'file_pr': filePrBase64,
      };

      print('PPAB Update Payload: ${json.encode(payload).substring(0, 100)}...'); // Log first 100 chars only
      
      // Use postSpp because endpoint is on apigw.rpn.co.id
      final response = await ApiService.postSpp(
        ApiConstants.ppabUpdateEndpoint,
        payload,
      );

      print('PPAB Update API Response Status: ${response['status']}');
      
      // Check if update was successful
      if (response['status'] == '200' || response['status'] == 200 || response['status'] == 'success') {
        return response;
      } else {
        final message = response['message']?.toString() ?? 'Gagal update file PR';
        print('PPAB Update API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error updating PPAB file PR: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      }
      throw Exception('Gagal update file PR: $errorMessage');
    }
  }
}

