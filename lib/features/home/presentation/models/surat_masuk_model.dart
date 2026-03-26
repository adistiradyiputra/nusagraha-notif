/// Model untuk item surat masuk dari API Nusareka (eOffice).
/// Tab filter sama seperti web: Prioritas, Semua, Perlu Aksi, Proses, Selesai.
class SuratMasukItem {
  final String id;
  final String noSurat;
  final String hal;
  final String asal;
  final String? tglSurat;
  final String? tahun;
  final String? status;
  final String? statusKeterangan;
  final String? kodeUnik;
  /// Nomor status surat dari API (3=Verifikasi, 4=Proses Disposisi, 7=Selesai, 8=Tidak Ditemukan).
  final String? statusSuratNomor;
  /// Label status untuk tampilan (Dibaca, Terverifikasi, Proses Disposisi, Selesai).
  final String? statusSuratLabel;
  final String? jenisDokumen;
  final String? sifatDokumen;
  /// 1 = Dibaca, 0 = Belum dibaca.
  final String? statusDibaca;
  /// sm_alur_id dari API list (jika ada) untuk POST tandai sudah dibaca saat klik card.
  final String? smAlurId;
  /// sd_id dari API list (jika ada); opsional untuk POST baca.
  final String? sdId;

  const SuratMasukItem({
    required this.id,
    required this.noSurat,
    required this.hal,
    required this.asal,
    this.tglSurat,
    this.tahun,
    this.status,
    this.statusKeterangan,
    this.kodeUnik,
    this.statusSuratNomor,
    this.statusSuratLabel,
    this.jenisDokumen,
    this.sifatDokumen,
    this.statusDibaca,
    this.smAlurId,
    this.sdId,
  });

  factory SuratMasukItem.fromJson(Map<String, dynamic> json) {
    return SuratMasukItem(
      id: json['sm_id']?.toString() ?? '',
      noSurat: json['sm_no_surat']?.toString() ?? '-',
      hal: json['sm_hal']?.toString() ?? '-',
      asal: json['sm_asal']?.toString() ?? '-',
      tglSurat: json['sm_tgl_surat']?.toString(),
      tahun: json['sm_tahun']?.toString(),
      status: json['status']?.toString(),
      statusKeterangan: json['status_surat_keterangan']?.toString(),
      kodeUnik: json['kode_unik']?.toString(),
      statusSuratNomor: json['status_surat_nomor']?.toString(),
      statusSuratLabel: json['status_surat_label']?.toString(),
      jenisDokumen: json['jenis_dokumen']?.toString(),
      sifatDokumen: json['sifat_dokumen']?.toString(),
      statusDibaca: json['status_dibaca']?.toString(),
      smAlurId: json['sm_alur_id']?.toString(),
      sdId: json['sd_id']?.toString(),
    );
  }

  /// Untuk filter tab: normalisasi ke key tab (prioritas, perlu_aksi, proses, selesai).
  /// Selesai = 7 (Selesai) + status_surat_label Dilaksanakan (nomor 9), sama seperti web.
  /// Proses = 4; Perlu Aksi = 3 (Verifikasi) + 8 (Tidak Ditemukan).
  String? get statusTabKey {
    final numor = statusSuratNomor?.trim() ?? '';
    final ket = (statusKeterangan ?? status ?? '').trim().toLowerCase();
    final label = (statusSuratLabel ?? '').trim().toLowerCase();
    if (numor == '7' || ket.contains('selesai') || label.contains('dilaksanakan')) return 'selesai';
    if (numor == '4' || ket.contains('proses disposisi')) return 'proses';
    if (numor == '3' || ket.contains('verifikasi')) return 'perlu_aksi';
    if (numor == '8' || ket.contains('tidak ditemukan')) return 'perlu_aksi';
    // Prioritas: jika API nanti ada sm_penting / prioritas, bisa return 'prioritas'
    return null;
  }
}
