import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:pdfx/pdfx.dart';

import 'surat_download_io.dart' if (dart.library.html) 'surat_download_stub.dart' as surat_download;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/approval_notification_service.dart';
import '../../../../core/routes/app_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../../../../core/widgets/web_iframe_view.dart';
import '../models/surat_keluar_detail_model.dart';
import '../models/surat_keluar_timeline_model.dart';
import '../../../webview/presentation/screens/webview_screen.dart';

/// Layar detail surat keluar. Menerima [skIdOrKodeUnik] (sk_id atau kode_unik).
/// Jika [appBarTitle] diberikan (mis. dari menu Koreksi Surat), judul AppBar memakai nilai tersebut.
/// Jika [isPenandatanganContext] true, tab Koreksi Surat menampilkan form aksi penandatangan (seperti web).
class NusarekaSuratKeluarDetailScreen extends StatefulWidget {
  final String skIdOrKodeUnik;
  final String? appBarTitle;
  final bool isPenandatanganContext;
  /// true bila dibuka dari push notif → back ke /home (bukan blank)
  final bool fromPushNotif;
  /// Tab awal (0=File Surat, 1=Detail, 2=Histori, 3=Timeline, 4=Koreksi Surat). Untuk push koreksi, 4 agar langsung tampil aksi.
  final int initialTabIndex;

  const NusarekaSuratKeluarDetailScreen({
    super.key,
    required this.skIdOrKodeUnik,
    this.appBarTitle,
    this.isPenandatanganContext = false,
    this.fromPushNotif = false,
    this.initialTabIndex = 0,
  });

  @override
  State<NusarekaSuratKeluarDetailScreen> createState() =>
      _NusarekaSuratKeluarDetailScreenState();
}

