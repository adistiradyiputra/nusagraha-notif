/// Model untuk item jabatan dari API GET /api/users/me/jabatan (switch jabatan).
class JabatanItem {
  final String userJabatanId;
  final String jabatanId;
  final String organisasiId;
  final String primary;
  final String active;
  final String jabatanKode;
  final String jabatan;
  final String jabatanSingkat;
  final String levelSort;
  final String organisasiKode;
  final String organisasiNama;

  const JabatanItem({
    required this.userJabatanId,
    required this.jabatanId,
    required this.organisasiId,
    required this.primary,
    required this.active,
    required this.jabatanKode,
    required this.jabatan,
    required this.jabatanSingkat,
    required this.levelSort,
    required this.organisasiKode,
    required this.organisasiNama,
  });

  bool get isActive => active == '1';
  bool get isPrimary => primary == '1';

  factory JabatanItem.fromJson(Map<String, dynamic> json) {
    return JabatanItem(
      userJabatanId: (json['user_jabatan_id'] ?? '').toString(),
      jabatanId: (json['jabatan_id'] ?? '').toString(),
      organisasiId: (json['organisasi_id'] ?? '').toString(),
      primary: (json['primary'] ?? '0').toString(),
      active: (json['active'] ?? '0').toString(),
      jabatanKode: (json['jabatan_kode'] ?? '').toString(),
      jabatan: (json['jabatan'] ?? '').toString(),
      jabatanSingkat: (json['jabatan_singkat'] ?? '').toString(),
      levelSort: (json['level_sort'] ?? '').toString(),
      organisasiKode: (json['organisasi_kode'] ?? '').toString(),
      organisasiNama: (json['organisasi_nama'] ?? '').toString(),
    );
  }

  static List<JabatanItem> fromApiResponse(dynamic response) {
    if (response == null) return [];
    if (response is List) {
      return response
          .map((e) => e is Map<String, dynamic> ? JabatanItem.fromJson(e) : null)
          .whereType<JabatanItem>()
          .toList();
    }
    if (response is Map<String, dynamic>) {
      final result = response['result'];
      if (result is List) {
        return result
            .map((e) => e is Map<String, dynamic> ? JabatanItem.fromJson(e) : null)
            .whereType<JabatanItem>()
            .toList();
      }
    }
    return [];
  }
}
