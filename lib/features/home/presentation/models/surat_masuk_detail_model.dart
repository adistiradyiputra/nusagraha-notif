import 'dart:convert';

/// Satu penerima/disposisi dalam detail surat masuk (jika API mengembalikan array).
class SuratMasukDetailRecipient {
  final String nama;
  final String? statusTembusan;
  final String? jabatan;

  const SuratMasukDetailRecipient({
    required this.nama,
    this.statusTembusan,
    this.jabatan,
  });

  bool get isTembusan => statusTembusan == '1';

  static SuratMasukDetailRecipient? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final nama = json['nama']?.toString().trim();
    if (nama == null || nama.isEmpty) return null;
    return SuratMasukDetailRecipient(
      nama: nama,
      statusTembusan: json['status_tembusan']?.toString(),
      jabatan: json['jabatan']?.toString(),
    );
  }
}

/// Base URL untuk file surat masuk (sama seperti surat keluar).
const String suratMasukFileBaseUrl = 'https://office.rpn.co.id';

/// Satu file lampiran dalam detail surat masuk.
class SuratMasukDetailFile {
  final String fileId;
  final String? fileKode;
  final String? fileDst;
  final String keterangan;
  final String? type;
  final String? flag;
  final String? size;
  final String? fileUrlOverride;

  const SuratMasukDetailFile({
    required this.fileId,
    this.fileKode,
    this.fileDst,
    required this.keterangan,
    this.type,
    this.flag,
    this.size,
    this.fileUrlOverride,
  });

  String? get fileUrl {
    final url = fileUrlOverride?.trim();
    if (url != null && url.isNotEmpty) {
      return url.contains(RegExp(r'^https?://')) ? url : '$suratMasukFileBaseUrl/${url.replaceFirst(RegExp(r'^/'), '')}';
    }
    if (fileDst == null || fileDst!.trim().isEmpty) return null;
    final path = fileDst!.startsWith('/') ? fileDst!.substring(1) : fileDst!;
    return '$suratMasukFileBaseUrl/$path';
  }

  static SuratMasukDetailFile? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final id = (json['sm_file_id'] ?? json['file_id'] ?? json['id'])?.toString();
    if (id == null || id.isEmpty) return null;
    final dst = json['file_dst'] ?? json['sm_file_dst'] ?? json['file_path'];
    final urlOverride = json['file_url'] ?? json['url'];
    return SuratMasukDetailFile(
      fileId: id,
      fileKode: json['file_kode']?.toString(),
      fileDst: dst?.toString(),
      keterangan: json['keterangan']?.toString() ?? 'Surat',
      type: json['type']?.toString(),
      flag: json['flag']?.toString(),
      size: json['size']?.toString(),
      fileUrlOverride: urlOverride?.toString(),
    );
  }
}

/// Model untuk response API Detail Surat Masuk (GET /api/surat-masuk/{sm_id atau kode_unik}).
class SuratMasukDetail {
  final String smId;
  final String? kodeUnik;
  final String? noSurat;
  final String? tglSurat;
  final String? tahun;
  final String? asal;
  final String hal;
  final String? isiSuratHtml;
  final String? statusSuratNomor;
  final String? statusSuratKeterangan;
  final String? status;
  final String? jenisDokumen;
  final String? sifatDokumen;
  final String? kepadaRaw;
  final List<SuratMasukDetailRecipient> recipients;
  final List<SuratMasukDetailFile> files;

  const SuratMasukDetail({
    required this.smId,
    this.kodeUnik,
    this.noSurat,
    this.tglSurat,
    this.tahun,
    this.asal,
    required this.hal,
    this.isiSuratHtml,
    this.statusSuratNomor,
    this.statusSuratKeterangan,
    this.status,
    this.jenisDokumen,
    this.sifatDokumen,
    this.kepadaRaw,
    required this.recipients,
    required this.files,
  });

  static List<SuratMasukDetailRecipient> _parseKepada(String? raw) {
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = json.decode(raw);
      if (decoded is! List) return [];
      final list = <SuratMasukDetailRecipient>[];
      for (final e in decoded) {
        final r = SuratMasukDetailRecipient.fromJson(e);
        if (r != null) list.add(r);
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  static List<SuratMasukDetailFile> _parseFiles(dynamic raw) {
    final list = <dynamic>[];
    if (raw is List) {
      list.addAll(raw);
    } else if (raw is Map<String, dynamic>) {
      list.add(raw);
    }
    final result = <SuratMasukDetailFile>[];
    for (final e in list) {
      final f = SuratMasukDetailFile.fromJson(e);
      if (f != null) result.add(f);
    }
    return result;
  }

  factory SuratMasukDetail.fromJson(Map<String, dynamic> json) {
    final rawKepada = json['sm_kepada'] ?? json['disposisi_tujuan'] ?? json['kepada'];
    List<SuratMasukDetailRecipient> recs = [];
    if (rawKepada is List) {
      for (final e in rawKepada) {
        final r = SuratMasukDetailRecipient.fromJson(e);
        if (r != null) recs.add(r);
      }
    } else if (rawKepada != null) {
      recs = _parseKepada(rawKepada.toString());
    }
    return SuratMasukDetail(
      smId: json['sm_id']?.toString() ?? json['id']?.toString() ?? '',
      kodeUnik: json['kode_unik']?.toString(),
      noSurat: json['sm_no_surat']?.toString() ?? json['no_surat']?.toString(),
      tglSurat: json['sm_tgl_surat']?.toString() ?? json['tgl_surat']?.toString(),
      tahun: json['sm_tahun']?.toString() ?? json['tahun']?.toString(),
      asal: json['sm_asal']?.toString() ?? json['asal']?.toString(),
      hal: json['sm_hal']?.toString() ?? json['perihal']?.toString() ?? '-',
      isiSuratHtml: json['sm_isi_surat']?.toString(),
      statusSuratNomor: json['status_surat_nomor']?.toString(),
      statusSuratKeterangan: json['status_surat_keterangan']?.toString(),
      status: json['status']?.toString(),
      jenisDokumen: json['jenis_dokumen']?.toString(),
      sifatDokumen: json['sifat_dokumen']?.toString(),
      kepadaRaw: rawKepada is String ? rawKepada : null,
      recipients: recs,
      files: _parseFiles(json['files'] ?? json['file'] ?? json['lampiran']),
    );
  }

  /// Dari response API: { success, msg, result: { ... } }
  static SuratMasukDetail? fromApiResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return null;
    final result = response['result'];
    if (result is! Map<String, dynamic>) return null;
    return SuratMasukDetail.fromJson(result);
  }
}
