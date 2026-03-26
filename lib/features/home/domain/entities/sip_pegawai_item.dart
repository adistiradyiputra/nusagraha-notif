class SipPegawaiItem {
  final String nik;
  final String nama;
  final String puslit;
  final String bagian;

  SipPegawaiItem({
    required this.nik,
    required this.nama,
    required this.puslit,
    required this.bagian,
  });

  factory SipPegawaiItem.fromJson(Map<String, dynamic> json) {
    return SipPegawaiItem(
      nik: json['nik']?.toString() ?? '',
      nama: json['nama']?.toString() ?? '',
      puslit: json['puslit']?.toString() ?? '',
      bagian: json['bagian']?.toString() ?? '',
    );
  }

  String get displayLabel {
    final parts = <String>[
      nama.trim().isNotEmpty ? nama.trim() : '-',
      nik.trim().isNotEmpty ? nik.trim() : '-',
    ];
    final meta = <String>[
      puslit.trim(),
      bagian.trim(),
    ].where((e) => e.isNotEmpty).join(' • ');
    return meta.isNotEmpty ? '${parts.join(' • ')}  ($meta)' : parts.join(' • ');
  }
}


