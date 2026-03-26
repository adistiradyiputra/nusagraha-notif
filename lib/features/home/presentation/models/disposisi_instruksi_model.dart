/// Satu item master isi disposisi dari API GET /api/surat-masuk/disposisi/instruksi.
/// Dipakai untuk dropdown "Isi Disposisi" di modal Disposisikan.
class DisposisiInstruksiItem {
  final String instruksiId;
  final String instruksi;
  final String sort;

  const DisposisiInstruksiItem({
    required this.instruksiId,
    required this.instruksi,
    this.sort = '0',
  });

  factory DisposisiInstruksiItem.fromJson(Map<String, dynamic> json) {
    return DisposisiInstruksiItem(
      instruksiId: (json['instruksi_id'])?.toString() ?? '',
      instruksi: (json['instruksi'])?.toString() ?? '',
      sort: (json['sort'])?.toString() ?? '0',
    );
  }

  static List<DisposisiInstruksiItem> fromApiResponse(dynamic response) {
    try {
      if (response is! Map<String, dynamic>) return [];
      final result = response['result'];
      if (result is! Map<String, dynamic>) return [];
      final data = result['data'];
      if (data is! List) return [];
      return data
          .map((e) {
            if (e is! Map<String, dynamic>) return null;
            return DisposisiInstruksiItem.fromJson(e);
          })
          .whereType<DisposisiInstruksiItem>()
          .toList();
    } catch (_) {
      return [];
    }
  }
}
