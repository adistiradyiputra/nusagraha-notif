import 'dart:convert';

/// Model untuk timeline surat masuk (alur disposisi).
/// API: GET /api/surat-masuk/timeline/{sm_id} → result.data[].
/// sm_id didapat dari list api/surat-masuk atau dari detail surat masuk.
/// Response: sm_alur_id, sm_alur_keterangan, sm_id, status_dibaca, status_aksi,
/// waktu_dibaca, waktu_aksi, keterangan_aksi, alur_level_deskripsi, jabatan, nama,
/// instruksi (JSON array string), sd_catatan, dll.
/// (status_diterima / waktu_diterima tidak ada di API surat masuk; status_color bisa null.)
class SuratMasukTimelineItem {
  final String smAlurId;
  /// sd_id untuk API tandai dibaca / disposisi (dari response timeline).
  final String sdId;
  final String smAlurKeterangan;
  final String smId;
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
  final String? namaPendispo;
  final String? jabatanPendispo;
  final String? sdCatatan;
  /// Raw dari API: null atau string JSON array, mis. "[\"Untuk ditindaklanjuti\"]"
  final String? instruksi;

  const SuratMasukTimelineItem({
    required this.smAlurId,
    this.sdId = '',
    required this.smAlurKeterangan,
    required this.smId,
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
    this.namaPendispo,
    this.jabatanPendispo,
    this.sdCatatan,
    this.instruksi,
  });

  /// List string hasil parse dari [instruksi] (JSON array). Kosong jika null/invalid.
  List<String> get instruksiList {
    if (instruksi == null || instruksi!.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(instruksi!);
      if (decoded is List) {
        return decoded.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList();
      }
      if (decoded is String) return [decoded];
      return [];
    } catch (_) {
      return [instruksi!];
    }
  }

  factory SuratMasukTimelineItem.fromJson(Map<String, dynamic> json) {
    return SuratMasukTimelineItem(
      smAlurId: (json['sm_alur_id'] ?? json['alur_id'])?.toString() ?? '',
      sdId: (json['sd_id'] ?? '')?.toString() ?? '',
      smAlurKeterangan: (json['sm_alur_keterangan'] ?? json['alur_keterangan'])?.toString() ?? '',
      smId: (json['sm_id'])?.toString() ?? '',
      alurLevelId: (json['alur_level_id'])?.toString() ?? '',
      jabatanId: (json['jabatan_id'])?.toString() ?? '',
      userId: (json['user_id'])?.toString() ?? '',
      statusDiterima: (json['status_diterima'])?.toString() ?? '0',
      statusDibaca: (json['status_dibaca'])?.toString() ?? '0',
      statusAksi: (json['status_aksi'])?.toString() ?? '0',
      statusPending: (json['status_pending'])?.toString() ?? '0',
      waktuDiterima: json['waktu_diterima']?.toString(),
      waktuDibaca: json['waktu_dibaca']?.toString(),
      waktuAksi: json['waktu_aksi']?.toString(),
      keteranganAksi: json['keterangan_aksi']?.toString(),
      userCreated: (json['user_created'])?.toString() ?? '',
      createdAt: (json['created_at'])?.toString() ?? '',
      alurLevelSort: (json['alur_level_sort'])?.toString() ?? '',
      alurLevelDeskripsi: (json['alur_level_deskripsi'])?.toString() ?? '',
      alurKeterangan: (json['alur_keterangan'])?.toString() ?? '',
      jabatan: (json['jabatan'])?.toString() ?? '',
      jabatanSingkat: (json['jabatan_singkat'])?.toString() ?? '',
      nama: (json['nama'])?.toString() ?? '',
      statusAksiDesc: (json['status_aksi_desc'])?.toString() ?? '',
      statusAksiDesc2: (json['status_aksi_desc_2'])?.toString() ?? '',
      statusColor: (json['status_color'])?.toString() ?? 'info',
      statusIcon: json['status_icon']?.toString(),
      namaPendispo: json['nama_pendispo']?.toString(),
      jabatanPendispo: json['jabatan_pendispo']?.toString(),
      sdCatatan: json['sd_catatan']?.toString(),
      instruksi: json['instruksi']?.toString(),
    );
  }

  static List<SuratMasukTimelineItem> fromApiResponse(dynamic response) {
    try {
      if (response is! Map<String, dynamic>) return [];
      final result = response['result'];
      if (result is! Map<String, dynamic>) return [];
      final data = result['data'];
      if (data is! List) return [];
      return data
          .map((e) {
            if (e is! Map<String, dynamic>) return null;
            return SuratMasukTimelineItem.fromJson(e);
          })
          .whereType<SuratMasukTimelineItem>()
          .toList();
    } catch (_) {
      return [];
    }
  }
}
