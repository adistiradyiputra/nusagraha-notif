import 'dart:convert';

/// Satu penerima dalam detail surat keluar (dari sk_kepada JSON array).
class SuratKeluarDetailRecipient {
  final String nama;
  final String? statusTembusan; // "0" = utama, "1" = tembusan
  final String? flag;
  final String? tipe;

  const SuratKeluarDetailRecipient({
    required this.nama,
    this.statusTembusan,
    this.flag,
    this.tipe,
  });

  bool get isTembusan => statusTembusan == '1';

  static SuratKeluarDetailRecipient? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final nama = json['nama']?.toString().trim();
    if (nama == null || nama.isEmpty) return null;
    return SuratKeluarDetailRecipient(
      nama: nama,
      statusTembusan: json['status_tembusan']?.toString(),
      flag: json['flag']?.toString(),
      tipe: json['tipe']?.toString(),
    );
  }
}

/// Base URL untuk file surat keluar (file_dst): https://office.rpn.co.id
const String suratKeluarFileBaseUrl = 'https://office.rpn.co.id';

/// Satu file lampiran dalam detail surat keluar.
class SuratKeluarDetailFile {
  final String skFileId;
  final String? fileKode;
  final String? fileDst;
  final String keterangan;
  final String? type;
  final String? flag;
  final String? size;
  final String? downloadUrl;
  final String? viewUrl;

  const SuratKeluarDetailFile({
    required this.skFileId,
    this.fileKode,
    this.fileDst,
    required this.keterangan,
    this.type,
    this.flag,
    this.size,
    this.downloadUrl,
    this.viewUrl,
  });

  /// URL untuk buka/unduh: https://office.rpn.co.id/files/...
  String? get fileUrl {
    if (fileDst == null || fileDst!.trim().isEmpty) return null;
    final path = fileDst!.startsWith('/') ? fileDst!.substring(1) : fileDst!;
    return '$suratKeluarFileBaseUrl/$path';
  }

  static SuratKeluarDetailFile? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['sk_file_id']?.toString();
    if (id == null || id.isEmpty) return null;
    return SuratKeluarDetailFile(
      skFileId: id,
      fileKode: json['file_kode']?.toString(),
      fileDst: json['file_dst']?.toString(),
      keterangan: json['keterangan']?.toString() ?? 'Lampiran',
      type: json['type']?.toString(),
      flag: json['flag']?.toString(),
      size: json['size']?.toString(),
      downloadUrl: json['download_url']?.toString(),
      viewUrl: json['view_url']?.toString(),
    );
  }
}

/// Model untuk response API Detail Surat Keluar (GET /api/surat-keluar/{sk_id}).
class SuratKeluarDetail {
  final String skId;
  final String? kodeUnik;
  final String? noSurat;
  final String? tglSurat;
  final String? tahun;
  final String? kepadaRaw;
  final String hal;
  final String? isiSuratHtml;
  final String? statusSuratNomor;
  final String? statusSuratKeterangan;
  final String? status;
  final List<SuratKeluarDetailRecipient> recipients;
  final List<SuratKeluarDetailFile> files;

  const SuratKeluarDetail({
    required this.skId,
    this.kodeUnik,
    this.noSurat,
    this.tglSurat,
    this.tahun,
    this.kepadaRaw,
    required this.hal,
    this.isiSuratHtml,
    this.statusSuratNomor,
    this.statusSuratKeterangan,
    this.status,
    required this.recipients,
    required this.files,
  });

  /// Parse sk_kepada (JSON array string) ke list penerima.
  static List<SuratKeluarDetailRecipient> _parseKepada(String? raw) {
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = json.decode(raw);
      if (decoded is! List) return [];
      final list = <SuratKeluarDetailRecipient>[];
      for (final e in decoded) {
        final r = SuratKeluarDetailRecipient.fromJson(e);
        if (r != null) list.add(r);
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  static List<SuratKeluarDetailFile> _parseFiles(dynamic raw) {
    if (raw is! List) return [];
    final list = <SuratKeluarDetailFile>[];
    for (final e in raw) {
      final f = SuratKeluarDetailFile.fromJson(e);
      if (f != null) list.add(f);
    }
    return list;
  }

  factory SuratKeluarDetail.fromJson(Map<String, dynamic> json) {
    final kepadaRaw = json['sk_kepada']?.toString();
    return SuratKeluarDetail(
      skId: json['sk_id']?.toString() ?? '',
      kodeUnik: json['kode_unik']?.toString(),
      noSurat: json['sk_no_surat']?.toString(),
      tglSurat: json['sk_tgl_surat']?.toString(),
      tahun: json['sk_tahun']?.toString(),
      kepadaRaw: kepadaRaw,
      hal: json['sk_hal']?.toString() ?? '-',
      isiSuratHtml: json['sk_isi_surat']?.toString(),
      statusSuratNomor: json['status_surat_nomor']?.toString(),
      statusSuratKeterangan: json['status_surat_keterangan']?.toString(),
      status: json['status']?.toString(),
      recipients: _parseKepada(kepadaRaw),
      files: _parseFiles(json['files']),
    );
  }

  /// Status yang ditampilkan di UI. TTE → "Ditandatangan secara Elektronik". Setelah batal TTD: "2" + "Ditandatangani" → "Proses Koreksi".
  String get displayStatusKeterangan {
    final nomor = statusSuratNomor?.trim() ?? '';
    final ket = (statusSuratKeterangan ?? status ?? '').trim();
    if (ket.toUpperCase() == 'TTE') return 'Ditandatangan secara Elektronik';
    if (nomor == '2' && ket.toLowerCase().contains('ditandatangani')) return 'Proses Koreksi';
    return ket.isNotEmpty ? ket : '-';
  }

  /// Dari response API: { success, msg, result: { ... } }
  static SuratKeluarDetail? fromApiResponse(Map<String, dynamic> response) {
    final result = response['result'];
    if (result is! Map<String, dynamic>) return null;
    return SuratKeluarDetail.fromJson(result);
  }
}
