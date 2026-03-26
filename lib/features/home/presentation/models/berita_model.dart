/// Model untuk item berita dari API Nusareka (GET /api/berita).
class BeritaItem {
  final String idBerita;
  final String judulBerita;
  final String isiBerita;
  final String? featured;
  final String? tglBerita;
  final String? nama;
  final String? isiDisplay;
  final String? featuredThumb;

  const BeritaItem({
    required this.idBerita,
    required this.judulBerita,
    required this.isiBerita,
    this.featured,
    this.tglBerita,
    this.nama,
    this.isiDisplay,
    this.featuredThumb,
  });

  factory BeritaItem.fromJson(Map<String, dynamic> json) {
    return BeritaItem(
      idBerita: json['id_berita']?.toString() ?? '',
      judulBerita: json['judul_berita']?.toString() ?? '',
      isiBerita: json['isi_berita']?.toString() ?? '',
      featured: json['featured']?.toString(),
      tglBerita: json['tgl_berita']?.toString(),
      nama: json['nama']?.toString(),
      isiDisplay: json['isi_display']?.toString(),
      featuredThumb: json['featured_thumb']?.toString(),
    );
  }

  String get imageUrl => featuredThumb ?? featured ?? '';
}
