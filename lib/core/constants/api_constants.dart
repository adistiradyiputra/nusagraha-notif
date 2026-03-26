class ApiConstants {
  // static const String baseUrl = 'https://expertsystem-test.rpn.co.id';
  static const String baseUrl = 'https://expertsystem.rpn.co.id';
  static const String apiKey = 'peneliti-api-key-2024';

  // SPP API Base URL (different from main API)
  static const String sppBaseUrl = 'https://apigw.rpn.co.id';

  // Orbid API Base URL (for PR generate and other orbid endpoints)
  static const String orbidBaseUrl = 'https://orbid.rpn.co.id';

  // Nusareka (eOffice) API Base URL - surat masuk, dll
  static const String nusarekaBaseUrl = 'https://api-nusareka.rpn.co.id';

  // Notification/Device API Base URL (temporary localhost for testing)
  // Note: Untuk Android emulator gunakan '10.0.2.2' (IP khusus untuk akses host machine)
  //       Untuk device fisik gunakan IP komputer Anda (misalnya '192.168.70.40')
  //       Untuk desktop/web bisa gunakan 'localhost'
  // static const String deviceBaseUrl = 'http://10.0.2.2:8080'; // Android emulator
  static const String deviceBaseUrl =
      'https://notifikasi-qa.rpn.co.id/index.php/'; // Device fisik (IP komputer dari ipconfig)
  // static const String deviceBaseUrl = 'http://localhost:8080'; // Desktop/web

  // Auth endpoints
  static const String loginEndpoint = '/API/Login/auth';
  static const String logoutEndpoint = '/API/Login/logout';

  // Activity endpoints
  static const String getKotaDanNegaraEndpoint =
      '/API/Aktivitas/getKotaDanNegara';
  static const String postAktivitasEndpoint = '/API/Aktivitas/postAktivitas';
  static const String updateAktivitasEndpoint =
      '/API/Aktivitas/updateAktivitas';

  // SPP endpoints
  static const String sppNeedApprovalListEndpoint =
      '/index.php/rpngw/difine-spp-need-approval-list';
  static const String sppDetailEndpoint = '/index.php/rpngw/difine-spp-detail';
  static const String sppApprovalHistoryEndpoint =
      '/index.php/rpngw/difine-spp-approval-history-list';
  static const String sppMySubmissionsListEndpoint =
      '/index.php/rpngw/difine-myspp-list';

  // PPAB endpoints
  static const String ppabNeedApprovalListEndpoint =
      '/index.php/rpngw/difine-ppab-need-approval-list';
  static const String ppabApprovalHistoryEndpoint =
      '/index.php/rpngw/difine-ppab-approval-history-list';
  static const String ppabDetailEndpoint =
      '/index.php/rpngw/difine-ppab-detail';
  static const String ppabMySubmissionsListEndpoint =
      '/index.php/rpngw/difine-myppab-list';

  // HPS endpoints
  static const String hpsNeedApprovalListEndpoint =
      '/index.php/rpngw/difine-hps-need-approval-list';
  static const String hpsDetailEndpoint = '/index.php/rpngw/difine-hps-detail';
  static const String hpsApprovalHistoryEndpoint =
      '/index.php/rpngw/difine-hps-approval-history-list';

  // Pengadaan endpoints
  static const String pengadaanListEndpoint =
      '/index.php/rpngw/budmgmt-pengadaan-list';
  static const String pengadaanNeedAssignListEndpoint =
      '/index.php/rpngw/budmgmt-to-pengadaan-list';
  static String getSppDocumentEndpoint(String sppId, String documentName) {
    return '/index.php/rpngw/get-spp-document/$sppId/$documentName';
  }

  static String getSppDakungEndpoint(String dakungName) {
    if (dakungName.contains('dakung/draft')) {
      return '/index.php/public/finmgmt-dakung-old?dakung=$dakungName';
    }
    return '/index.php/public/finmgmt-dakung?dakung=$dakungName';
  }

  static String getPpabDakungEndpoint(String dakungName) {
    return '/index.php/rpngw/budmgmt-dakung?dakung=$dakungName';
  }

  static const String sppSubmitDispositionEndpoint =
      '/index.php/rpngw/difine-submit-disposition-new';

  // PPAB/PR submit disposition (approve/reject)
  static const String ppabSubmitDispositionEndpoint =
      '/index.php/rpngw/budmgmt-submit-disposition';

  // PR Generate endpoint
  static const String prGenerateEndpoint = '/index.php/pr/generate';

  // PPAB Update endpoint (for updating file PR)
  static const String ppabUpdateEndpoint =
      '/index.php/rpngw/difine-ppab-update';

  // Voucher endpoints
  static const String voucherHistoryEndpoint =
      '/index.php/rpngw/finmgmt-voucher-history-list';
  static const String voucherNeedActionEndpoint =
      '/index.php/rpngw/finmgmt-voucher-need-action-list';

  // Nusareka (eOffice) endpoints
  static const String nusarekaSuratMasukEndpoint = '/api/surat-masuk';
  static const String nusarekaSuratMasukDisposisiEndpoint = '/api/surat-masuk/disposisi';
  /// GET jumlah per tab. Query: tabs=["semua","belum","sudah"]. Response: result[] dengan { tab, nama, total }.
  static const String nusarekaSuratMasukDisposisiJumlahEndpoint = '/api/surat-masuk/disposisi/jumlah';
  static const String nusarekaSuratMasukDisposisiSelesaiEndpoint = '/api/surat-masuk/disposisi/selesai';
  static const String nusarekaSuratMasukDisposisiBatalSelesaiEndpoint = '/api/surat-masuk/disposisi/batal-selesai';
  static const String nusarekaSuratMasukDisposisiTutupEndpoint = '/api/surat-masuk/disposisi/tutup';
  static const String nusarekaSuratMasukDisposisiBukaEndpoint = '/api/surat-masuk/disposisi/buka';
  static const String nusarekaSuratMasukDisposisiKembalikanEndpoint = '/api/surat-masuk/disposisi/kembalikan';
  /// GET daftar penerima disposisi. Query: sm_alur_id (wajib).
  static const String nusarekaDisposisiPenerimaEndpoint = '/api/surat-masuk/disposisi/penerima';
  /// GET master isi disposisi (instruksi). Response: result.data[] dengan instruksi_id, instruksi.
  static const String nusarekaDisposisiInstruksiEndpoint = '/api/surat-masuk/disposisi/instruksi';
  /// POST simpan disposisi. Body: sm_alur_id, sm_id, penerima[], instruksi_id, sd_catatan, sd_tgl_penyelesaian.
  static const String nusarekaDisposisiSimpanEndpoint = '/api/surat-masuk/disposisi/simpan';
  /// Tandai surat masuk dibaca (status 8). POST body: { "sm_alur_id": "...", "sd_id": "..." }.
  static const String nusarekaSuratMasukBacaEndpoint = '/api/surat-masuk/baca';
  static const String nusarekaSuratKeluarEndpoint = '/api/surat-keluar';
  /// GET detail + tab (pemeriksa, penandatangan, curKoreksi). Path: /api/surat-keluar/view/{sk_id}.
  static const String nusarekaSuratKeluarViewPath = '/api/surat-keluar/view';
  /// POST kirim draft ke pemeriksa. Body: sk_id, sk_alur_id.
  static const String nusarekaSuratKeluarKirimDraftEndpoint = '/api/surat-keluar/kirim-draft';
  /// POST koreksi setuju oleh penandatangan. Body: sk_id, sk_alur_id, keterangan_aksi.
  static const String nusarekaSuratKeluarKoreksiSetujuEndpoint = '/api/surat-keluar/koreksi/setuju';
  /// POST reject/kembalikan ke konseptor. Body: sk_id, keterangan_aksi.
  static const String nusarekaSuratKeluarRejectEndpoint = '/api/surat-keluar/reject';
  /// POST tandatangani surat. Body: sk_id, no_surat_id (0).
  static const String nusarekaSuratKeluarTandatanganiEndpoint = '/api/surat-keluar/tandatangani';
  /// POST generate nomor surat (sebelum tandatangani). Body: sk_id, no_surat_id (0).
  static const String nusarekaSuratKeluarGenerateNomorEndpoint = '/api/surat-keluar/generate-nomor';
  /// POST convert ke PDF (sebelum tandatangani). Body: sk_id, is_merge (0).
  static const String nusarekaSuratKeluarConvertToPdfEndpoint = '/api/surat-keluar/convert-to-pdf';
  /// POST kirim surat (setelah ditandatangani). Body: sk_id, sk_alur_id.
  static const String nusarekaSuratKeluarKirimEndpoint = '/api/surat-keluar/kirim';
  /// POST TTE BSRE - Sign. Body: sk_id, nik, passphrase.
  static const String nusarekaSuratKeluarTteSignEndpoint = '/api/surat-keluar/tte/sign';
  /// GET daftar koreksi surat keluar. Query: page, limit, tab (monitor|semua|belum|sudah|dikembalikan). Response: result.data[], total, page, limit.
  static const String nusarekaSuratKeluarKoreksiEndpoint = '/api/surat-keluar/koreksi';
  /// GET jumlah koreksi per tab. Response: result.monitor, result.semua, result.belum, result.sudah, result.dikembalikan.
  static const String nusarekaSuratKeluarKoreksiJumlahEndpoint = '/api/surat-keluar/koreksi/jumlah';
  static const String nusarekaBeritaEndpoint = '/api/berita';
  /// GET shared with me (dokumen perusahaan). Response: result.data[] dengan view_url, download_url.
  static const String nusarekaFilingSharedWithMeEndpoint = '/api/filing/shared-with-me';
  /// GET my files. Response: result.folders[], result.files[], result.file_size.
  static const String nusarekaFilingMyFilesEndpoint = '/api/filing/my-files';
  /// GET daftar jabatan user (switch jabatan). Response: result[].
  static const String nusarekaUsersMeJabatanEndpoint = '/api/users/me/jabatan';
  /// POST switch jabatan. Body: { "jabatan_id": "..." }.
  static const String nusarekaSwitchJabatanEndpoint = '/api/users/me/switch-jabatan';
  /// GET list notifikasi Nusareka (digunakan untuk total_unread badge & tab NUSAREKA).
  /// Response contoh (disederhanakan):
  /// {
  ///   "result": {
  ///     "data": [ ... ],
  ///     "total_unread": 49
  ///   }
  /// }
  /// atau:
  /// {
  ///   "data": [ ... ],
  ///   "total_unread": 49
  /// }
  static const String nusarekaNotificationListEndpoint = '/api/notifikasi/list';

  // Notification/Device endpoints
  static const String deviceRegisterEndpoint = 'api/device/register';
  static const String deviceDeactivateEndpoint = 'api/device/deactivate';
  static const String sendNotificationByNikEndpoint =
      'api/notification/send-by-nik';
  static const String notificationHistoryEndpoint = 'api/notification/history';

  // Headers
  static const Map<String, String> defaultHeaders = {
    'Content-Type': 'application/json',
    'X-API-KEY': apiKey,
    // 'x-api-key': apiKey,
  };
}
