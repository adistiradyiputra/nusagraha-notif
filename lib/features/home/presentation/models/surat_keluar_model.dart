import 'dart:convert';

/// Model untuk item surat keluar dari API Nusareka (eOffice).
/// Sesuai web: Nomor Surat, Hal/Isi Ringkas, Jenis Surat Konseptor, Tgl Asal, Kepada, Status Last Update.
class SuratKeluarItem {
  final String id;
  final String? noSurat;
  final String? tglSurat;
  final String? tahun;
  final String hal;
  final String? kepadaRaw;
  final String? status;
  final String? statusKeterangan;
  final String? kodeUnik;
  final String? jenisSurat;
  final String? konseptor;
  final String? asalSurat;
  final String? lastUpdate;

  const SuratKeluarItem({
    required this.id,
    this.noSurat,
    this.tglSurat,
    this.tahun,
    required this.hal,
    this.kepadaRaw,
    this.status,
    this.statusKeterangan,
    this.kodeUnik,
    this.jenisSurat,
    this.konseptor,
    this.asalSurat,
    this.lastUpdate,
  });

  factory SuratKeluarItem.fromJson(Map<String, dynamic> json) {
    return SuratKeluarItem(
      id: json['sk_id']?.toString() ?? '',
      noSurat: json['sk_no_surat']?.toString(),
      tglSurat: json['sk_tgl_surat']?.toString(),
      tahun: json['sk_tahun']?.toString(),
      hal: json['sk_hal']?.toString() ?? '-',
      kepadaRaw: json['sk_kepada']?.toString(),
      status: json['status']?.toString(),
      statusKeterangan: json['status_surat_keterangan']?.toString(),
      kodeUnik: json['kode_unik']?.toString(),
      jenisSurat: json['sk_jenis']?.toString() ?? json['jenis_surat']?.toString(),
      konseptor: json['konseptor']?.toString() ?? json['sk_konseptor']?.toString(),
      asalSurat: json['sk_asal']?.toString() ?? json['asal_surat']?.toString(),
      lastUpdate: json['status_surat_tanggal']?.toString() ?? json['updated_at']?.toString(),
    );
  }

  /// Status yang ditampilkan di UI. API mengirim "TTE" → tampilkan "Ditandatangan secara Elektronik" (sesuai web).
  String get statusDisplay {
    final s = (statusKeterangan ?? status ?? '').trim();
    if (s.toUpperCase() == 'TTE') return 'Ditandatangan secara Elektronik';
    return s.isNotEmpty ? s : '-';
  }

  /// Untuk filter tab: normalisasi status ke key tab (draft, koreksi, ditandatangani, ditolak).
  String? get statusTabKey {
    final s = (statusKeterangan ?? status ?? '').trim().toLowerCase();
    if (s.isEmpty) return null;
    if (s.contains('draft')) return 'draft';
    if (s.contains('koreksi')) return 'koreksi';
    if (s == 'tte' || s.contains('ditandatangani') || s.contains('dikirim') || s.contains('selesai')) return 'ditandatangani';
    if (s.contains('ditolak')) return 'ditolak';
    if (s.contains('siap ttd')) return 'ditandatangani'; // Siap TTD masuk signed flow
    return null;
  }

  /// Parse sk_kepada (JSON array string) ke list nama penerima untuk tampilan.
  List<String> get kepadaNamaList {
    if (kepadaRaw == null || kepadaRaw!.trim().isEmpty) return [];
    try {
      final decoded = json.decode(kepadaRaw!);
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

  /// Teks singkat penerima untuk card (max 2 nama + "dan X lainnya" jika banyak).
  String get kepadaDisplay {
    final list = kepadaNamaList;
    if (list.isEmpty) return '-';
    if (list.length <= 2) return list.join(', ');
    return '${list.take(2).join(', ')} dan ${list.length - 2} lainnya';
  }
}
