import 'dart:convert';

/// Model untuk item koreksi surat dari API GET /api/surat-keluar/koreksi.
/// Response: { "success", "msg", "result": { "data": [...], "total", "page", "limit" } }
class KoreksiSuratItem {
  final String skId;
  final String? kodeUnik;
  final String? skNoSurat;
  final String? skTglSurat;
  final String? skKepadaRaw;
  final String? skTahun;
  final String skHal;
  final String? lastKoreksiId;
  final String? statusSuratNomor;
  final String? statusSuratKeterangan;
  final String? skAlurId;
  final String? alurStatusAksi;

  const KoreksiSuratItem({
    required this.skId,
    this.kodeUnik,
    this.skNoSurat,
    this.skTglSurat,
    this.skKepadaRaw,
    this.skTahun,
    required this.skHal,
    this.lastKoreksiId,
    this.statusSuratNomor,
    this.statusSuratKeterangan,
    this.skAlurId,
    this.alurStatusAksi,
  });

  factory KoreksiSuratItem.fromJson(Map<String, dynamic> json) {
    return KoreksiSuratItem(
      skId: json['sk_id']?.toString() ?? '',
      kodeUnik: json['kode_unik']?.toString(),
      skNoSurat: json['sk_no_surat']?.toString(),
      skTglSurat: json['sk_tgl_surat']?.toString(),
      skKepadaRaw: json['sk_kepada']?.toString(),
      skTahun: json['sk_tahun']?.toString(),
      skHal: json['sk_hal']?.toString() ?? '-',
      lastKoreksiId: json['last_koreksi_id']?.toString(),
      statusSuratNomor: json['status_surat_nomor']?.toString(),
      statusSuratKeterangan: json['status_surat_keterangan']?.toString(),
      skAlurId: json['sk_alur_id']?.toString(),
      alurStatusAksi: json['alur_status_aksi']?.toString(),
    );
  }

  /// Status yang ditampilkan di UI. TTE → "Ditandatangan secara Elektronik". Setelah batal TTD: "2" + "Ditandatangani" → "Proses Koreksi".
  String get displayStatusKeterangan {
    final nomor = statusSuratNomor?.trim() ?? '';
    final ket = (statusSuratKeterangan ?? '').trim();
    if (ket.toUpperCase() == 'TTE') return 'Ditandatangan secara Elektronik';
    if (nomor == '2' && ket.toLowerCase().contains('ditandatangani')) return 'Proses Koreksi';
    return ket.isNotEmpty ? ket : '-';
  }

  /// Tab key untuk filter UI: status_surat_nomor "27" + status_surat_keterangan "Siap TTD" → perlu_diperiksa.
  /// Lainnya: monitor_draft, ditindaklanjuti, dikembalikan.
  String get tabKey {
    final nomor = statusSuratNomor?.trim() ?? '';
    final ket = (statusSuratKeterangan ?? '').trim().toLowerCase();
    if (nomor == '27' && (ket == 'siap ttd' || statusSuratKeterangan == 'Siap TTD')) {
      return 'perlu_diperiksa';
    }
    // Setelah batal TTD di web: nomor "2" + "Ditandatangani" → Proses Koreksi, tampil di Perlu diperiksa
    if (nomor == '2' && ket.contains('ditandatangani')) return 'perlu_diperiksa';
    if (ket.contains('ditolak') || ket.contains('dikembalikan')) return 'dikembalikan';
    if (ket == 'tte' || ket.contains('dikirim') || (ket.contains('ditandatangani') && nomor != '2') || ket.contains('selesai')) {
      return 'ditindaklanjuti';
    }
    if (ket.contains('draft') || (skNoSurat == null || skNoSurat!.trim().isEmpty)) {
      return 'monitor_draft';
    }
    return 'ditindaklanjuti';
  }

  /// Parse sk_kepada (JSON array string) ke list nama penerima.
  List<String> get kepadaNamaList {
    if (skKepadaRaw == null || skKepadaRaw!.trim().isEmpty) return [];
    try {
      final decoded = json.decode(skKepadaRaw!);
      if (decoded is! List) return [];
      final names = <String>[];
      for (final e in decoded) {
        if (e is Map && e['nama'] != null) {
          final n = e['nama'].toString().trim();
          if (n.isNotEmpty) names.add(n);
        }
      }
      return names;
    } catch (_) {
      return [];
    }
  }

  /// Teks singkat penerima (max 2 nama + "dan X lainnya").
  String get kepadaDisplay {
    final list = kepadaNamaList;
    if (list.isEmpty) return '-';
    if (list.length <= 2) return list.join(', ');
    return '${list.take(2).join(', ')} dan ${list.length - 2} lainnya';
  }
}

/// Response wrapper untuk GET /api/surat-keluar/koreksi.
class KoreksiSuratResponse {
  final List<KoreksiSuratItem> data;
  final int total;
  final int page;
  final int limit;

  const KoreksiSuratResponse({
    required this.data,
    required this.total,
    required this.page,
    required this.limit,
  });

  factory KoreksiSuratResponse.fromJson(Map<String, dynamic> json) {
    final result = json['result'];
    if (result is! Map<String, dynamic>) {
      return const KoreksiSuratResponse(data: [], total: 0, page: 1, limit: 20);
    }
    final dataList = result['data'];
    final list = dataList is List
        ? (dataList)
            .whereType<Map<String, dynamic>>()
            .map((e) => KoreksiSuratItem.fromJson(e))
            .toList()
        : <KoreksiSuratItem>[];
    return KoreksiSuratResponse(
      data: list,
      total: (result['total'] is int) ? result['total'] as int : (result['total'] is num) ? (result['total'] as num).toInt() : 0,
      page: (result['page'] is int) ? result['page'] as int : (result['page'] is num) ? (result['page'] as num).toInt() : 1,
      limit: (result['limit'] is int) ? result['limit'] as int : (result['limit'] is num) ? (result['limit'] as num).toInt() : 20,
    );
  }
}