class _NusarekaSuratKeluarDetailScreenState
    extends State<NusarekaSuratKeluarDetailScreen>
    with SingleTickerProviderStateMixin {
  SuratKeluarDetail? _detail;
  bool _isLoading = true;
  String? _errorMessage;
  bool _kepadaExpanded = false;
  String? _suratFileUrl;
  SuratKeluarDetailFile? _suratFile; // File surat terpilih (PDF atau Office)
  Uint8List? _suratPdfBytes;
  PdfControllerPinch? _suratPdfController;
  bool _suratPdfLoading = false;
  String? _suratPdfError;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // Timeline
  List<SuratKeluarTimelineItem> _timeline = [];
  bool _timelineLoading = false;
  String? _timelineError;

  // Tab controller
  TabController? _tabController;
  int _currentTabIndex = 0;

  // Tab Koreksi Surat (dari GET view, untuk kirim-draft)
  String? _koreksiPemeriksaJabatan;
  String? _koreksiPemeriksaNama;
  String? _koreksiPemeriksaNik;
  String? _koreksiPenandatanganJabatan;
  String? _koreksiPenandatanganNama;
  // ignore: unused_field - dipakai untuk push notif koreksi setuju (pemeriksa approve → konseptor terima) bila endpoint dipanggil dari app
  String? _koreksiPenandatanganNik;
  String? _koreksiKonseptorNik;
  String? _koreksiSkAlurId;
  String? _koreksiSkId; // sk_id dari response view (dipakai untuk aksi koreksi/tandatangan)
  String? _koreksiKepadaRaw; // sk_kepada dari GET view (fallback untuk push notif bila detail.kepadaRaw tidak punya user_id)
  List<Map<String, dynamic>> _koreksiHistori = [];
  bool _koreksiViewLoading = false;
  bool _kirimKePemeriksaLoading = false;
  bool _koreksiViewLoaded = false;
  /// file_dst yang sedang diunduh (untuk tampilan loading di Histori Koreksi).
  String? _downloadingHistoriFileDst;
  /// true = tombol Kirim ke Pemeriksa tampil; false = tampilkan "Anda sudah Mengirim draft ini."
  bool _koreksiDapatKirimDraft = true;
  // Form penandatangan
  final TextEditingController _koreksiCatatanController = TextEditingController();
  bool _koreksiViaBsre = false;
  bool _penandatanganActionLoading = false;
  bool _kirimSuratLoading = false;
  int _selectedHistoriKoreksiIndex = 0;
  /// Set true bila ada aksi yang mengubah status (kirim pemeriksa, tandatangan, dll). Dipakai saat pop untuk refresh list.
  bool _dataChanged = false;

  @override
  void dispose() {
    _koreksiCatatanController.dispose();
    _suratPdfController?.dispose();
    _tabController?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final idx = widget.initialTabIndex.clamp(0, 4);
    _tabController = TabController(length: 5, vsync: this, initialIndex: idx);
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging) return;
      setState(() {
        _currentTabIndex = _tabController!.index;
      });
      if (_currentTabIndex == 3 && _timeline.isEmpty && !_timelineLoading) {
        _loadTimeline();
      }
      if ((_currentTabIndex == 2 || _currentTabIndex == 4) &&
          _detail != null &&
          !_koreksiViewLoaded &&
          !_koreksiViewLoading) {
        _loadKoreksiView();
      }
    });
    if (!kIsWeb) {
      _initializeSuratDownloadNotifications();
    }
    _load();
  }

  Future<void> _initializeSuratDownloadNotifications() async {
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _notifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onSuratDownloadNotificationTapped,
      );
      const androidChannel = AndroidNotificationChannel(
        'surat_download_channel',
        'Unduhan Surat',
        description: 'Notifikasi saat surat berhasil diunduh',
        importance: Importance.high,
      );
      await _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(androidChannel);
    } catch (_) {}
  }

  void _onSuratDownloadNotificationTapped(NotificationResponse response) {
    if (response.payload != null && response.payload!.isNotEmpty) {
      OpenFile.open(response.payload!);
    }
  }

  Future<void> _sendSuratDownloadNotification(String fileName, String filePath) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'surat_download_channel',
        'Unduhan Surat',
        channelDescription: 'Notifikasi saat surat berhasil diunduh',
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );
      final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await _notifications.show(
        id,
        'Surat berhasil diunduh',
        'Ketuk untuk membuka $fileName',
        details,
        payload: filePath,
      );
    } catch (_) {}
  }

  String _formatTglIndo(String? tgl) {
    if (tgl == null || tgl.isEmpty) return tgl ?? '—';
    final d = DateTime.tryParse(tgl);
    if (d == null) return tgl;
    const bulan = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    return '${d.day} ${bulan[d.month - 1]} ${d.year}';
  }

  Color _statusColor(String? status) {
    if (status == null || status.isEmpty) return AppColors.info;
    final s = status.toLowerCase();
    if (s.contains('ditolak')) return AppColors.error;
    if (s.contains('tte') || s.contains('ditandatangan') || s.contains('ditandatangani') ||
        s.contains('dikirim') || s.contains('selesai') || s.contains('elektronik')) return AppColors.success;
    if (s.contains('siap ttd') || s.contains('koreksi')) return AppColors.warning;
    if (s.contains('draft')) return AppColors.textSecondary;
    return AppColors.info;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final endpoint =
          '${ApiConstants.nusarekaSuratKeluarEndpoint}/${widget.skIdOrKodeUnik}';
      final response = await ApiService.getNusareka(endpoint);
      final detail = SuratKeluarDetail.fromApiResponse(response);
      SuratKeluarDetailFile? suratFile;
      if (detail != null) {
        SuratKeluarDetailFile? pdfFile;
        SuratKeluarDetailFile? officeFile;
        for (final f in detail.files) {
          final isSurat = (f.flag ?? '').toLowerCase() == 'surat' ||
              (f.keterangan).toLowerCase() == 'surat';
          if (!isSurat) continue;
          final mime = (f.type ?? '').toLowerCase();
          final dst = (f.fileDst ?? '').toLowerCase();
          final isPdf = mime.contains('pdf') || dst.endsWith('.pdf');
          final isOffice = dst.endsWith('.docx') || dst.endsWith('.doc') ||
              dst.endsWith('.xlsx') || dst.endsWith('.xls') ||
              dst.endsWith('.pptx') || dst.endsWith('.ppt');
          if (isPdf) pdfFile ??= f;
          if (isOffice) officeFile ??= f;
        }
        suratFile = pdfFile ?? officeFile;
      }
      final suratUrl = suratFile?.fileUrl;

      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isLoading = false;
        _suratFile = suratFile;
        _suratFileUrl = (suratUrl != null && suratUrl.isNotEmpty) ? suratUrl : null;
      });
      if (_suratFileUrl != null && _isOfficeFile(_suratFile?.fileDst) != true) {
        _loadSuratPdf();
      }
      // Preload timeline dan data koreksi (view) di background
      if (detail != null) {
        _loadTimeline();
        _loadKoreksiView();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _loadSuratPdf() async {
    final url = _suratFileUrl;
    if (url == null || url.trim().isEmpty) return;
    setState(() {
      _suratPdfLoading = true;
      _suratPdfError = null;
    });
    try {
      final uri = Uri.parse(url);
      var headers = ApiService.getEofficeHeaders();
      var response = await http.get(uri, headers: headers);
      if (response.statusCode == 401 || response.statusCode == 403) {
        response = await http.get(uri);
      }
      if (!mounted) return;
      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        if (kIsWeb) {
          setState(() {
            _suratPdfBytes = bytes;
            _suratPdfLoading = false;
          });
          return;
        }
        _suratPdfController?.dispose();
        final controller = PdfControllerPinch(
          document: PdfDocument.openData(bytes),
          initialPage: 1,
        );
        if (!mounted) return;
        setState(() {
          _suratPdfBytes = bytes;
          _suratPdfController = controller;
          _suratPdfLoading = false;
        });
      } else {
        setState(() {
          _suratPdfError = 'error';
          _suratPdfLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _suratPdfError = 'error';
        _suratPdfLoading = false;
      });
    }
  }

  Future<void> _loadTimeline() async {
    if (_detail == null) return;
    setState(() {
      _timelineLoading = true;
      _timelineError = null;
    });
    try {
      final endpoint =
          '${ApiConstants.nusarekaSuratKeluarEndpoint}/timeline/${_detail!.skId}';
      final response = await ApiService.getNusareka(endpoint);
      final items = SuratKeluarTimelineItem.fromApiResponse(response);
      if (!mounted) return;
      setState(() {
        _timeline = items;
        _timelineLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _timelineError = e.toString().replaceAll('Exception: ', '');
        _timelineLoading = false;
      });
    }
  }

  /// GET /api/surat-keluar/view/{sk_id} untuk data tab Koreksi (pemeriksa, penandatangan, sk_alur_id).
  Future<void> _loadKoreksiView() async {
    if (_detail == null) return;
    setState(() {
      _koreksiViewLoading = true;
    });
    try {
      final endpoint =
          '${ApiConstants.nusarekaSuratKeluarViewPath}/${_detail!.skId}';
      final response = await ApiService.getNusareka(endpoint);
      if (!mounted) return;
      final result = response['result'];
      if (result is! Map<String, dynamic>) {
        setState(() {
          _koreksiViewLoading = false;
          _koreksiViewLoaded = true;
        });
        return;
      }
      final detail = result['detail'];
      String? konseptorNik;
      String? pemeriksaJabatan;
      String? pemeriksaNama;
      String? pemeriksaNik; // user_id/nik untuk push notif
      String? penandatanganJabatan;
      String? penandatanganNama;
      String? penandatanganNik; // user_id/nik untuk push notif
      if (detail is Map<String, dynamic>) {
        _koreksiSkId = detail['sk_id']?.toString().trim();
        _koreksiKepadaRaw = detail['sk_kepada']?.toString();
        // Konseptor nik: sk_konseptor object/array atau direkt konseptor_user_id
        konseptorNik = detail['konseptor_user_id']?.toString().trim() ??
            detail['user_konseptor']?.toString().trim() ??
            detail['sk_konseptor_user_id']?.toString().trim();
        if (konseptorNik == null || konseptorNik.isEmpty) {
          final kc = detail['sk_konseptor'];
          if (kc is List && kc.isNotEmpty && kc[0] is Map<String, dynamic>) {
            final k = kc[0] as Map<String, dynamic>;
            konseptorNik = k['user_id']?.toString().trim() ??
                k['nik']?.toString().trim() ??
                k['id_kar']?.toString().trim();
          } else if (kc is Map<String, dynamic>) {
            konseptorNik = kc['user_id']?.toString().trim() ??
                kc['nik']?.toString().trim() ??
                kc['id_kar']?.toString().trim();
          }
        }
        final pm = detail['sk_pemeriksa'];
        void parsePemeriksa(Map<String, dynamic> p) {
          pemeriksaJabatan = p['jabatan']?.toString().trim();
          pemeriksaNama = p['nama']?.toString().trim();
          pemeriksaNik = p['user_id']?.toString().trim() ??
              p['nik']?.toString().trim() ??
              p['id_kar']?.toString().trim() ??
              p['id']?.toString().trim();
        }
        if (pm is List && pm.isNotEmpty && pm[0] is Map<String, dynamic>) {
          parsePemeriksa(pm[0] as Map<String, dynamic>);
        } else if (pm is Map<String, dynamic>) {
          parsePemeriksa(pm);
        }
        // Fallback: pemeriksa dari key alternatif (pemeriksa_user_id, sk_pemeriksa_user_id)
        if (pemeriksaNik == null || (pemeriksaNik?.isEmpty ?? true)) {
          pemeriksaNik = detail['pemeriksa_user_id']?.toString().trim() ??
              detail['sk_pemeriksa_user_id']?.toString().trim() ??
              detail['user_pemeriksa']?.toString().trim();
        }
        final pn = detail['sk_penandatangan'];
        if (pn is List && pn.isNotEmpty && pn[0] is Map<String, dynamic>) {
          final p = pn[0] as Map<String, dynamic>;
          penandatanganJabatan = p['jabatan']?.toString().trim();
          penandatanganNama = p['nama']?.toString().trim();
          penandatanganNik = p['user_id']?.toString().trim() ??
              p['nik']?.toString().trim() ??
              p['id_kar']?.toString().trim();
        }
      }
      final curKoreksi = result['curKoreksi'];
      String? skAlurId;
      if (curKoreksi is Map<String, dynamic>) {
        skAlurId = curKoreksi['sk_alur_id']?.toString().trim();
      }
      if (skAlurId == null || skAlurId.isEmpty) {
        final timeline = result['timeline'];
        if (timeline is List && timeline.isNotEmpty && timeline[0] is Map<String, dynamic>) {
          skAlurId = (timeline[0] as Map<String, dynamic>)['sk_alur_id']?.toString().trim();
        }
      }
      // Fallback konseptor nik dari timeline (item pertama = konseptor)
      if ((konseptorNik == null || konseptorNik.isEmpty) && detail is Map<String, dynamic>) {
        final tl = result['timeline'];
        if (tl is List && tl.isNotEmpty) {
          for (final t in tl) {
            if (t is Map<String, dynamic>) {
              final uid = t['user_id']?.toString().trim() ??
                  t['nik']?.toString().trim() ??
                  t['id_kar']?.toString().trim();
              if (uid != null && uid.isNotEmpty) {
                konseptorNik = uid;
                break;
              }
            }
          }
        }
      }
      // Fallback pemeriksa nik dari timeline (item kedua = pemeriksa, setelah konseptor)
      if ((pemeriksaNik == null || (pemeriksaNik?.isEmpty ?? true)) && result['timeline'] is List) {
        final tl = result['timeline'] as List;
        if (tl.length >= 2 && tl[1] is Map<String, dynamic>) {
          final t = tl[1] as Map<String, dynamic>;
          pemeriksaNik = t['user_id']?.toString().trim() ??
              t['nik']?.toString().trim() ??
              t['id_kar']?.toString().trim();
        }
      }
      // Histori koreksi (array)
      final historiRaw = result['histori'];
      final historiList = <Map<String, dynamic>>[];
      if (historiRaw is List) {
        for (final e in historiRaw) {
          if (e is Map<String, dynamic>) {
            historiList.add(e);
          }
        }
      }
      // Dapat kirim draft: dari API atau fallback status (draft sudah dikirim = tidak bisa kirim lagi)
      bool dapatKirimDraft = true;
      final dr = result['dapat_kirim_draft'];
      if (dr != null) {
        dapatKirimDraft = dr == true || dr == 1 || dr == '1' || dr == 'true';
      } else if (curKoreksi is Map<String, dynamic>) {
        final dc = curKoreksi['dapat_kirim_draft'];
        if (dc != null) {
          dapatKirimDraft = dc == true || dc == 1 || dc == '1' || dc == 'true';
        }
      }
      if (dapatKirimDraft && _detail != null) {
        final ket = (_detail!.statusSuratKeterangan ?? '').trim().toLowerCase();
        if (ket.contains('dikirim') ||
            ket.contains('tte') ||
            ket.contains('menunggu koreksi') ||
            ket.contains('perlu diperiksa') ||
            ket.contains('koreksi') ||
            ket.contains('siap ttd') ||
            ket.contains('ditandatangani') ||
            ket.contains('selesai')) {
          dapatKirimDraft = false;
        }
      }
      setState(() {
        _koreksiPemeriksaJabatan = pemeriksaJabatan;
        _koreksiPemeriksaNama = pemeriksaNama;
        _koreksiPemeriksaNik = pemeriksaNik;
        _koreksiPenandatanganJabatan = penandatanganJabatan;
        _koreksiPenandatanganNama = penandatanganNama;
        _koreksiPenandatanganNik = penandatanganNik;
        _koreksiKonseptorNik = konseptorNik;
        _koreksiSkAlurId = skAlurId;
        _koreksiHistori = historiList;
        _koreksiDapatKirimDraft = dapatKirimDraft;
        _koreksiViewLoading = false;
        _koreksiViewLoaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _koreksiViewLoading = false;
        _koreksiViewLoaded = true;
      });
    }
  }

  /// Parse nik+sm_id pairs dari response API kirim (untuk push notif Surat Masuk ke penerima).
  /// id_kar opsional: backend mungkin lookup by nik atau id_kar.
  List<({String nik, String smId, String? idKar})> _parseNikSmIdPairsFromKirimResponse(dynamic response) {
    final pairs = <({String nik, String smId, String? idKar})>[];
    if (response is! Map<String, dynamic>) return pairs;
    // Format: data/result.data/result.recipients = [{ nik, sm_id }, ...]
    void parseList(List list) {
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          final nik = item['nik']?.toString().trim() ??
              item['user_id']?.toString().trim() ??
              item['id_kar']?.toString().trim() ??
              item['nik_penerima']?.toString().trim();
          final smId = item['sm_id']?.toString().trim() ??
              item['id']?.toString().trim() ??
              item['surat_masuk_id']?.toString().trim();
          final idKar = item['id_kar']?.toString().trim();
          if (nik != null && nik.isNotEmpty && smId != null && smId.isNotEmpty) {
            pairs.add((nik: nik, smId: smId, idKar: idKar?.isNotEmpty == true ? idKar : null));
          }
        }
      }
    }
    // Root level: response.recipients, response.penerima, response.data (List)
    final data = response['data'];
    final res = response['result'];
    final rootRecipients = response['recipients'] ?? response['penerima'] ?? response['surat_masuk_ids'];
    if (rootRecipients is List) parseList(rootRecipients);
    if (data is List) parseList(data);
    if (pairs.isEmpty && res is Map<String, dynamic>) {
      final data2 = res['data'] ?? res['recipients'] ?? res['penerima'] ?? res['surat_masuk_ids'];
      if (data2 is List) parseList(data2);
    }
    // result sendiri bisa List (beberapa backend return { result: [{nik, sm_id}] })
    if (pairs.isEmpty && res is List) parseList(res);
    // data sebagai Map (result.data.recipients / result.data.penerima)
    if (pairs.isEmpty && data is Map<String, dynamic>) {
      final inner = data['recipients'] ?? data['penerima'] ?? data['surat_masuk_ids'] ?? data['data'];
      if (inner is List) parseList(inner);
    }
    if (pairs.isEmpty && res is Map<String, dynamic>) {
      final resData = res['data'];
      if (resData is Map<String, dynamic>) {
        final inner = resData['recipients'] ?? resData['penerima'] ?? resData['surat_masuk_ids'];
        if (inner is List) parseList(inner);
      }
    }
    if (pairs.isEmpty && res is Map<String, dynamic>) {
      // Format: result.sm_ids = { nik: sm_id } atau result.sm_id = single, result.nik = single
      final smIdsMap = res['sm_ids'];
      if (smIdsMap is Map) {
        for (final e in smIdsMap.entries) {
          final nik = e.key.toString().trim();
          final smId = e.value?.toString().trim();
          if (nik.isNotEmpty && smId != null && smId.isNotEmpty) {
            pairs.add((nik: nik, smId: smId, idKar: null));
          }
        }
      }
      if (pairs.isEmpty) {
        final smId = res['sm_id']?.toString().trim() ?? res['id']?.toString().trim();
        final nik = res['nik']?.toString().trim() ?? res['nik_penerima']?.toString().trim();
        final idKar = res['id_kar']?.toString().trim();
        if (nik != null && nik.isNotEmpty && smId != null && smId.isNotEmpty) {
          pairs.add((nik: nik, smId: smId, idKar: idKar?.isNotEmpty == true ? idKar : null));
        }
      }
    }
    // Root level single: response.sm_id + response.nik (beberapa backend return di root)
    if (pairs.isEmpty) {
      final rootSmId = response['sm_id']?.toString().trim() ?? response['surat_masuk_id']?.toString().trim();
      final rootNik = response['nik']?.toString().trim() ?? response['nik_penerima']?.toString().trim();
      final rootIdKar = response['id_kar']?.toString().trim();
      if (rootNik != null && rootNik.isNotEmpty && rootSmId != null && rootSmId.isNotEmpty) {
        pairs.add((nik: rootNik, smId: rootSmId, idKar: rootIdKar?.isNotEmpty == true ? rootIdKar : null));
      }
    }
    // Array sm_id saja (urutan = kepada): result.data = [sm_id1, sm_id2] atau result.ids
    if (pairs.isEmpty && _detail != null) {
      var penerima = _parseNikIdKarFromKepada(_detail!.kepadaRaw);
      if (penerima.isEmpty) penerima = _parseNikIdKarFromKepada(_koreksiKepadaRaw);
      final res = response['result'];
      dynamic idsList = (res is Map ? res['data'] : null) ??
          (res is Map ? res['ids'] : null) ??
          (res is Map ? res['surat_masuk_ids'] : null) ??
          response['data'];
      if (idsList is List && penerima.isNotEmpty) {
        for (var i = 0; i < penerima.length && i < idsList.length; i++) {
          final p = penerima[i];
          final smId = idsList[i]?.toString().trim();
          if (p.nik.isNotEmpty && smId != null && smId.isNotEmpty) {
            pairs.add((nik: p.nik, smId: smId, idKar: p.idKar));
          }
        }
      }
    }
    return pairs;
  }

  /// Parse nik+id_kar dari sk_kepada JSON array (untuk send by nik + id_kar fallback).
  List<({String nik, String? idKar})> _parseNikIdKarFromKepada(String? raw) {
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = json.decode(raw);
      if (decoded is! List) return [];
      final result = <({String nik, String? idKar})>[];
      for (final e in decoded) {
        if (e is Map<String, dynamic>) {
          final nik = e['nik']?.toString().trim() ??
              e['user_id']?.toString().trim() ??
              e['id_kar']?.toString().trim() ??
              e['id']?.toString().trim() ??
              e['id_user']?.toString().trim() ??
              e['nik_penerima']?.toString().trim();
          final idKar = e['id_kar']?.toString().trim();
          if (nik != null && nik.isNotEmpty) {
            result.add((nik: nik, idKar: idKar?.isNotEmpty == true ? idKar : null));
          }
        }
      }
      return result;
    } catch (_) {
      return [];
    }
  }

  /// Parse sm_id per nik dari response API kirim (jika tersedia).
  /// Format: result.sm_ids, result.sm_id, result.data, response.data.result, response.recipients, dll.
  Map<String, String> _parseSmIdsFromKirimResponse(
    dynamic response,
    List<String> nikList,
  ) {
    final result = <String, String>{};
    if (response is! Map<String, dynamic>) return result;
    // Root level: response.recipients / response.penerima (array of {nik, sm_id})
    void parseRecipientList(List list) {
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          final nik = item['nik']?.toString().trim() ??
              item['user_id']?.toString().trim() ??
              item['id_kar']?.toString().trim();
          final smId = item['sm_id']?.toString().trim() ?? item['id']?.toString().trim();
          if (nik != null && nik.isNotEmpty && smId != null && smId.isNotEmpty) {
            result[nik] = smId;
          }
        }
      }
    }
    final rootList = response['recipients'] ?? response['penerima'] ?? response['surat_masuk_ids'];
    if (rootList is List) parseRecipientList(rootList);
    if (result.isNotEmpty) return result;

    var res = response['result'] ?? response['data']?['result'];
    final dataRaw = response['data'];
    if (dataRaw is Map<String, dynamic>) {
      final innerList = dataRaw['recipients'] ?? dataRaw['penerima'] ?? dataRaw['surat_masuk_ids'] ?? dataRaw['data'];
      if (innerList is List) parseRecipientList(innerList);
      if (result.isNotEmpty) return result;
    }
    // response.data bisa List: [{sm_id, nik}, ...] atau [sm_id1, sm_id2, ...] (urutan = kepada)
    if (res == null && response['data'] is List) {
      final dataList = response['data'] as List;
      for (int i = 0; i < dataList.length && i < nikList.length; i++) {
        final item = dataList[i];
        final nik = nikList[i];
        if (nik.isEmpty) continue;
        String? smId;
        if (item is Map<String, dynamic>) {
          smId = item['sm_id']?.toString().trim() ?? item['id']?.toString().trim();
        } else {
          smId = item?.toString().trim();
        }
        if (smId != null && smId.isNotEmpty) {
          result[nik] = smId;
        }
      }
      for (final item in dataList) {
        if (item is Map<String, dynamic>) {
          final nik = item['nik']?.toString().trim() ??
              item['user_id']?.toString().trim() ??
              item['id_kar']?.toString().trim();
          final smId = item['sm_id']?.toString().trim() ?? item['id']?.toString().trim();
          if (nik != null && nik.isNotEmpty && smId != null && smId.isNotEmpty) {
            result[nik] = smId;
          }
        }
      }
      return result;
    }
    if (res is! Map<String, dynamic>) return result;
    dynamic smIdsData = res['sm_ids'] ?? res['data']?['sm_ids'];
    if (smIdsData is Map) {
      for (final nik in nikList) {
        final v = smIdsData[nik] ?? smIdsData[nik.toString()];
        if (v != null) {
          final s = v.toString().trim();
          if (s.isNotEmpty) result[nik] = s;
        }
      }
    } else if (smIdsData is List) {
      for (int i = 0; i < smIdsData.length && i < nikList.length; i++) {
        final v = smIdsData[i];
        final nik = nikList[i];
        if (v != null && nik.isNotEmpty) {
          final s = v.toString().trim();
          if (s.isNotEmpty) result[nik] = s;
        }
      }
    } else {
      // result.sm_id (single) — satu penerima
      final singleSmId = res['sm_id']?.toString().trim();
      if (singleSmId != null && singleSmId.isNotEmpty && nikList.length == 1 && nikList.first.isNotEmpty) {
        result[nikList.first] = singleSmId;
      }
    }
    // result.data sebagai array [{nik, sm_id}], [{sm_id}], atau [sm_id1, sm_id2, ...]
    if (result.isEmpty) {
      final data = res['data'];
      if (data is List) {
        for (int i = 0; i < data.length && i < nikList.length; i++) {
          final item = data[i];
          final nik = nikList[i];
          if (nik.isEmpty) continue;
          String? smId;
          if (item is Map<String, dynamic>) {
            smId = item['sm_id']?.toString().trim() ?? item['id']?.toString().trim();
          } else {
            smId = item?.toString().trim();
          }
          if (smId != null && smId.isNotEmpty) {
            result[nik] = smId;
          }
        }
        // Fallback: item punya nik, match by nik
        if (result.isEmpty) {
          for (final item in data) {
            if (item is Map<String, dynamic>) {
              final nik = item['nik']?.toString().trim() ??
                  item['user_id']?.toString().trim() ??
                  item['id_kar']?.toString().trim();
              final smId = item['sm_id']?.toString().trim() ?? item['id']?.toString().trim();
              if (nik != null && nik.isNotEmpty && smId != null && smId.isNotEmpty) {
                result[nik] = smId;
              }
            }
          }
        }
      }
    }
    // Root level single sm_id + nik (beberapa backend return di root)
    if (result.isEmpty && nikList.length == 1 && nikList.first.isNotEmpty) {
      final rootSmId = response['sm_id']?.toString().trim() ?? response['surat_masuk_id']?.toString().trim();
      final rootNik = response['nik']?.toString().trim() ?? response['nik_penerima']?.toString().trim();
      if (rootSmId != null && rootSmId.isNotEmpty && (rootNik == null || rootNik == nikList.first)) {
        result[nikList.first] = rootSmId;
      }
    }
    if (result.isEmpty) {
      final singleSmId = res['sm_id']?.toString().trim() ?? res['id']?.toString().trim();
      if (singleSmId != null && singleSmId.isNotEmpty && nikList.length == 1 && nikList.first.isNotEmpty) {
        result[nikList.first] = singleSmId;
      }
    }
    // result.ids atau result.surat_masuk_ids sebagai array primitif [sm_id1, sm_id2] (urutan = kepada)
    if (result.isEmpty) {
      final idsList = res['ids'] ?? res['surat_masuk_ids'];
      if (idsList is List) {
        for (var i = 0; i < nikList.length && i < idsList.length; i++) {
          final nik = nikList[i];
          final smId = idsList[i]?.toString().trim();
          if (nik.isNotEmpty && smId != null && smId.isNotEmpty) {
            result[nik] = smId;
          }
        }
      }
    }
    return result;
  }

  /// Parse sm_id list dari response GET view (fallback bila API kirim tidak return sm_id).
  List<String> _parseSmIdsFromViewResponse(dynamic response) {
    final list = <String>[];
    if (response is! Map<String, dynamic>) return list;
    final result = response['result'];
    dynamic ids = (result is Map ? result['surat_masuk_ids'] : null) ??
        (result is Map ? result['sm_ids'] : null) ??
        (result is Map ? result['linked_surat_masuk'] : null);
    if (ids is List) {
      for (final e in ids) {
        final s = e?.toString().trim();
        if (s != null && s.isNotEmpty) list.add(s);
      }
    }
    if (ids is Map) {
      for (final v in ids.values) {
        final s = v?.toString().trim();
        if (s != null && s.isNotEmpty) list.add(s);
      }
    }
    if (list.isEmpty && result is Map) {
      final data = result['data'];
      if (data is List) {
        for (final e in data) {
          if (e is Map) {
            final s = (e['sm_id'] ?? e['id'])?.toString().trim();
            if (s != null && s.isNotEmpty) list.add(s);
          }
        }
      }
    }
    // curKoreksi / detail sering dipakai setelah kirim
    if (list.isEmpty && result is Map) {
      final cur = result['curKoreksi'] ?? result['detail'];
      if (cur is Map) {
        final single = (cur['surat_masuk_id'] ?? cur['sm_id'] ?? cur['id'])?.toString().trim();
        if (single != null && single.isNotEmpty) list.add(single);
        final arr = cur['surat_masuk_ids'] ?? cur['sm_ids'];
        if (arr is List) {
          for (final e in arr) {
            final s = e?.toString().trim();
            if (s != null && s.isNotEmpty && !list.contains(s)) list.add(s);
          }
        }
      }
    }
    if (list.isEmpty && result is Map && result['data'] is Map) {
      final data = result['data'] as Map;
      final s = (data['surat_masuk_id'] ?? data['sm_id'] ?? data['id'])?.toString().trim();
      if (s != null && s.isNotEmpty) list.add(s);
    }
    return list;
  }

  /// Parse nik penerima dari response API kirim-draft (fallback bila sk_pemeriksa tidak ada).
  String? _parseNikFromKirimDraftResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return null;
    final r = response['result'] ?? response['data'];
    if (r is Map<String, dynamic>) {
      final nik = r['nik']?.toString().trim() ??
          r['user_id']?.toString().trim() ??
          r['id_kar']?.toString().trim() ??
          r['pemeriksa_user_id']?.toString().trim();
      if (nik != null && nik.isNotEmpty) return nik;
      final nextStep = r['next_step'] ?? r['to'] ?? r['recipient'];
      if (nextStep is Map<String, dynamic>) {
        final n = nextStep['nik'] ?? nextStep['user_id'] ?? nextStep['id_kar'];
        if (n != null) return n.toString().trim();
      }
    }
    if (r is List && r.isNotEmpty && r[0] is Map<String, dynamic>) {
      final p = r[0] as Map<String, dynamic>;
      return p['nik']?.toString().trim() ??
          p['user_id']?.toString().trim() ??
          p['id_kar']?.toString().trim();
    }
    return null;
  }

  /// POST /api/surat-keluar/kirim-draft. Body: sk_id, sk_alur_id.
  Future<void> _kirimKePemeriksa() async {
    if (_detail == null || _kirimKePemeriksaLoading) return;
    final skAlurId = _koreksiSkAlurId?.trim();
    if (skAlurId == null || skAlurId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Data alur tidak tersedia. Tidak dapat mengirim ke pemeriksa.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    setState(() {
      _kirimKePemeriksaLoading = true;
    });
    try {
      final response = await ApiService.postNusareka(
        ApiConstants.nusarekaSuratKeluarKirimDraftEndpoint,
        {'sk_id': _detail!.skId, 'sk_alur_id': skAlurId},
      );
      if (!mounted) return;
      setState(() {
        _kirimKePemeriksaLoading = false;
        _koreksiDapatKirimDraft = false;
        _dataChanged = true;
      });
      // Push notif: Konseptor mengirim koreksi ke pemeriksa → type koreksi_surat
      String? nik = _koreksiPemeriksaNik?.trim();
      if (nik == null || nik.isEmpty) {
        nik = _parseNikFromKirimDraftResponse(response);
      }
      if (nik != null && nik.isNotEmpty) {
        ApprovalNotificationService.sendNusarekaNotification(
          nik: nik,
          documentId: _detail!.skId,
          type: 'koreksi_surat',
          title: 'Koreksi Surat',
          body: 'Surat "${_detail!.hal}" dikirim ke Anda untuk diperiksa.',
          skId: _detail!.skId,
        ).catchError((_) => false);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Surat berhasil dikirim ke pemeriksa.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.success,
        ),
      );
      await _load();
      if (mounted) {
        _koreksiViewLoaded = false;
        _loadKoreksiView();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _kirimKePemeriksaLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim: ${e.toString().replaceAll('Exception: ', '')}'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _penandatanganReject() async {
    if ((_koreksiSkId == null && _detail == null) || _penandatanganActionLoading) return;
    setState(() => _penandatanganActionLoading = true);
    final catatan = _koreksiCatatanController.text.trim();
    final keterangan = catatan.isNotEmpty ? catatan : 'Ditolak';
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratKeluarRejectEndpoint,
        {
          'sk_id': _koreksiSkId ?? _detail!.skId,
          'keterangan_aksi': keterangan,
        },
      );
      if (!mounted) return;
      setState(() {
        _penandatanganActionLoading = false;
        _dataChanged = true;
      });
      // Push notif: Pemeriksa mengembalikan surat ke konseptor
      String? konseptorNik = _koreksiKonseptorNik?.trim();
      if ((konseptorNik == null || konseptorNik.isEmpty) && _timeline.isNotEmpty) {
        konseptorNik = _timeline.first.userId.trim();
      }
      if (konseptorNik != null && konseptorNik.isNotEmpty) {
        ApprovalNotificationService.sendNusarekaNotification(
          nik: konseptorNik,
          documentId: _detail!.skId,
          type: 'koreksi_surat',
          title: 'Surat Dikembalikan',
          body: 'Surat "${_detail!.hal}" dikembalikan oleh pemeriksa untuk diperbaiki.',
          skId: _detail!.skId,
        ).catchError((_) => false);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Surat dikembalikan ke konseptor.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
      await _load();
      if (mounted) {
        _koreksiViewLoaded = false;
        _loadKoreksiView();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _penandatanganActionLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengembalikan: ${e.toString().replaceAll('Exception: ', '')}'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  void _showBsreSignDialog(String skId, {VoidCallback? onCancel}) {
    final nikController = TextEditingController();
    final passphraseController = TextEditingController();
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navyBlue.withValues(alpha: 0.15),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header dengan gradient
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.gradientBlue,
                          AppColors.navyBlue,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.fingerprint_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tandatangan BSRE',
                                style: AppTextStyles.h3.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Masukkan NIK (KTP) anda yang sudah terdaftar bsre',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Content
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: nikController,
                          decoration: InputDecoration(
                            labelText: 'NIK',
                            hintText: 'Nomor Induk Kependudukan',
                            prefixIcon: Icon(
                              Icons.badge_outlined,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                            filled: true,
                            fillColor: AppColors.backgroundLight,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: AppColors.inputBorder.withValues(alpha: 0.8),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.gradientBlue,
                                width: 1.5,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: passphraseController,
                          decoration: InputDecoration(
                            labelText: 'Passphrase',
                            hintText: 'Passphrase sertifikat',
                            prefixIcon: Icon(
                              Icons.lock_outline_rounded,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                            filled: true,
                            fillColor: AppColors.backgroundLight,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: AppColors.inputBorder.withValues(alpha: 0.8),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.gradientBlue,
                                width: 1.5,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                        ),
                      ],
                    ),
                  ),
                  // Actions
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isLoading
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    onCancel?.call();
                                  },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              side: BorderSide(
                                color: AppColors.inputBorder,
                              ),
                            ),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: isLoading
                                ? null
                                : () async {
                                    final nik = nikController.text.trim();
                                    final passphrase = passphraseController.text;
                                    if (nik.isEmpty || passphrase.isEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('NIK dan passphrase wajib diisi.'),
                                          behavior: SnackBarBehavior.floating,
                                          backgroundColor: AppColors.error,
                                        ),
                                      );
                                      return;
                                    }
                                    setDialogState(() => isLoading = true);
                                    try {
                                      await ApiService.postNusareka(
                                        ApiConstants.nusarekaSuratKeluarTteSignEndpoint,
                                        {
                                          'sk_id': int.tryParse(skId) ?? skId,
                                          'nik': nik,
                                          'passphrase': passphrase,
                                        },
                                      );
                                      if (!context.mounted) return;
                                      // BSRE: tandatangani dulu (docx) — konversi ke PDF diserahkan ke backend setelah BSRE sukses
                                      // agar tidak ada race: app tidak panggil convert-to-pdf di sini (backend yang konversi)
                                      if (mounted) setState(() => _dataChanged = true);
                                      Navigator.pop(ctx);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Surat berhasil ditandatangani (BSRE).'),
                                          behavior: SnackBarBehavior.floating,
                                          backgroundColor: AppColors.success,
                                        ),
                                      );
                                      await _load();
                                      if (mounted) {
                                        _koreksiViewLoaded = false;
                                        _loadKoreksiView();
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Gagal tandatangan BSRE: ${e.toString().replaceAll('Exception: ', '')}',
                                            ),
                                            behavior: SnackBarBehavior.floating,
                                            backgroundColor: AppColors.error,
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (context.mounted) {
                                        setDialogState(() => isLoading = false);
                                      }
                                    }
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gradientBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: isLoading
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check_circle_outline_rounded, size: 20),
                            label: Text(isLoading ? 'Memproses...' : 'Tandatangani'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _penandatanganTandatangani() async {
    if ((_koreksiSkId == null && _detail == null) || _penandatanganActionLoading) return;
    final skId = _koreksiSkId ?? _detail!.skId;

    if (_koreksiViaBsre) {
      _showBsreSignDialog(skId);
      return;
    }

    setState(() => _penandatanganActionLoading = true);
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratKeluarTandatanganiEndpoint,
        {'sk_id': skId, 'no_surat_id': 0, 'convert_to_pdf': false},
      );
      if (!mounted) return;

      // Setelah tandatangani berhasil, otomatis convert ke PDF
      await _callConvertToPdfApi(skId);
      if (!mounted) return;

      setState(() {
        _penandatanganActionLoading = false;
        _dataChanged = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Surat berhasil ditandatangani.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.success,
        ),
      );
      await _load();
      if (mounted) {
        _koreksiViewLoaded = false;
        _loadKoreksiView();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _penandatanganActionLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menandatangani: ${e.toString().replaceAll('Exception: ', '')}'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  /// URL untuk file histori koreksi (file_dst dari API).
  String? _getHistoriFileUrl(String? fileDst) {
    if (fileDst == null || fileDst.trim().isEmpty) return null;
    final path = fileDst.startsWith('/') ? fileDst.substring(1) : fileDst;
    return '$suratKeluarFileBaseUrl/$path';
  }

  /// Cek apakah file adalah format Office (docx, doc, xlsx, xls, pptx, ppt).
  bool _isOfficeFile(String? fileDst) {
    if (fileDst == null || fileDst.trim().isEmpty) return false;
    final lower = fileDst.toLowerCase();
    return lower.endsWith('.docx') ||
        lower.endsWith('.doc') ||
        lower.endsWith('.xlsx') ||
        lower.endsWith('.xls') ||
        lower.endsWith('.pptx') ||
        lower.endsWith('.ppt');
  }

  /// URL Office Online embed untuk preview file (docx, xlsx, pptx, dll).
  static const String _officeEmbedBase =
      'https://view.officeapps.live.com/op/embed.aspx';

  /// Ambil nama file dari file_dst (path) agar ekstensi asli (.docx, .pdf, dll.) tetap dipakai.
  String _getHistoriFileNameFromPath(String fileDst, String fallbackBaseName) {
    final path = fileDst.trim();
    if (path.isEmpty) return '$fallbackBaseName.pdf';
    final lastSlash = path.lastIndexOf('/');
    final fileName = lastSlash >= 0 ? path.substring(lastSlash + 1) : path;
    if (fileName.isEmpty) return '$fallbackBaseName.pdf';
    return fileName;
  }

  Future<void> _downloadHistoriFile(String fileDst, String fallbackBaseName) async {
    final url = _getHistoriFileUrl(fileDst);
    if (url == null) return;
    setState(() => _downloadingHistoriFileDst = fileDst);
    try {
      final uri = Uri.parse(url);
      var headers = ApiService.getEofficeHeaders();
      var response = await http.get(uri, headers: headers);
      if (response.statusCode == 401 || response.statusCode == 403) {
        response = await http.get(uri);
      }
      if (!mounted) return;
      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        final name = _getHistoriFileNameFromPath(fileDst, fallbackBaseName);
        final path = await surat_download.saveSuratPdfToAppDir(bytes, name);
        if (!mounted) return;
        if (path != null && path.isNotEmpty) {
          await _sendSuratDownloadNotification(name, path);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('File berhasil diunduh. Ketuk notifikasi untuk membuka.'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else if (kIsWeb) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unduh tidak tersedia di browser'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Gagal mengunduh file'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Gagal mengunduh file'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingHistoriFileDst = null);
    }
  }

  Future<void> _downloadSuratOfficeFile() async {
    final url = _suratFileUrl;
    if (url == null || url.trim().isEmpty) return;
    final fileDst = _suratFile?.fileDst ?? '';
    final noSurat = (_detail?.noSurat ?? 'surat').replaceAll(RegExp(r'[/\\]'), '_');
    final name = _getHistoriFileNameFromPath(fileDst, 'Surat_$noSurat');
    try {
      final uri = Uri.parse(url);
      var headers = ApiService.getEofficeHeaders();
      var response = await http.get(uri, headers: headers);
      if (response.statusCode == 401 || response.statusCode == 403) {
        response = await http.get(uri);
      }
      if (!mounted) return;
      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        final path = await surat_download.saveSuratPdfToAppDir(bytes, name);
        if (!mounted) return;
        if (path != null && path.isNotEmpty) {
          await _sendSuratDownloadNotification(name, path);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('File berhasil diunduh. Ketuk notifikasi untuk membuka.'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else if (kIsWeb) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unduh tidak tersedia di browser'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Gagal mengunduh file'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Gagal mengunduh file'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _downloadSuratPdf() async {
    final bytes = _suratPdfBytes;
    if (bytes == null || bytes.isEmpty) return;
    try {
      final noSurat = (_detail?.noSurat ?? 'surat').replaceAll(RegExp(r'[/\\]'), '_');
      final name = 'Surat_$noSurat.pdf';
      final path = await surat_download.saveSuratPdfToAppDir(bytes, name);
      if (!mounted) return;
      if (path != null && path.isNotEmpty) {
        await _sendSuratDownloadNotification(name, path);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Surat berhasil diunduh. Ketuk notifikasi untuk membuka file.'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (kIsWeb) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unduh tidak tersedia di browser'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Gagal mengunduh surat'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildFileSuratTab() {
    if (_suratFileUrl == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.picture_as_pdf_rounded,
              size: 64,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'File surat tidak tersedia',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    // File Office (docx, xlsx, pptx): tampilkan embed langsung + Unduh di atas
    if (_isOfficeFile(_suratFile?.fileDst)) {
      final embedUrl =
          '$_officeEmbedBase?src=${Uri.encodeComponent(_suratFileUrl!)}';
      return Padding(
        padding: const EdgeInsets.fromLTRB(AppSizes.lg, AppSizes.sm, AppSizes.lg, AppSizes.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _downloadSuratOfficeFile(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gradientBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSizes.lg,
                    vertical: AppSizes.sm,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 20),
                label: const Text('Unduh File'),
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return kIsWeb
                        ? InteractiveViewer(
                            minScale: 0.5,
                            maxScale: 4.0,
                            child: SizedBox(
                              width: constraints.maxWidth,
                              height: constraints.maxHeight,
                              child: WebIFrameView(url: embedUrl),
                            ),
                          )
                        : _OfficeEmbedView(embedUrl: embedUrl);
                  },
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.lg,
        AppSizes.sm,
        AppSizes.lg,
        AppSizes.lg,
      ),
      child: SizedBox(
        height: double.infinity,
        child: _buildSuratCard(),
      ),
    );
  }

  Widget _buildDetailTab() {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.gradientBlue,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          AppSizes.sm,
          AppSizes.lg,
          AppSizes.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeaderCard(),
            if (_detail!.recipients.isNotEmpty) ...[
              const SizedBox(height: AppSizes.md),
              _buildKepadaCard(),
            ],
            const SizedBox(height: AppSizes.md),
            _buildHalCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineTab() {
    if (_timelineLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Memuat timeline...',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_timelineError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 64,
                color: AppColors.error.withValues(alpha: 0.8),
              ),
              const SizedBox(height: AppSizes.md),
              Text(
                _timelineError!,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSizes.lg),
              FilledButton.icon(
                onPressed: _loadTimeline,
                icon: const Icon(Icons.refresh_rounded, size: 20),
                label: const Text('Coba lagi'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gradientBlue,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_timeline.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.timeline_rounded,
              size: 64,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Timeline tidak tersedia',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTimeline,
      color: AppColors.gradientBlue,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          0,
          AppSizes.lg,
          AppSizes.lg,
        ),
        itemCount: _timeline.length,
        itemBuilder: (context, index) {
          final item = _timeline[index];
          final isLast = index == _timeline.length - 1;
          return _buildTimelineItem(item, isLast);
        },
      ),
    );
  }

  /// Tab Koreksi Surat.
  /// - Mode penandatangan (Kembalikan + Tandatangani): bila user login = penandatangan ATAU pemeriksa (yang sama dengan penandatangan).
  /// - Mode konseptor (Kirim ke Pemeriksa): bila user login = konseptor.
  /// Matching nama fleksibel (contains) untuk handle format berbeda mis. "Name" vs "Name, S.ST".
  bool _namaCocok(String? namaApi, String namaUser) {
    if (namaApi == null || namaApi.trim().isEmpty || namaUser.isEmpty) return false;
    final a = namaApi.trim().toLowerCase();
    return a == namaUser || a.contains(namaUser) || namaUser.contains(a.split(',').first.trim());
  }

  Widget _buildKoreksiSuratTab() {
    final penandatanganNama = _koreksiPenandatanganNama;
    final pemeriksaNama = _koreksiPemeriksaNama;
    final currentUserFullName = (context.read<AuthProvider>().user?.fullName ?? '').trim().toLowerCase();
    final isUserPenandatangan = _namaCocok(penandatanganNama, currentUserFullName);
    final isUserPemeriksa = _namaCocok(pemeriksaNama, currentUserFullName);
    // Bila judul "Detail Koreksi Surat" = konteks koreksi → WAJIB tampilkan aksi Tandatangani/Kembalikan (bukan "Anda sudah Mengirim draft")
    final isKoreksiContext = widget.appBarTitle == 'Detail Koreksi Surat';
    final showPenandatanganActions = isUserPenandatangan ||
        isUserPemeriksa ||
        isKoreksiContext ||
        widget.fromPushNotif;

    if (showPenandatanganActions) {
      final ket = (_detail?.statusSuratKeterangan ?? '').trim().toLowerCase();
      if (ket.contains('tte') || ket.contains('ditandatangani')) {
        return _buildKoreksiDitandatanganiTab();
      }
      return _buildKoreksiPenandatanganTab();
    }

    final pemeriksaJabatan = _koreksiPemeriksaJabatan;
    final penandatanganJabatan = _koreksiPenandatanganJabatan;

    Widget content;
    if (_koreksiViewLoading) {
      content = Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Memuat data koreksi...',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    } else {
      content = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          AppSizes.sm,
          AppSizes.lg,
          AppSizes.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Pemeriksa Berikutnya
            Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(color: AppColors.inputBorder, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pemeriksa Berikutnya',
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  pemeriksaJabatan?.trim().isNotEmpty == true ? pemeriksaJabatan! : '—',
                  style: AppTextStyles.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (pemeriksaNama != null && pemeriksaNama.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    pemeriksaNama,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSizes.md),
          // Penandatangan
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(color: AppColors.inputBorder, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Penandatangan',
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  penandatanganJabatan?.trim().isNotEmpty == true ? penandatanganJabatan! : '—',
                  style: AppTextStyles.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (penandatanganNama != null && penandatanganNama.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    penandatanganNama,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
            const SizedBox(height: AppSizes.xl),
            // Aksi: Kirim ke Pemeriksa ATAU pesan "Anda sudah Mengirim draft ini."
            if (_koreksiDapatKirimDraft)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _kirimKePemeriksaLoading ? null : _kirimKePemeriksa,
                  icon: _kirimKePemeriksaLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 20),
                  label: Text(_kirimKePemeriksaLoading ? 'Mengirim...' : 'Kirim ke Pemeriksa'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gradientBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.lg,
                      vertical: AppSizes.sm + 2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    ),
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.md,
                  vertical: AppSizes.sm + 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: Text(
                  'Anda sudah Mengirim draft ini.',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        content,
        if (_kirimKePemeriksaLoading)
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.25),
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.xl,
                      vertical: AppSizes.lg,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: AppColors.gradientBlue,
                          ),
                        ),
                        const SizedBox(height: AppSizes.md),
                        Text(
                          'Sedang mengirim ke pemeriksa...',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// UI Koreksi Surat khusus penandatangan (Penandatangan, Catatan Koreksi/Approval, Nomor Surat, Tipe Tanda Tangan, Convert PDF, BSRE, dan 3 aksi).
  Widget _buildKoreksiPenandatanganTab() {
    final penandatanganJabatan = _koreksiPenandatanganJabatan;
    final penandatanganNama = _koreksiPenandatanganNama;
    final nomorSurat = _detail?.noSurat ?? '-';

    if (_koreksiViewLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Memuat data koreksi...',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSizes.lg,
        AppSizes.sm,
        AppSizes.lg,
        AppSizes.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Penandatangan (seperti di web, kanan atas)
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Penandatangan',
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  penandatanganJabatan?.trim().isNotEmpty == true ? penandatanganJabatan! : '-',
                  style: AppTextStyles.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (penandatanganNama != null && penandatanganNama.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    penandatanganNama,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSizes.lg),

          // Catatan Koreksi / Approval
          Text(
            'Catatan Koreksi / Approval',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _koreksiCatatanController,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Tulis catatan koreksi atau approval...',
              hintStyle: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                borderSide: const BorderSide(color: AppColors.inputBorder, width: 1),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                borderSide: const BorderSide(color: AppColors.gradientBlue, width: 1.2),
              ),
              contentPadding: const EdgeInsets.all(AppSizes.sm),
            ),
            style: AppTextStyles.bodyMedium,
          ),
          const SizedBox(height: AppSizes.lg),

          // Nomor Surat (readonly)
          Text(
            'Nomor Surat',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSizes.md,
              vertical: AppSizes.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.backgroundLight,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(color: AppColors.inputBorder, width: 1),
            ),
            child: Text(
              (nomorSurat.isNotEmpty ? nomorSurat : '—'),
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSizes.lg),

          // Download Docx (jika file Office)
          if (_isOfficeFile(_suratFile?.fileDst))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSizes.lg),
              child: FilledButton.icon(
                onPressed: () => _downloadSuratOfficeFile(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSizes.sm,
                    horizontal: AppSizes.sm,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Download Docx File'),
              ),
            ),

          // BSRE: saat di-check muncul modal NIK & passphrase, submit hit TTE sign API
          CheckboxListTile(
            value: _koreksiViaBsre,
            onChanged: (v) {
              if (v == true) {
                final skId = _koreksiSkId ?? _detail?.skId;
                if (skId != null && skId.isNotEmpty) {
                  _showBsreSignDialog(skId, onCancel: () {
                    setState(() => _koreksiViaBsre = false);
                  });
                }
                setState(() => _koreksiViaBsre = true);
              } else {
                setState(() => _koreksiViaBsre = false);
              }
            },
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              'Tandatangan melalui BSRE',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(height: AppSizes.lg),

          // Aksi: Kembalikan ke Konseptor dan Tandatangani
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _penandatanganActionLoading ? null : _penandatanganReject,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: AppSizes.sm, horizontal: AppSizes.sm),
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _penandatanganActionLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.undo_rounded, size: 18),
                      const SizedBox(width: AppSizes.xs),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kembalikan',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Ke konseptor',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSizes.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _penandatanganActionLoading ? null : _penandatanganTandatangani,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gradientBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: AppSizes.sm, horizontal: AppSizes.sm),
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    ),
                  ),
                  icon: _penandatanganActionLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Tandatangani'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// UI Koreksi Surat ketika status "ditandatangani" (Download Docx, Convert PDF, Kirim Surat).
  Widget _buildKoreksiDitandatanganiTab() {
    final penandatanganJabatan = _koreksiPenandatanganJabatan;
    final penandatanganNama = _koreksiPenandatanganNama;
    final nomorSurat = _detail?.noSurat ?? '-';
    final isPdf = _suratFile != null &&
        ((_suratFile!.fileDst ?? '').toLowerCase().endsWith('.pdf') ||
            (_suratFile!.type ?? '').toLowerCase().contains('pdf'));

    if (_koreksiViewLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Memuat data koreksi...',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSizes.lg,
        AppSizes.sm,
        AppSizes.lg,
        AppSizes.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Penandatangan
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Penandatangan',
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  penandatanganJabatan?.trim().isNotEmpty == true
                      ? penandatanganJabatan!
                      : '-',
                  style: AppTextStyles.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (penandatanganNama != null && penandatanganNama.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    penandatanganNama,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSizes.lg),

          // Nomor Surat
          Text(
            'Nomor Surat',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSizes.md,
              vertical: AppSizes.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.backgroundLight,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(color: AppColors.inputBorder, width: 1),
            ),
            child: Text(
              nomorSurat.isNotEmpty ? nomorSurat : '—',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Digenerate otomatis oleh sistem.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: AppSizes.lg),

          // Status PDF
          Text(
            'Status PDF',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isPdf ? 'File surat sudah berupa PDF' : 'File surat belum berupa PDF',
            style: AppTextStyles.bodyMedium.copyWith(
              color: isPdf ? AppColors.success : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSizes.lg),

          // Download Docx (jika file Office)
          if (_isOfficeFile(_suratFile?.fileDst))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSizes.lg),
              child: FilledButton.icon(
                onPressed: () => _downloadSuratOfficeFile(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: AppSizes.sm, horizontal: AppSizes.sm),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Download Docx File'),
              ),
            ),

          // Kirim Surat
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _kirimSuratLoading ? null : _kirimSurat,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gradientBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: AppSizes.sm, horizontal: AppSizes.md),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
              ),
              icon: _kirimSuratLoading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: const Text('Kirim Surat'),
            ),
          ),
        ],
      ),
    );
  }

  /// Memanggil API convert-to-pdf. Dipanggil otomatis setelah tandatangani berhasil.
  Future<void> _callConvertToPdfApi(String skId) async {
    final res = await ApiService.postNusareka(
      ApiConstants.nusarekaSuratKeluarConvertToPdfEndpoint,
      {'sk_id': skId, 'is_merge': 0},
    );
    if (res['success'] == false) {
      final msg =
          res['msg']?.toString().trim() ?? res['message']?.toString().trim() ?? 'Konversi gagal';
      throw Exception(msg);
    }
  }

  Future<void> _kirimSurat() async {
    if (_detail == null || _kirimSuratLoading) return;
    // ignore: avoid_print
    print('📤 _kirimSurat: Kirim Surat dipanggil');
    final skAlurId = _koreksiSkAlurId?.trim();
    if (skAlurId == null || skAlurId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Data alur tidak tersedia. Tidak dapat mengirim surat.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    setState(() => _kirimSuratLoading = true);
    try {
      // POST /api/surat-keluar/kirim, body: { sk_id, sk_alur_id }
      final skAlurIdNum = int.tryParse(skAlurId);
      // ignore: avoid_print
      print('📤 _kirimSurat: POST /api/surat-keluar/kirim sk_id=${_detail!.skId} sk_alur_id=$skAlurId');
      final response = await ApiService.postNusareka(
        ApiConstants.nusarekaSuratKeluarKirimEndpoint,
        {
          'sk_id': _detail!.skId,
          'sk_alur_id': skAlurIdNum ?? skAlurId,
        },
      );
      if (!mounted) return;
      // ignore: avoid_print
      print('📤 _kirimSurat: Response keys=${(response as Map).keys.toList()}');
      setState(() {
        _kirimSuratLoading = false;
        _dataChanged = true;
      });
      // Push notif Surat Masuk ke penerima (setelah Kirim Surat — TTD BSRE & TTD biasa). Wajib nik + sm_id.
      // id_kar opsional: backend lookup by nik atau id_kar (sama seperti koreksi surat, disposisi).
      final pairsFromResponse = _parseNikSmIdPairsFromKirimResponse(response);
      // ignore: avoid_print
      final rawPreview = _detail!.kepadaRaw ?? 'null';
      print('📤 _kirimSurat: pairsFromResponse=${pairsFromResponse.length}, kepadaRaw=${rawPreview.length > 80 ? "${rawPreview.substring(0, 80)}..." : rawPreview}');
      if (pairsFromResponse.isNotEmpty) {
        // ignore: avoid_print
        print('📤 _kirimSurat: Mengirim push notif dari pairsFromResponse (${pairsFromResponse.length} penerima)');
        for (final p in pairsFromResponse) {
          ApprovalNotificationService.sendNusarekaNotification(
            nik: p.nik,
            documentId: p.smId,
            type: 'surat_masuk',
            title: 'Surat Masuk',
            body: 'Anda menerima surat "${_detail!.hal}".',
            smId: p.smId,
            skId: _detail!.skId,
            idKar: p.idKar,
          ).catchError((_) => false);
        }
      } else {
        // Fallback kepadaRaw dari GET view bila detail.kepadaRaw tidak punya user_id
        var penerima = _parseNikIdKarFromKepada(_detail!.kepadaRaw);
        if (penerima.isEmpty) {
          penerima = _parseNikIdKarFromKepada(_koreksiKepadaRaw);
        }
        // ignore: avoid_print
        print('📤 _kirimSurat: Fallback - penerima=${penerima.length}, koreksiKepadaRaw=${_koreksiKepadaRaw?.length ?? 0} chars');
        final nikList = penerima.map((p) => p.nik).toList();
        final smIdsByNik = _parseSmIdsFromKirimResponse(response, nikList);
        for (final p in penerima) {
          if (p.nik.isNotEmpty) {
            final smId = smIdsByNik[p.nik];
            if (smId == null || smId.trim().isEmpty) continue;
            ApprovalNotificationService.sendNusarekaNotification(
              nik: p.nik,
              documentId: smId,
              type: 'surat_masuk',
              title: 'Surat Masuk',
              body: 'Anda menerima surat "${_detail!.hal}".',
              smId: smId,
              skId: _detail!.skId,
              idKar: p.idKar,
            ).catchError((_) => false);
          }
        }
        // Fallback: satu penerima, sm_id di root/result/data (format backend bervariasi)
        var rootSmId = response['sm_id']?.toString().trim() ??
            response['surat_masuk_id']?.toString().trim();
        if (rootSmId == null || rootSmId.isEmpty) {
          final res = response['result'];
          rootSmId = (res is Map ? res['sm_id'] ?? res['surat_masuk_id'] ?? res['id'] : null)?.toString().trim();
        }
        if (rootSmId == null || rootSmId.isEmpty) {
          final data = response['data'];
          if (data is Map) {
            rootSmId = (data['sm_id'] ?? data['surat_masuk_id'] ?? data['id'])?.toString().trim();
          }
        }
        if (rootSmId == null || rootSmId.isEmpty) {
          final res = response['result'];
          final resData = (res is Map ? res['data'] : null);
          if (resData is Map) {
            rootSmId = (resData['sm_id'] ?? resData['surat_masuk_id'] ?? resData['id'])?.toString().trim();
          }
        }
        if (penerima.length == 1 && penerima.first.nik.isNotEmpty && smIdsByNik.isEmpty && rootSmId != null && rootSmId.isNotEmpty) {
          final p = penerima.first;
          ApprovalNotificationService.sendNusarekaNotification(
            nik: p.nik,
            documentId: rootSmId,
            type: 'surat_masuk',
            title: 'Surat Masuk',
            body: 'Anda menerima surat "${_detail!.hal}".',
            smId: rootSmId,
            skId: _detail!.skId,
            idKar: p.idKar,
          ).catchError((_) => false);
        }
        // Fallback: fetch sm_id dari GET view setelah kirim (bisa berisi linked surat masuk)
        if (penerima.isNotEmpty && smIdsByNik.isEmpty && (rootSmId == null || rootSmId.isEmpty)) {
          try {
            final viewRes = await ApiService.getNusareka(
                '${ApiConstants.nusarekaSuratKeluarViewPath}/${_detail!.skId}');
            final viewSmIds = _parseSmIdsFromViewResponse(viewRes);
            final res = viewRes['result'];
            // ignore: avoid_print
            print('📤 _kirimSurat: GET view - viewSmIds=${viewSmIds.length}, result keys=${res is Map ? (res as Map).keys.toList() : 'n/a'}');
            if (viewSmIds.isNotEmpty) {
              // ignore: avoid_print
              print('📤 _kirimSurat: Fallback GET view - kirim notif ke ${penerima.length} penerima');
              for (var i = 0; i < penerima.length && i < viewSmIds.length; i++) {
                final p = penerima[i];
                final smId = viewSmIds[i];
                if (p.nik.isNotEmpty && smId.isNotEmpty) {
                  ApprovalNotificationService.sendNusarekaNotification(
                    nik: p.nik,
                    documentId: smId,
                    type: 'surat_masuk',
                    title: 'Surat Masuk',
                    body: 'Anda menerima surat "${_detail!.hal}".',
                    smId: smId,
                    skId: _detail!.skId,
                    idKar: p.idKar,
                  ).catchError((_) => false);
                }
              }
            } else if (penerima.isNotEmpty) {
              // API kirim hanya return success/msg; GET view tidak punya sm_id. Kirim notif pakai sk_id agar API push ke-hit.
              final p = penerima.first;
              // ignore: avoid_print
              print('📤 _kirimSurat: Fallback tanpa sm_id - kirim notif ke NIK=${p.nik} documentId=sk_id=${_detail!.skId}');
              ApprovalNotificationService.sendNusarekaNotification(
                nik: p.nik,
                documentId: _detail!.skId,
                type: 'surat_masuk',
                title: 'Surat Masuk',
                body: 'Anda menerima surat "${_detail!.hal}".',
                smId: _detail!.skId,
                skId: _detail!.skId,
                idKar: p.idKar,
              ).catchError((_) => false);
            }
          } catch (e) {
            // ignore: avoid_print
            print('📤 _kirimSurat: GET view error - $e');
            if (penerima.isNotEmpty) {
              final p = penerima.first;
              // ignore: avoid_print
              print('📤 _kirimSurat: Fallback setelah error - kirim notif ke NIK=${p.nik} documentId=sk_id=${_detail!.skId}');
              ApprovalNotificationService.sendNusarekaNotification(
                nik: p.nik,
                documentId: _detail!.skId,
                type: 'surat_masuk',
                title: 'Surat Masuk',
                body: 'Anda menerima surat "${_detail!.hal}".',
                smId: _detail!.skId,
                skId: _detail!.skId,
                idKar: p.idKar,
              ).catchError((_) => false);
            }
          }
        }
        // Fallback terakhir: response root punya nik + sm_id (format: { success, sm_id, nik } atau { result: { sm_id, nik } })
        var rootNik = response['nik']?.toString().trim() ?? response['nik_penerima']?.toString().trim();
        if (rootNik == null || rootNik.isEmpty) {
          final res = response['result'];
          if (res is Map) {
            rootNik = res['nik']?.toString().trim() ?? res['nik_penerima']?.toString().trim() ?? res['user_id']?.toString().trim();
          }
        }
        if ((penerima.isEmpty || smIdsByNik.isEmpty) && rootSmId != null && rootSmId.isNotEmpty && rootNik != null && rootNik.isNotEmpty) {
          // ignore: avoid_print
          print('📤 _kirimSurat: Fallback root nik+sm_id - kirim notif ke NIK=$rootNik sm_id=$rootSmId');
          ApprovalNotificationService.sendNusarekaNotification(
            nik: rootNik,
            documentId: rootSmId,
            type: 'surat_masuk',
            title: 'Surat Masuk',
            body: 'Anda menerima surat "${_detail!.hal}".',
            smId: rootSmId,
            skId: _detail!.skId,
          ).catchError((_) => false);
        }
        if (penerima.isEmpty && (rootSmId == null || rootSmId.isEmpty) && pairsFromResponse.isEmpty) {
          // ignore: avoid_print
          print('⚠️ _kirimSurat: Tidak ada nik+sm_id ditemukan - push notif TIDAK dikirim. Response structure mungkin berbeda.');
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Surat berhasil dikirim.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.success,
        ),
      );
      await _load();
      if (mounted) {
        _koreksiViewLoaded = false;
        _loadKoreksiView();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _kirimSuratLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim: ${e.toString().replaceAll('Exception: ', '')}'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  /// Tab Histori Koreksi (khusus ketika layar dibuka sebagai "Detail Koreksi Surat").
  /// Data dari field `histori` pada response GET /api/surat-keluar/view/{sk_id}.
  Widget _buildHistoriKoreksiTab() {
    if (_koreksiViewLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Memuat histori koreksi...',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    if (!_koreksiViewLoaded) {
      if (_detail != null && !_koreksiViewLoading) {
        _loadKoreksiView();
      }
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Memuat histori koreksi...',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    if (_koreksiHistori.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history_rounded,
              size: 56,
              color: AppColors.textSecondary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              'Belum ada histori koreksi',
              style: AppTextStyles.h3.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              'Histori koreksi akan muncul setelah surat dikoreksi.',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (_selectedHistoriKoreksiIndex >= _koreksiHistori.length) {
      _selectedHistoriKoreksiIndex = 0;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sub-tabs: Draft, Koreksi 1, Koreksi 2, ... (seperti referensi web)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(AppSizes.md, AppSizes.sm, AppSizes.md, 0),
          child: Row(
            children: List.generate(_koreksiHistori.length, (index) {
              final isSelected = _selectedHistoriKoreksiIndex == index;
              final label = index == 0 ? 'Draft' : 'Koreksi $index';
              return Padding(
                padding: const EdgeInsets.only(right: AppSizes.xs),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => setState(() => _selectedHistoriKoreksiIndex = index),
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.md,
                        vertical: AppSizes.sm,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.gradientBlue
                            : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            index == 0 ? Icons.edit_note_rounded : Icons.settings_rounded,
                            size: 16,
                            color: isSelected ? Colors.white : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            label,
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isSelected ? Colors.white : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: AppSizes.sm),
        Expanded(
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppSizes.md, AppSizes.sm, AppSizes.md, AppSizes.xl),
            itemCount: 1,
            itemBuilder: (context, _) {
              final index = _selectedHistoriKoreksiIndex;
              final h = _koreksiHistori[index];
        final nama = h['nama']?.toString() ?? '-';
        final createdAt = h['created_at']?.toString();
        final createdText = createdAt != null && createdAt.isNotEmpty
            ? _formatTimelineDateShort(createdAt)
            : '';
        final catatan = h['sk_catatan']?.toString() ?? '-';
        final hal = h['sk_hal']?.toString() ?? '-';
        final isiSuratHtml = h['sk_isi_surat']?.toString();
        final isiSurat = isiSuratHtml == null
            ? '-'
            : isiSuratHtml.replaceAll(RegExp(r'<[^>]*>'), '').trim();
        final fileDst = h['file_dst']?.toString();
        final hasFile = fileDst != null && fileDst.trim().isNotEmpty;
        final isDownloading = _downloadingHistoriFileDst == fileDst;
        final safeNama = nama.replaceAll(RegExp(r'[^\w\s-]'), '').trim();
        final suggestedName = 'Koreksi_${safeNama.isNotEmpty ? safeNama : index + 1}';

        return Container(
          margin: const EdgeInsets.only(bottom: AppSizes.lg),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppSizes.radiusLg),
            border: Border.all(
              color: AppColors.inputBorder.withValues(alpha: 0.8),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navyBlue.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
              BoxShadow(
                color: AppColors.navyBlue.withValues(alpha: 0.04),
                blurRadius: 4,
                offset: const Offset(0, 0),
                spreadRadius: 0,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: avatar + nama + tanggal
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.gradientBlue.withValues(alpha: 0.08),
                      AppColors.navyBlue.withValues(alpha: 0.04),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.gradientBlue.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.edit_note_rounded,
                        color: AppColors.gradientBlue,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dibuat oleh',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            nama,
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (createdText.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          createdText,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Konten: catatan, perihal, isi, file
              Padding(
                padding: const EdgeInsets.all(AppSizes.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHistoriSection('Catatan', catatan, Icons.note_rounded),
                    const SizedBox(height: AppSizes.sm),
                    _buildHistoriSection('Perihal', hal, Icons.subject_rounded),
                    const SizedBox(height: AppSizes.sm),
                    _buildHistoriSection('Isi Surat', isiSurat, Icons.description_rounded),
                    const SizedBox(height: AppSizes.sm),
                    // File Surat: tombol preview (untuk docx/dll via Office embed) dan download
                    if (hasFile) ...[
                      Row(
                        children: [
                          Icon(Icons.folder_rounded, size: 18, color: AppColors.textSecondary),
                          const SizedBox(width: AppSizes.xs),
                          Text(
                            'File Surat',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (_isOfficeFile(fileDst)) ...[
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: () {
                                  final fileUrl = _getHistoriFileUrl(fileDst);
                                  if (fileUrl == null) return;
                                  final embedUrl =
                                      '$_officeEmbedBase?src=${Uri.encodeComponent(fileUrl)}';
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => WebViewScreen(
                                        url: embedUrl,
                                        title: 'Preview',
                                      ),
                                    ),
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.gradientBlue.withValues(alpha: 0.15),
                                  foregroundColor: AppColors.gradientBlue,
                                  padding: const EdgeInsets.symmetric(vertical: AppSizes.sm, horizontal: AppSizes.md),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                                  ),
                                ),
                                icon: const Icon(Icons.preview_rounded, size: 20),
                                label: const Text('Preview'),
                              ),
                            ),
                            const SizedBox(width: AppSizes.sm),
                          ],
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: isDownloading
                                  ? null
                                  : () => _downloadHistoriFile(fileDst, suggestedName),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.gradientBlue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: AppSizes.sm, horizontal: AppSizes.md),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                                ),
                              ),
                              icon: isDownloading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.download_rounded, size: 20),
                              label: Text(isDownloading ? 'Mengunduh...' : 'Unduh File'),
                            ),
                          ),
                        ],
                      ),
                    ] else
                      _buildHistoriSection('File Surat', '-', Icons.folder_rounded),
                  ],
                ),
              ),
            ],
          ),
        );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHistoriSection(String label, String value, IconData iconData) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(iconData, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: AppSizes.xs),
            Text(
              label,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: AppSizes.xs + 2),
          decoration: BoxDecoration(
            color: AppColors.backgroundLight,
            borderRadius: BorderRadius.circular(AppSizes.radiusSm),
            border: Border.all(color: AppColors.inputBorder.withValues(alpha: 0.6)),
          ),
          child: Text(
            value.isEmpty ? '-' : value,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textPrimary,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineItem(SuratKeluarTimelineItem item, bool isLast) {
    final statusColor = _getTimelineStatusColor(item.statusColor);
    // Ada data aksi = ada waktu_aksi (API pakai status_aksi 1/3/4 untuk aksi selesai)
    final hasAction = item.waktuAksi != null && item.waktuAksi!.trim().isNotEmpty;
    final hasDiterima = item.statusDiterima == '1';
    final hasDibaca = item.statusDibaca == '1';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline indicator
          Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      statusColor,
                      statusColor.withValues(alpha: 0.7),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: statusColor.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  _getTimelineIcon(item.skAlurKeterangan),
                  color: Colors.white,
                  size: 20,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          statusColor.withValues(alpha: 0.4),
                          statusColor.withValues(alpha: 0.1),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSizes.md),
          // Content
          Expanded(
            child: Container(
              margin: EdgeInsets.only(
                bottom: isLast ? 0 : AppSizes.lg,
              ),
              padding: const EdgeInsets.all(AppSizes.md),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.2),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      item.skAlurKeterangan,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.sm),
                  // User info
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.gradientBlue.withValues(alpha: 0.2),
                              AppColors.navyBlue.withValues(alpha: 0.2),
                            ],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.person_outline_rounded,
                          size: 20,
                          color: AppColors.navyBlue,
                        ),
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.nama,
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              item.jabatanSingkat.isNotEmpty
                                  ? item.jabatanSingkat
                                  : item.jabatan,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // Action description
                  if (item.keteranganAksi != null &&
                      item.keteranganAksi!.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSizes.sm),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 14,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.keteranganAksi!,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSizes.sm),
                  // Timeline status: Diterima, Dibaca, Aksi (waktu per kolom saja, tanpa duplikasi di bawah)
                  Row(
                    children: [
                      _buildStatusChip(
                        'Diterima',
                        hasDiterima,
                        item.waktuDiterima,
                      ),
                      const SizedBox(width: 6),
                      _buildStatusChip(
                        'Dibaca',
                        hasDibaca,
                        item.waktuDibaca,
                      ),
                      const SizedBox(width: 6),
                      _buildStatusChip(
                        'Aksi',
                        hasAction,
                        item.waktuAksi,
                        activeLabel: hasAction && item.statusAksiDesc2.isNotEmpty
                            ? item.statusAksiDesc2
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusChip(
    String label,
    bool isActive,
    String? timestamp, {
    String? activeLabel,
  }) {
    final displayLabel = (isActive && activeLabel != null && activeLabel.isNotEmpty)
        ? activeLabel
        : label;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.success.withValues(alpha: 0.1)
              : AppColors.textSecondary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isActive ? Icons.check_circle_rounded : Icons.schedule_rounded,
              size: 16,
              color: isActive ? AppColors.success : AppColors.textSecondary,
            ),
            const SizedBox(height: 4),
            Text(
              displayLabel,
              style: AppTextStyles.bodySmall.copyWith(
                color: isActive ? AppColors.success : AppColors.textSecondary,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                fontSize: activeLabel != null && activeLabel.isNotEmpty ? 9 : 10,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (isActive && timestamp != null && timestamp.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                _formatTimelineDateShort(timestamp),
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 9,
                  height: 1.2,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _getTimelineStatusColor(String statusColor) {
    switch (statusColor.toLowerCase()) {
      case 'success':
        return AppColors.success;
      case 'warning':
        return AppColors.warning;
      case 'danger':
      case 'error':
        return AppColors.error;
      case 'info':
        return AppColors.info;
      case 'primary':
        return AppColors.gradientBlue;
      default:
        return AppColors.gradientBlue;
    }
  }

  /// Format tanggal singkat untuk chip timeline (tanggal, bulan, tahun, jam). Waktu dikonversi ke waktu Indonesia (lokal).
  String _formatTimelineDateShort(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      final local = date.isUtc ? date.toLocal() : date;
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
        'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
      ];
      final h = local.hour.toString().padLeft(2, '0');
      final m = local.minute.toString().padLeft(2, '0');
      return '${local.day} ${months[local.month - 1]} ${local.year}, $h:$m';
    } catch (_) {
      return dateStr;
    }
  }

  IconData _getTimelineIcon(String status) {
    final s = status.toLowerCase();
    if (s.contains('draft')) return Icons.edit_document;
    if (s.contains('koreksi')) return Icons.rate_review_outlined;
    if (s.contains('sign') || s.contains('ttd')) return Icons.draw_outlined;
    if (s.contains('approve') || s.contains('setuju')) {
      return Icons.check_circle_outline;
    }
    if (s.contains('reject') || s.contains('tolak')) return Icons.cancel_outlined;
    return Icons.circle_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && mounted) {
          Navigator.pop(context, _dataChanged);
        }
      },
      child: Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.gradientBlue, AppColors.navyBlue],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 22,
          ),
          onPressed: () {
            if (widget.fromPushNotif) {
              // Dari push: pakai router langsung ke /home (hindari blank).
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  AppRouter.router.go('/home');
                }
              });
            } else {
              Navigator.pop(context, _dataChanged);
            }
          },
        ),
        title: Text(
          widget.appBarTitle ?? 'Detail Surat Keluar',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.2,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _isLoading
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.gradientBlue,
                      ),
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      'Memuat detail...',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSizes.lg),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 64,
                            color: AppColors.error.withValues(alpha: 0.8),
                          ),
                          const SizedBox(height: AppSizes.md),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: AppSizes.lg),
                          FilledButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh_rounded, size: 20),
                            label: const Text('Coba lagi'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gradientBlue,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                    : _detail == null
                    ? Center(
                        child: Text(
                          'Data tidak ditemukan',
                          style: AppTextStyles.bodyLarge.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    : _tabController == null
                    ? const Center(child: CircularProgressIndicator())
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Tab Bar
                          Container(
                            margin: const EdgeInsets.fromLTRB(
                              AppSizes.lg,
                              AppSizes.sm,
                              AppSizes.lg,
                              0,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.navyBlue.withValues(alpha: 0.08),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 6,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: TabBar(
                              controller: _tabController!,
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              indicator: UnderlineTabIndicator(
                                borderSide: BorderSide(
                                  width: 3,
                                  color: AppColors.gradientBlue,
                                ),
                                insets: const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              indicatorSize: TabBarIndicatorSize.tab,
                              dividerColor: Colors.transparent,
                              labelColor: AppColors.navyBlue,
                              unselectedLabelColor: AppColors.textSecondary,
                              labelStyle: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                              unselectedLabelStyle: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                              tabs: [
                                const Tab(
                                  icon: Icon(Icons.picture_as_pdf_rounded, size: 18),
                                  text: 'File Surat',
                                  iconMargin: EdgeInsets.only(bottom: 4),
                                ),
                                const Tab(
                                  icon: Icon(Icons.description_outlined, size: 18),
                                  text: 'Detail',
                                  iconMargin: EdgeInsets.only(bottom: 4),
                                ),
                                const Tab(
                                  icon: Icon(Icons.history_rounded, size: 18),
                                  text: 'Histori Koreksi',
                                  iconMargin: EdgeInsets.only(bottom: 4),
                                ),
                                const Tab(
                                  icon: Icon(Icons.timeline_rounded, size: 18),
                                  text: 'Timeline',
                                  iconMargin: EdgeInsets.only(bottom: 4),
                                ),
                                Tab(
                                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                                  text: () {
                                    final k = (_detail?.statusSuratKeterangan ?? '').trim().toLowerCase();
                                    if (k.contains('dikirim')) return 'Surat Dikirim';
                                    if ((k.contains('tte') || k.contains('ditandatangani')) &&
                                        (widget.appBarTitle ?? '').toLowerCase().contains('koreksi')) {
                                      return 'Finalisasi Surat';
                                    }
                                    return 'Koreksi Surat';
                                  }(),
                                  iconMargin: const EdgeInsets.only(bottom: 4),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSizes.md),
                          // Tab Content
                          Expanded(
                            child: TabBarView(
                              controller: _tabController!,
                              physics: const NeverScrollableScrollPhysics(),
                              children: [
                                _KeepAliveTab(child: _buildFileSuratTab()),
                                _KeepAliveTab(child: _buildDetailTab()),
                                _KeepAliveTab(child: _buildHistoriKoreksiTab()),
                                _KeepAliveTab(child: _buildTimelineTab()),
                                _KeepAliveTab(child: _buildKoreksiSuratTab()),
                              ],
                            ),
                          ),
                        ],
                      ),
      ),
    ),
    );
  }

  Widget _buildHeaderCard() {
    final d = _detail!;
    final noSurat = (d.noSurat ?? '').trim().isEmpty ? '—' : d.noSurat!;
    final statusLabel = d.displayStatusKeterangan;
    final statusColor = _statusColor(d.displayStatusKeterangan);

    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyBlue.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  noSurat,
                  style: AppTextStyles.h3.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyBlue,
                    fontSize: 17,
                  ),
                ),
              ),
              if (statusLabel.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    statusLabel,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.calendar_today_rounded,
                  size: 16, color: AppColors.textSecondary),
              const SizedBox(width: 6),
              Text(
                _formatTglIndo(d.tglSurat),
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKepadaCard() {
    final list = _detail!.recipients;
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () =>
                setState(() => _kepadaExpanded = !_kepadaExpanded),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: AppColors.gradientBlue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Kepada (Tujuan Surat)',
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    _kepadaExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 24,
                    color: AppColors.gradientBlue,
                  ),
                ],
              ),
            ),
          ),
          if (_kepadaExpanded) ...[
            const SizedBox(height: 10),
            ...list.asMap().entries.map((e) {
              final r = e.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e.key + 1}.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.nama,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                              height: 1.35,
                            ),
                          ),
                          if (r.isTembusan)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Tembusan',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildHalCard() {
    final hal = _detail!.hal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.subject_rounded,
                  size: 18, color: AppColors.gradientBlue),
              const SizedBox(width: 8),
              Text(
                'Hal / Perihal',
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hal.isEmpty ? '—' : hal,
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuratCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSizes.md,
        AppSizes.sm + 4,
        AppSizes.md,
        AppSizes.sm,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.picture_as_pdf_rounded,
                  size: 18, color: AppColors.gradientBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Surat',
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (_suratPdfBytes != null && _suratPdfError == null)
                IconButton(
                  onPressed: _downloadSuratPdf,
                  icon: const Icon(Icons.download_rounded),
                  color: AppColors.gradientBlue,
                  tooltip: 'Unduh surat',
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Expanded(
            child: _suratPdfLoading
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.gradientBlue,
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Memuat PDF...',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : _suratPdfError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSizes.md),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 48,
                                color: AppColors.error.withValues(alpha: 0.8),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Surat Gagal Dimuat',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _loadSuratPdf,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Coba lagi'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.gradientBlue,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : kIsWeb && _suratPdfBytes != null
                        ? WebPdfInlineView(
                            bytes: _suratPdfBytes!,
                            filename: 'surat.pdf',
                          )
                        : _suratPdfController != null
                            ? PdfViewPinch(
                                controller: _suratPdfController!,
                                onDocumentError: (_) {
                                  if (mounted) {
                                    setState(() {
                                      _suratPdfController?.dispose();
                                      _suratPdfController = null;
                                      _suratPdfError = 'error';
                                    });
                                  }
                                },
                                minScale: 0.5,
                                maxScale: 3.0,
                              )
                            : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Membungkus konten tab agar state tidak di-dispose saat pindah tab (PDF tetap tampil).
class _KeepAliveTab extends StatefulWidget {
  final Widget child;

  const _KeepAliveTab({required this.child});

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Embed Office Online viewer untuk mobile (WebView).
class _OfficeEmbedView extends StatefulWidget {
  final String embedUrl;

  const _OfficeEmbedView({required this.embedUrl});

  @override
  State<_OfficeEmbedView> createState() => _OfficeEmbedViewState();
}

class _OfficeEmbedViewState extends State<_OfficeEmbedView> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..enableZoom(true)
      ..loadRequest(Uri.parse(widget.embedUrl));
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(controller: _controller);
  }
}
