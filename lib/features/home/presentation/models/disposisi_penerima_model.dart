/// Satu penerima disposisi dari API GET /api/surat-masuk/disposisi/penerima?sm_alur_id=...
/// Dipakai untuk field "Kepada" di modal Disposisikan.
class DisposisiPenerimaItem {
  final String userId;
  final String jabatanId;
  final String levelSort;
  final String nama;
  final String jabatan;
  final String jabatanSingkat;
  final String? organisasiNamaSingkat;
  final String? organisasiId;
  final String? userJabatanId;

  const DisposisiPenerimaItem({
    required this.userId,
    required this.jabatanId,
    required this.levelSort,
    required this.nama,
    required this.jabatan,
    required this.jabatanSingkat,
    this.organisasiNamaSingkat,
    this.organisasiId,
    this.userJabatanId,
  });

  /// Teks untuk tampilan di list/dropdown (nama + jabatan).
  String get displayLabel {
    final j = jabatanSingkat.isNotEmpty ? jabatanSingkat : jabatan;
    return j.isNotEmpty ? '$nama ($j)' : nama;
  }

  factory DisposisiPenerimaItem.fromJson(Map<String, dynamic> json) {
    return DisposisiPenerimaItem(
      userId: (json['user_id'])?.toString() ?? '',
      jabatanId: (json['jabatan_id'])?.toString() ?? '',
      levelSort: (json['level_sort'])?.toString() ?? '0',
      nama: (json['nama'])?.toString() ?? '',
      jabatan: (json['jabatan'])?.toString() ?? '',
      jabatanSingkat: (json['jabatan_singkat'])?.toString() ?? '',
      organisasiNamaSingkat: json['organisasi_nama_singkat']?.toString(),
      organisasiId: json['organisasi_id']?.toString(),
      userJabatanId: json['user_jabatan_id']?.toString(),
    );
  }

  /// Untuk body POST simpan: { "jabatan_id": int, "user_id": string, "level_sort": int }
  Map<String, dynamic> toPostItem() {
    return {
      'jabatan_id': int.tryParse(jabatanId) ?? 0,
      'user_id': userId,
      'level_sort': int.tryParse(levelSort) ?? 0,
    };
  }

  static List<DisposisiPenerimaItem> fromApiResponse(dynamic response) {
    try {
      if (response is! Map<String, dynamic>) return [];
      final result = response['result'];
      List<dynamic> data = [];
      if (result is List) {
        data = result;
      } else if (result is Map<String, dynamic> && result['data'] is List) {
        data = result['data'] as List<dynamic>;
      } else if (result is Map<String, dynamic>) {
        final d = result['data'];
        if (d is List) data = d;
      }
      return data
          .map((e) {
            if (e is! Map<String, dynamic>) return null;
            return DisposisiPenerimaItem.fromJson(e);
          })
          .whereType<DisposisiPenerimaItem>()
          .where((e) => e.userId.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }
}
