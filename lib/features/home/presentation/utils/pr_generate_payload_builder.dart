import '../../domain/entities/ppab_detail_item.dart';
import '../../../../core/services/api_service.dart';

class PrGeneratePayloadBuilder {
  /// Build payload for PR generate API from PPAB detail
  static Map<String, dynamic> buildPayload(PpabDetailItem ppabDetail) {
    final doc = ppabDetail.document;
    final dispo = ppabDetail.dispo;
    
    // Format date as YYYY-MM-DD
    String formatDate(DateTime? date) {
      if (date == null) return DateTime.now().toString().split(' ')[0];
      return date.toString().split(' ')[0];
    }
    
    // Build disposition array
    final dispositionList = dispo.map((d) {
      return {
        'id': d.id,
        'document_type': d.documentType,
        'document_id': d.documentId,
        'from': d.from,
        'to': d.to,
        'authorization': d.authorization,
        'authorization_sign': d.authorizationSign,
        'created_at': {
          'date': d.createdAt.toIso8601String(),
          'timezone_type': 3,
          'timezone': 'UTC',
        },
        'created_by': d.createdBy,
        'updated_at': d.updatedAt != null
            ? {
                'date': d.updatedAt!.toIso8601String(),
                'timezone_type': 3,
                'timezone': 'UTC',
              }
            : null,
        'updated_by': d.updatedBy,
        'info': d.info,
        'nama': d.nama,
        'status': d.status,
        'urutan': d.urutan,
      };
    }).toList();
    
    // Build items array
    final itemsList = doc.items.map((item) {
      return {
        'name': item.deskripsi,
        'stock_unit': item.satuan,
        'stock_qty': '0',
        'request_unit': item.satuan,
        'request_qty': item.qty,
        'unit_price': item.nominal,
        'total_price': item.subtotal,
        'note': item.keterangan.isNotEmpty ? item.keterangan : '',
      };
    }).toList();
    
    // Get token from ApiService
    final token = ApiService.sppToken ?? '';
    
    // Build payload
    final payload = {
      'id': doc.id,
      'company_name': 'PT RISET PERKEBUNAN NUSANTARA', // Default value
      'research_center': '', // Can be extracted from user data if available
      'address': '',
      'category': 'Permohonan Barang/Bahan/Alat/Cetakan', // Default value
      'dari': doc.namaBagian.isNotEmpty ? doc.namaBagian : doc.department,
      'date': formatDate(doc.ppabDate),
      'disposition': dispositionList,
      'divisi_bagian': doc.namaBagian.isNotEmpty ? doc.namaBagian : doc.department,
      'document_number': doc.documentNum ?? '',
      'items': itemsList,
      'kepada': '', // Will be filled from workflow if available
      'mengetahui': doc.makerName.isNotEmpty ? doc.makerName : '',
      'mengetahui_date': formatDate(doc.createdAt),
      'mengetahui_jabatan': '', // Can be extracted from user data if available
      'menyetujui': doc.makerName.isNotEmpty ? doc.makerName : '',
      'menyetujui_date': formatDate(doc.createdAt),
      'menyetujui_jabatan': '', // Can be extracted from user data if available
      'number': doc.documentNum ?? '',
      'pemohon': doc.makerName.isNotEmpty ? doc.makerName : '',
      'pemohon_date': formatDate(doc.createdAt),
      'pemohon_jabatan': '', // Can be extracted from user data if available
      'perihal': doc.description.isNotEmpty ? doc.description : '',
      'token': token,
      'workflow': doc.workflow,
    };
    
    return payload;
  }
}
