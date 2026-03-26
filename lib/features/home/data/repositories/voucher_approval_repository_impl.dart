import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../domain/entities/voucher_approval_history_item.dart';
import '../../domain/entities/voucher_need_action_item.dart';
import '../../domain/entities/voucher_submit_disposition_request.dart';
import '../../domain/repositories/voucher_approval_repository.dart';

class VoucherApprovalRepositoryImpl implements VoucherApprovalRepository {
  @override
  Future<List<VoucherApprovalHistoryItem>> getApprovalHistory({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      print('Fetching Voucher approval history with limit=$limit, offset=$offset');

      final endpoint = '${ApiConstants.voucherHistoryEndpoint}?limit=$limit&offset=$offset';
      print('Voucher Approval History Endpoint: $endpoint');

      final response = await ApiService.getSpp(endpoint);

      print('Voucher Approval History API Response received');
      print('Response status: ${response['status']}');
      print('Response message: ${response['message']}');

      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;

        if (data == null || data.isEmpty) {
          print('Voucher approval history data is empty');
          return [];
        }

        print('Voucher approval history data count: ${data.length}');
        print('First item sample: ${data.isNotEmpty ? data[0] : 'N/A'}');

        try {
          final items = data
              .map((item) {
                try {
                  return VoucherApprovalHistoryItem.fromJson(
                      item as Map<String, dynamic>);
                } catch (e) {
                  print('Error parsing voucher item: $e');
                  print('Item data: $item');
                  rethrow;
                }
              })
              .toList();

          print('Successfully parsed ${items.length} items');
          return items;
        } catch (e) {
          print('Error parsing Voucher approval history items: $e');
          rethrow;
        }
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil riwayat approval Voucher';
        print('Voucher Approval History API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching Voucher approval history: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil riwayat approval Voucher: $errorMessage');
      }
    }
  }

  @override
  Future<List<VoucherNeedActionItem>> getNeedActionList() async {
    try {
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }

      print('Fetching Voucher need action list...');

      final response = await ApiService.getSpp(
        ApiConstants.voucherNeedActionEndpoint,
      );

      print('Voucher Need Action API Response received');
      print('Response status: ${response['status']}');
      print('Response message: ${response['message']}');

      if (response['status'] == '200' || response['status'] == 200) {
        final data = response['data'] as List<dynamic>?;

        if (data == null || data.isEmpty) {
          print('Voucher need action data is empty');
          return [];
        }

        print('Voucher need action data count: ${data.length}');
        print('First item sample: ${data.isNotEmpty ? data[0] : 'N/A'}');

        try {
          final items = data
              .map((item) {
                try {
                  return VoucherNeedActionItem.fromJson(
                      item as Map<String, dynamic>);
                } catch (e) {
                  print('Error parsing voucher need action item: $e');
                  print('Item data: $item');
                  rethrow;
                }
              })
              .toList();

          print('Successfully parsed ${items.length} voucher need action items');
          return items;
        } catch (e) {
          print('Error parsing Voucher need action items: $e');
          rethrow;
        }
      } else {
        final message = response['message']?.toString() ?? 'Gagal mengambil data Voucher perlu approval';
        print('Voucher Need Action API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error fetching Voucher need action list: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal mengambil data Voucher perlu approval: $errorMessage');
      }
    }
  }

  @override
  Future<void> submitDisposition(VoucherSubmitDispositionRequest request) async {
    try {
      // Check if SPP token is available
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        throw Exception('SPP Token tidak tersedia. Silakan login ulang untuk mendapatkan token SPP.');
      }
      
      print('Submitting Voucher disposition...');
      print('Request: ${request.toJson()}');
      
      final response = await ApiService.postSpp(
        ApiConstants.sppSubmitDispositionEndpoint,
        request.toJson(),
      );

      print('Voucher Submit Disposition API Response received: ${response['status']}');
      
      if (response['status'] == '200' || response['status'] == 200) {
        print('Voucher disposition submitted successfully');
        return;
      } else {
        final message = response['message']?.toString() ?? 'Gagal submit disposition Voucher';
        print('Voucher Submit Disposition API Error: $message');
        throw Exception(message);
      }
    } catch (e) {
      print('Error submitting Voucher disposition: $e');
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      if (errorMessage.contains('HTTP 500')) {
        throw Exception('Server error (500). Pastikan token SPP valid dan coba lagi.');
      } else if (errorMessage.contains('SPP Token')) {
        throw Exception(errorMessage);
      } else {
        throw Exception('Gagal submit disposition Voucher: $errorMessage');
      }
    }
  }
}

