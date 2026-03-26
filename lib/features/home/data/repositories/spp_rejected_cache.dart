/// Cache ID dokumen SPP yang statusnya Ditolak (rejected), supaya list Riwayat Approval SPP
/// bisa menampilkan "Ditolak" tanpa perlu API list mengirim dispo. Diisi saat user buka detail
/// dan timeline punya step rejected.
class SppRejectedCache {
  static final Set<String> _ids = {};

  static void add(String id) {
    if (id.isEmpty) return;
    _ids.add(id);
  }

  static bool contains(String id) => id.isNotEmpty && _ids.contains(id);

  static void clear() => _ids.clear();
}
