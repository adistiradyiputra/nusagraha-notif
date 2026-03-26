/// Model untuk timeline surat keluar.
class SuratKeluarTimelineItem {
  final String skAlurId;
  final String skAlurKeterangan;
  final String skId;
  final String alurLevelId;
  final String jabatanId;
  final String userId;
  final String statusDiterima;
  final String statusDibaca;
  final String statusAksi;
  final String statusPending;
  final String? waktuDiterima;
  final String? waktuDibaca;
  final String? waktuAksi;
  final String? keteranganAksi;
  final String userCreated;
  final String createdAt;
  final String alurLevelSort;
  final String alurLevelDeskripsi;
  final String alurKeterangan;
  final String jabatan;
  final String jabatanSingkat;
  final String nama;
  final String statusAksiDesc;
  final String statusAksiDesc2;
  final String statusColor;
  final String? statusIcon;

  const SuratKeluarTimelineItem({
    required this.skAlurId,
    required this.skAlurKeterangan,
    required this.skId,
    required this.alurLevelId,
    required this.jabatanId,
    required this.userId,
    required this.statusDiterima,
    required this.statusDibaca,
    required this.statusAksi,
    required this.statusPending,
    this.waktuDiterima,
    this.waktuDibaca,
    this.waktuAksi,
    this.keteranganAksi,
    required this.userCreated,
    required this.createdAt,
    required this.alurLevelSort,
    required this.alurLevelDeskripsi,
    required this.alurKeterangan,
    required this.jabatan,
    required this.jabatanSingkat,
    required this.nama,
    required this.statusAksiDesc,
    required this.statusAksiDesc2,
    required this.statusColor,
    this.statusIcon,
  });

  factory SuratKeluarTimelineItem.fromJson(Map<String, dynamic> json) {
    return SuratKeluarTimelineItem(
      skAlurId: json['sk_alur_id']?.toString() ?? '',
      skAlurKeterangan: json['sk_alur_keterangan']?.toString() ?? '',
      skId: json['sk_id']?.toString() ?? '',
      alurLevelId: json['alur_level_id']?.toString() ?? '',
      jabatanId: json['jabatan_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      statusDiterima: json['status_diterima']?.toString() ?? '0',
      statusDibaca: json['status_dibaca']?.toString() ?? '0',
      statusAksi: json['status_aksi']?.toString() ?? '0',
      statusPending: json['status_pending']?.toString() ?? '0',
      waktuDiterima: json['waktu_diterima']?.toString(),
      waktuDibaca: json['waktu_dibaca']?.toString(),
      waktuAksi: json['waktu_aksi']?.toString(),
      keteranganAksi: json['keterangan_aksi']?.toString(),
      userCreated: json['user_created']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
      alurLevelSort: json['alur_level_sort']?.toString() ?? '',
      alurLevelDeskripsi: json['alur_level_deskripsi']?.toString() ?? '',
      alurKeterangan: json['alur_keterangan']?.toString() ?? '',
      jabatan: json['jabatan']?.toString() ?? '',
      jabatanSingkat: json['jabatan_singkat']?.toString() ?? '',
      nama: json['nama']?.toString() ?? '',
      statusAksiDesc: json['status_aksi_desc']?.toString() ?? '',
      statusAksiDesc2: json['status_aksi_desc_2']?.toString() ?? '',
      statusColor: json['status_color']?.toString() ?? 'info',
      statusIcon: json['status_icon']?.toString(),
    );
  }

  /// Parse dari API response: { success, msg, result: { data: [...] } }
  static List<SuratKeluarTimelineItem> fromApiResponse(
      Map<String, dynamic> response) {
    try {
      final result = response['result'];
      if (result is! Map<String, dynamic>) return [];
      final data = result['data'];
      if (data is! List) return [];
      return data
          .map((e) {
            if (e is! Map<String, dynamic>) return null;
            return SuratKeluarTimelineItem.fromJson(e);
          })
          .whereType<SuratKeluarTimelineItem>()
          .toList();
    } catch (_) {
      return [];
    }
  }
}
