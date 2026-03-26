class FeatureService {
  static final FeatureService _instance = FeatureService._internal();
  factory FeatureService() => _instance;
  FeatureService._internal();

  // Map untuk menyimpan status fitur
  final Map<String, bool> _featureStatus = {
    'expert_system': true,  // Sudah tersedia
    'voucher': true,        // Sudah tersedia
    'e_proposal': false,    // Belum tersedia
    'e_monev': false,       // Belum tersedia
    'sppd': false,          // Belum tersedia
    'cuti': false,          // Belum tersedia
    'presensi': false,      // Belum tersedia
    'pelatihan': false,     // Belum tersedia
    'pengobatan': false,    // Belum tersedia
    'nusareka': false,      // Belum tersedia (section)
    'surat masuk': true,    // Nusareka Surat Masuk - list dari API eOffice
    'surat keluar': true,   // Nusareka Surat Keluar - list dari API eOffice
    'nusafina': false,      // Belum tersedia
  };

  /// Mengecek apakah fitur tersedia (key dinormalisasi: trim + lowercase)
  bool isFeatureAvailable(String featureKey) {
    final key = featureKey.trim().toLowerCase();
    return _featureStatus[key] ?? false;
  }

  /// Mengupdate status fitur
  void updateFeatureStatus(String featureKey, bool isAvailable) {
    _featureStatus[featureKey] = isAvailable;
  }

  /// Mendapatkan semua status fitur
  Map<String, bool> getAllFeatureStatus() {
    return Map.from(_featureStatus);
  }

  /// Mengaktifkan fitur
  void enableFeature(String featureKey) {
    _featureStatus[featureKey] = true;
  }

  /// Menonaktifkan fitur
  void disableFeature(String featureKey) {
    _featureStatus[featureKey] = false;
  }
}
