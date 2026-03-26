/// Model untuk item list disposisi surat masuk (API GET /api/surat-masuk/disposisi).
/// Response: result.data[] dengan sm_no_surat, sm_hal, sm_asal, sm_tgl_surat, status, pendispo_nama, dll.
class DisposisiListItem {
  final String smAlurId;
  final String smId;
  final String noSurat;
  final String hal;
  final String asal;
  final String? tglSurat;
  final String? tglTerima;
  final String kodeUnik;
  final String sdId;
  final String? statusSuratNomor;
  final String? statusSuratKeterangan;
  final String? statusSuratLabel;
  final String? statusDibacaLabel;
  final String? status;
  /// status_aksi dari API: 0=Belum/Batal, 1=Mendisposisikan, 2=Kembalikan, 3=Tutup Disposisi, 4=Tandai Selesai
  final String? statusAksi;
  final String? pendispoNama;
  final String? pendispoJabatan;

  const DisposisiListItem({
    required this.smAlurId,
    required this.smId,
    required this.noSurat,
    required this.hal,
    required this.asal,
    this.tglSurat,
    this.tglTerima,
    required this.kodeUnik,
    required this.sdId,
    this.statusSuratNomor,
    this.statusSuratKeterangan,
    this.statusSuratLabel,
    this.statusDibacaLabel,
    this.status,
    this.statusAksi,
    this.pendispoNama,
    this.pendispoJabatan,
  });

  factory DisposisiListItem.fromJson(Map<String, dynamic> json) {
    return DisposisiListItem(
      smAlurId: (json['sm_alur_id'] ?? '').toString(),
      smId: (json['sm_id'] ?? '').toString(),
      noSurat: (json['sm_no_surat'] ?? '-').toString(),
      hal: (json['sm_hal'] ?? '-').toString(),
      asal: (json['sm_asal'] ?? '-').toString(),
      tglSurat: json['sm_tgl_surat']?.toString(),
      tglTerima: json['sm_tgl_terima']?.toString(),
      kodeUnik: (json['kode_unik'] ?? '').toString(),
      sdId: (json['sd_id'] ?? '').toString(),
      statusSuratNomor: json['status_surat_nomor']?.toString(),
      statusSuratKeterangan: json['status_surat_keterangan']?.toString(),
      statusSuratLabel: json['status_surat_label']?.toString(),
      statusDibacaLabel: json['status_dibaca_label']?.toString(),
      status: json['status']?.toString(),
      statusAksi: json['status_aksi']?.toString(),
      pendispoNama: json['pendispo_nama']?.toString(),
      pendispoJabatan: json['pendispo_jabatan']?.toString(),
    );
  }

  /// Id untuk buka detail (sm_id atau kode_unik).
  String get id => smId.trim().isNotEmpty ? smId : kodeUnik;

  /// Label status untuk badge (satu di pojok kanan atas).
  /// Tab Selesai (Dilaksanakan): tampilkan "Dilaksanakan" hijau. Tab Proses: tampilkan "Proses Disposisi" kuning. Bukan status baca (Dibaca/Belum Dibaca).
  String get statusLabel {
    final ket = (statusSuratKeterangan ?? '').trim().toLowerCase();
    final numor = statusSuratNomor?.trim() ?? '';
    if (ket.contains('dilaksanakan') || numor == '9') {
      return statusSuratKeterangan?.trim().isNotEmpty == true
          ? statusSuratKeterangan!
          : 'Dilaksanakan';
    }
    if (numor == '4' || ket.contains('proses disposisi')) {
      return statusSuratKeterangan?.trim().isNotEmpty == true
          ? statusSuratKeterangan!
          : 'Proses Disposisi';
    }
    return statusDibacaLabel ?? statusSuratKeterangan ?? status ?? '';
  }

  /// Untuk filter tab: prioritas, semua, perlu_aksi, proses, selesai (sesuai web).
  /// Tab Selesai di web = hanya status "Dilaksanakan" (3 surat).
  String? get statusTabKey {
    final numor = statusSuratNomor?.trim() ?? '';
    final ket = (statusSuratKeterangan ?? status ?? '').trim().toLowerCase();
    final label = (statusSuratLabel ?? '').trim().toLowerCase();
    if (ket.contains('dilaksanakan') || label.contains('dilaksanakan')) return 'selesai';
    if (numor == '4' || ket.contains('proses disposisi')) return 'proses';
    if (numor == '3' || ket.contains('verifikasi')) return 'perlu_aksi';
    if (numor == '8' || ket.contains('tidak ditemukan')) return 'perlu_aksi';
    if (ket.contains('dibaca')) return 'perlu_aksi';
    return null;
  }

  /// True bila disposisi sudah selesai (status_aksi 3 = Tutup Disposisi).
  bool get isSelesai =>
      (statusAksi?.trim() == '3') ||
      (statusSuratNomor?.trim() == '9') ||
      (statusSuratKeterangan?.toLowerCase().contains('dilaksanakan') == true) ||
      (statusSuratKeterangan?.toLowerCase().contains('selesai') == true);
}
