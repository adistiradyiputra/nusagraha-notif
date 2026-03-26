import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:pdfx/pdfx.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'surat_download_io.dart' if (dart.library.html) 'surat_download_stub.dart' as surat_download;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/routes/app_router.dart';
import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../../../../core/widgets/web_iframe_view.dart';
import '../models/surat_masuk_detail_model.dart';
import '../models/surat_masuk_timeline_model.dart';
import '../widgets/disposisikan_modal.dart';

/// Layar detail surat masuk. Menerima [smIdOrKodeUnik] (sm_id atau kode_unik).
/// [smIdForTimeline] opsional: sm_id untuk memanggil API timeline (GET /api/surat-masuk/timeline/{sm_id}).
/// [fromDisposisiList] true bila dibuka dari menu Disposisi → tampil 3 tombol (Kembalikan, Tutup, Disposisikan).
/// Bila false (dari Surat Masuk) → tampil 2 tombol (Batal Selesai, Disposisikan).
class NusarekaSuratMasukDetailScreen extends StatefulWidget {
  final String smIdOrKodeUnik;
  /// sm_id khusus untuk timeline (dari list item.id). Memastikan timeline selalu pakai API timeline, bukan info.
  final String? smIdForTimeline;
  /// Bila true: tombol Kembalikan Disposisi, Tutup Disposisi, Disposisikan. Bila false: Batal Selesai, Disposisikan.
  final bool fromDisposisiList;
  /// Dari disposisi list: sm_alur_id dan sd_id untuk aksi Tutup/Kembalikan.
  final String? disposisiSmAlurId;
  final String? disposisiSdId;
  /// status_aksi dari list: '3' = Tutup Disposisi → tampil hanya tombol Buka Disposisi.
  final String? disposisiStatusAksi;
  /// true bila dibuka dari push notif → back ke /home (bukan blank)
  final bool fromPushNotif;

  const NusarekaSuratMasukDetailScreen({
    super.key,
    required this.smIdOrKodeUnik,
    this.smIdForTimeline,
    this.fromDisposisiList = false,
    this.disposisiSmAlurId,
    this.disposisiSdId,
    this.disposisiStatusAksi,
    this.fromPushNotif = false,
  });

  @override
  State<NusarekaSuratMasukDetailScreen> createState() =>
      _NusarekaSuratMasukDetailScreenState();
}

class _NusarekaSuratMasukDetailScreenState
    extends State<NusarekaSuratMasukDetailScreen>
    with SingleTickerProviderStateMixin {
  SuratMasukDetail? _detail;
  bool _isLoading = true;
  String? _errorMessage;
  bool _kepadaExpanded = false;
  String? _suratFileUrl;
  SuratMasukDetailFile? _suratFile;
  Uint8List? _suratPdfBytes;
  PdfControllerPinch? _suratPdfController;
  bool _suratPdfLoading = false;
  String? _suratPdfError;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  List<SuratMasukTimelineItem> _timeline = [];
  bool _timelineLoading = false;
  String? _timelineError;
  /// Key: "index_left", "index_right", "index_sd", "index_instruksi" untuk Baca selengkapnya
  final Set<String> _expandedTimelineSections = {};

  bool _batalSelesaiLoading = false;
  bool _tandaiSelesaiLoading = false;
  bool _tutupDisposisiLoading = false;
  bool _kembalikanDisposisiLoading = false;
  bool _bukaDisposisiLoading = false;
  bool _disposisiSudahDibuka = false;
  bool _tandaiDibacaSent = false;
  /// Dari timeline bila dibuka dari push notif (tanpa disposisiSmAlurId/sd_id)
  String? _derivedDisposisiSmAlurId;
  String? _derivedDisposisiSdId;
  String? _derivedDisposisiStatusAksi;

  String? get _effectiveDisposisiSmAlurId =>
      widget.disposisiSmAlurId?.trim().isNotEmpty == true
          ? widget.disposisiSmAlurId!.trim()
          : (_derivedDisposisiSmAlurId?.trim().isNotEmpty == true
              ? _derivedDisposisiSmAlurId!.trim()
              : null);
  String? get _effectiveDisposisiSdId =>
      widget.disposisiSdId?.trim().isNotEmpty == true
          ? widget.disposisiSdId!.trim()
          : (_derivedDisposisiSdId?.trim().isNotEmpty == true
              ? _derivedDisposisiSdId!.trim()
              : null);
  String? get _effectiveDisposisiStatusAksi =>
      widget.disposisiStatusAksi ?? _derivedDisposisiStatusAksi;

  TabController? _tabController;
  int _currentTabIndex = 0;
  /// Daftar semua file (surat + lampiran) yang ditampilkan di tab "File Surat"
  /// Urutan: file surat utama dulu, lalu seluruh lampiran.
  List<SuratMasukDetailFile> _fileTabs = [];
  int _currentFileTabIndex = 0;

  @override
  void dispose() {
    _suratPdfController?.dispose();
    _tabController?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging) return;
      setState(() => _currentTabIndex = _tabController!.index);
      if (_currentTabIndex == 2 && _timeline.isEmpty && !_timelineLoading) {
        _loadTimeline();
      }
    });
    if (!kIsWeb) {
      _initializeSuratDownloadNotifications();
    }
    _load();
    // Timeline dipanggil awal agar bisa POST tandai dibaca (butuh sm_alur_id, sd_id)
    _loadTimeline();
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

  /// Ganti file yang sedang ditampilkan di tab "File Surat"
  /// berdasarkan index di [_fileTabs] (0 = Surat utama, 1..n = Lampiran).
  void _selectFileTab(int index) {
    if (index < 0 || index >= _fileTabs.length) return;
    final file = _fileTabs[index];
    final url = file.fileUrl;

    setState(() {
      _currentFileTabIndex = index;
      _suratFile = file;
      _suratFileUrl = (url != null && url.isNotEmpty) ? url : null;
      _suratPdfBytes = null;
      _suratPdfController?.dispose();
      _suratPdfController = null;
      _suratPdfLoading = false;
      _suratPdfError = null;
    });

    if (_suratFileUrl != null && !_isOfficeFile(_suratFile?.fileDst)) {
      _loadSuratPdf();
    }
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
    if (s.contains('tidak ditemukan') || s.contains('ditolak')) return AppColors.error;
    if (s.contains('selesai')) return AppColors.success;
    if (s.contains('proses disposisi')) return AppColors.warning;
    if (s.contains('terverifikasi') || s.contains('dibaca') || s.contains('verifikasi')) return AppColors.info;
    return AppColors.info;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final idOrKode = widget.smIdOrKodeUnik.trim();
      final isNumericId = RegExp(r'^\d+$').hasMatch(idOrKode);
      final endpoint = isNumericId
          ? '${ApiConstants.nusarekaSuratMasukEndpoint}/$idOrKode'
          : '${ApiConstants.nusarekaSuratMasukEndpoint}/info/$idOrKode';
      final response = await ApiService.getNusareka(endpoint);
      final detail = SuratMasukDetail.fromApiResponse(response);

      // Susun daftar file untuk tab "File Surat":
      // - File utama: flag/keterangan "surat"
      // - Lampiran: file lain setelahnya
      final List<SuratMasukDetailFile> fileTabs = [];
      if (detail != null && detail.files.isNotEmpty) {
        SuratMasukDetailFile? suratFile;
        for (final f in detail.files) {
          final ket = f.keterangan.toLowerCase();
          final flag = (f.flag ?? '').toLowerCase();
          if (flag == 'surat' || ket == 'surat' || ket.contains('surat')) {
            suratFile = f;
            break;
          }
        }
        suratFile ??= detail.files.first;
        fileTabs.add(suratFile);
        for (final f in detail.files) {
          if (identical(f, suratFile)) continue;
          if (f.fileId == suratFile.fileId) continue;
          fileTabs.add(f);
        }
      }

      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isLoading = false;
        _fileTabs = fileTabs;
        _currentFileTabIndex = 0;
        _suratFile = null;
        _suratFileUrl = null;
        _suratPdfBytes = null;
        _suratPdfController?.dispose();
        _suratPdfController = null;
        _suratPdfLoading = false;
        _suratPdfError = null;
      });

      // Pilih file pertama (surat) sebagai default dan muat viewer-nya.
      if (_fileTabs.isNotEmpty) {
        _selectFileTab(0);
      }

      if (detail != null) {
        _loadTimeline();
      } else if (widget.smIdForTimeline?.trim().isNotEmpty == true) {
        _loadTimeline();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  /// Cek apakah file termasuk format Office (docx, xlsx, pptx, dll).
  static bool _isOfficeFile(String? fileDst) {
    if (fileDst == null || fileDst.trim().isEmpty) return false;
    final lower = fileDst.toLowerCase();
    return lower.endsWith('.docx') ||
        lower.endsWith('.doc') ||
        lower.endsWith('.xlsx') ||
        lower.endsWith('.xls') ||
        lower.endsWith('.pptx') ||
        lower.endsWith('.ppt');
  }

  static const String _officeEmbedBase =
      'https://view.officeapps.live.com/op/embed.aspx';

  String _getSuratFileName(String fallbackBaseName) {
    final fileDst = _suratFile?.fileDst?.trim() ?? '';
    if (fileDst.isEmpty) return '$fallbackBaseName.pdf';
    final lastSlash = fileDst.lastIndexOf('/');
    final fileName = lastSlash >= 0 ? fileDst.substring(lastSlash + 1) : fileDst;
    if (fileName.isEmpty) return '$fallbackBaseName.pdf';
    return fileName;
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

  /// Timeline Surat Masuk: HANYA pakai API GET /api/surat-masuk/timeline/{sm_id}
  /// (bukan API info surat masuk). sm_id dari [smIdForTimeline] (dari list) atau response detail.
  Future<void> _loadTimeline() async {
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim())
        ?? '';
    if (smId.isEmpty) {
      setState(() {
        _timelineError = 'sm_id tidak tersedia untuk memuat timeline';
        _timelineLoading = false;
      });
      return;
    }
    setState(() {
      _timelineLoading = true;
      _timelineError = null;
    });
    try {
      final endpoint =
          '${ApiConstants.nusarekaSuratMasukEndpoint}/timeline/$smId';
      final response = await ApiService.getNusareka(endpoint);
      final items = SuratMasukTimelineItem.fromApiResponse(response);
      if (!mounted) return;
      // Dari push notif (tanpa disposisiSmAlurId/sd_id): derive dari timeline
      String? derivedSmAlurId;
      String? derivedSdId;
      String? derivedStatusAksi;
      final hasSmAlurId = widget.disposisiSmAlurId != null &&
          widget.disposisiSmAlurId!.trim().isNotEmpty;
      final hasSdId = widget.disposisiSdId != null &&
          widget.disposisiSdId!.trim().isNotEmpty;
      if (widget.fromDisposisiList && (!hasSmAlurId || !hasSdId) && items.isNotEmpty) {
        final disposisiItems = items.where((e) => e.sdId.trim().isNotEmpty).toList();
        if (disposisiItems.isNotEmpty) {
          final belumDibaca = disposisiItems.where((e) => e.statusDibaca == '0').toList();
          final item = belumDibaca.isNotEmpty ? belumDibaca.last : disposisiItems.last;
          derivedSmAlurId = item.smAlurId.trim().isNotEmpty ? item.smAlurId.trim() : null;
          derivedSdId = item.sdId.trim().isNotEmpty ? item.sdId.trim() : null;
          derivedStatusAksi = item.statusAksi.trim().isNotEmpty ? item.statusAksi.trim() : null;
        }
      }
      setState(() {
        _timeline = items;
        _timelineLoading = false;
        if (derivedSmAlurId != null) _derivedDisposisiSmAlurId = derivedSmAlurId;
        if (derivedSdId != null) _derivedDisposisiSdId = derivedSdId;
        if (derivedStatusAksi != null) _derivedDisposisiStatusAksi = derivedStatusAksi;
      });
      if (!_tandaiDibacaSent && items.isNotEmpty) {
        await _postTandaiDibaca(items);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _timelineError = e.toString().replaceAll('Exception: ', '');
        _timelineLoading = false;
      });
    }
  }

  /// POST tandai sudah dibaca (status 8). Body: sm_alur_id wajib; sd_id opsional (hanya dikirim jika ada).
  /// Pakai baris yang belum dibaca (statusDibaca == '0'); kalau tidak ada, pakai baris terakhir.
  /// Skip bila dibuka dari list disposisi (punya disposisiSmAlurId) — list sudah panggil tandai dibaca.
  /// Jangan skip bila dibuka dari push notif (tidak punya disposisiSmAlurId) — perlu panggil tandai dibaca.
  Future<void> _postTandaiDibaca(List<SuratMasukTimelineItem> items) async {
    if (_tandaiDibacaSent || items.isEmpty) return;
    final openedFromList = widget.disposisiSmAlurId != null &&
        widget.disposisiSmAlurId!.trim().isNotEmpty;
    if (widget.fromDisposisiList && openedFromList) return; // List sudah panggil tandai dibaca
    // Skip status_aksi '1' hanya bila dari list; dari push notif tetap panggil tandai dibaca
    if (openedFromList && items.any((e) => e.statusAksi == '1')) return; // Perlu disposisi; skip agar tidak menimpa
    final belumDibaca = items.where((e) => e.statusDibaca == '0').toList();
    final item = belumDibaca.isNotEmpty ? belumDibaca.first : items.last;
    final smAlurId = item.smAlurId.trim();
    final sdId = item.sdId.trim();
    if (smAlurId.isEmpty) return;
    _tandaiDibacaSent = true;
    try {
      final body = <String, dynamic>{'sm_alur_id': smAlurId};
      if (sdId.isNotEmpty) body['sd_id'] = sdId;
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratMasukBacaEndpoint,
        body,
      );
    } catch (_) {}
  }

  /// Dialog input catatan (opsional) lalu POST batal selesai.
  void _showBatalSelesaiDialog() {
    final controller = TextEditingController();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Batal Selesai'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keterangan (opsional):',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Keterangan batal selesai',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  textInputAction: TextInputAction.done,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _batalSelesai(controller.text.trim());
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: const Text('Batal Selesai'),
            ),
          ],
        );
      },
    );
  }

  /// Batal Selesai: POST disposisi batal-selesai. sm_alur_id dari timeline.
  Future<void> _batalSelesai(String keteranganAksi) async {
    if (_batalSelesaiLoading) return;
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim()) ??
        '';
    if (smId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('sm_id tidak tersedia. Tidak dapat batal selesai.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    if (_timeline.isEmpty && !_timelineLoading) {
      await _loadTimeline();
    }
    if (!mounted) return;
    if (_timeline.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Timeline kosong. Tidak dapat batal selesai.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final lastItem = _timeline.last;
    final smAlurId = lastItem.smAlurId.trim();
    if (smAlurId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('sm_alur_id tidak tersedia dari timeline.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _batalSelesaiLoading = true);
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratMasukDisposisiBatalSelesaiEndpoint,
        {
          'sm_alur_id': smAlurId,
          'keterangan_aksi': keteranganAksi.isEmpty ? 'Batal' : keteranganAksi,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Berhasil batal selesai.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadTimeline();
      // Refresh detail agar status tampil terbaru (nomor 3, Verifikasi, Terverifikasi)
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal batal selesai: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _batalSelesaiLoading = false);
    }
  }

  /// Dialog input catatan (opsional) lalu POST tandai selesai.
  void _showTandaiSelesaiDialog() {
    final controller = TextEditingController();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Tandai Selesai'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keterangan (opsional):',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Catatan selesai',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  textInputAction: TextInputAction.done,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _tandaiSelesai(controller.text.trim());
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.gradientBlue),
              child: const Text('Tandai Selesai'),
            ),
          ],
        );
      },
    );
  }

  /// Tandai Selesai: POST disposisi selesai (status_aksi: 4). sm_alur_id dari timeline.
  Future<void> _tandaiSelesai(String keteranganAksi) async {
    if (_tandaiSelesaiLoading) return;
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim()) ??
        '';
    if (smId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('sm_id tidak tersedia. Tidak dapat tandai selesai.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    if (_timeline.isEmpty && !_timelineLoading) {
      await _loadTimeline();
    }
    if (!mounted) return;
    if (_timeline.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Timeline kosong. Tidak dapat tandai selesai.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final lastItem = _timeline.last;
    final smAlurId = lastItem.smAlurId.trim();
    if (smAlurId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('sm_alur_id tidak tersedia dari timeline.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _tandaiSelesaiLoading = true);
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratMasukDisposisiSelesaiEndpoint,
        {
          'sm_alur_id': smAlurId,
          'status_aksi': 4,
          'keterangan_aksi': keteranganAksi.isEmpty ? 'Selesai' : keteranganAksi,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Berhasil menandai selesai.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadTimeline();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal tandai selesai: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _tandaiSelesaiLoading = false);
    }
  }

  /// Dialog input keterangan (opsional) lalu POST tutup disposisi.
  void _showTutupDisposisiDialog() {
    final smAlurId = _effectiveDisposisiSmAlurId;
    final sdId = _effectiveDisposisiSdId;
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim()) ??
        '';
    if (smAlurId == null || smAlurId.isEmpty || sdId == null || sdId.isEmpty || smId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data disposisi tidak lengkap (sm_alur_id, sd_id, sm_id).'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    final controller = TextEditingController();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Tutup Disposisi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keterangan (opsional):',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Catatan tutup',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  textInputAction: TextInputAction.done,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _tutupDisposisi(controller.text.trim());
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.success),
              child: const Text('Tutup Disposisi'),
            ),
          ],
        );
      },
    );
  }

  /// POST /api/surat-masuk/disposisi/tutup
  Future<void> _tutupDisposisi(String keteranganAksi) async {
    final smAlurId = _effectiveDisposisiSmAlurId ?? '';
    final sdId = _effectiveDisposisiSdId ?? '';
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim()) ??
        '';
    if (smAlurId.isEmpty || sdId.isEmpty || smId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data disposisi tidak lengkap.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _tutupDisposisiLoading = true);
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratMasukDisposisiTutupEndpoint,
        {
          'sm_alur_id': smAlurId,
          'sd_id': sdId,
          'sm_id': smId,
          'status_aksi': 3,
          'keterangan_aksi': keteranganAksi,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Disposisi berhasil ditutup.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      _loadTimeline();
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal tutup disposisi: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _tutupDisposisiLoading = false);
    }
  }

  /// Buka Disposisi: POST /api/surat-masuk/disposisi/buka — body hanya { "sd_id": "..." }.
  Future<void> _bukaDisposisi() async {
    final sdId = _effectiveDisposisiSdId ?? '';
    if (sdId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data disposisi tidak lengkap (sd_id).'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _bukaDisposisiLoading = true);
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratMasukDisposisiBukaEndpoint,
        {'sd_id': sdId},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Disposisi berhasil dibuka.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadTimeline();
      await _load();
      if (!mounted) return;
      setState(() {
        _bukaDisposisiLoading = false;
        _disposisiSudahDibuka = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal buka disposisi: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _bukaDisposisiLoading = false);
    }
  }

  /// Dialog input catatan (opsional) lalu POST kembalikan disposisi (endpoint kembalikan, status_aksi: 2).
  void _showKembalikanDisposisiDialog() {
    final smAlurId = _effectiveDisposisiSmAlurId;
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim()) ??
        '';
    if (smAlurId == null || smAlurId.isEmpty || smId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data disposisi tidak lengkap (sm_alur_id, sm_id).'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    final controller = TextEditingController();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Kembalikan Disposisi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catatan (opsional):',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Dikembalikan',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  textInputAction: TextInputAction.done,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _kembalikanDisposisi(controller.text.trim());
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: const Text('Kembalikan Disposisi'),
            ),
          ],
        );
      },
    );
  }

  /// POST /api/surat-masuk/disposisi/kembalikan — status_aksi: 2.
  Future<void> _kembalikanDisposisi(String keteranganAksi) async {
    final smAlurId = _effectiveDisposisiSmAlurId ?? '';
    final smId = (widget.smIdForTimeline?.trim().isNotEmpty == true
            ? widget.smIdForTimeline!.trim()
            : _detail?.smId.trim()) ??
        '';
    if (smAlurId.isEmpty || smId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data disposisi tidak lengkap.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _kembalikanDisposisiLoading = true);
    try {
      await ApiService.postNusareka(
        ApiConstants.nusarekaSuratMasukDisposisiKembalikanEndpoint,
        {
          'sm_alur_id': smAlurId,
          'sm_id': smId,
          'status_aksi': 2,
          'keterangan_aksi': keteranganAksi.isEmpty ? 'Dikembalikan' : keteranganAksi,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Disposisi berhasil dikembalikan.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      _loadTimeline();
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal kembalikan disposisi: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _kembalikanDisposisiLoading = false);
    }
  }

  /// Status surat = Selesai (nomor 7) → tampil Batal Selesai; selain itu → Tandai Selesai.
  bool get _isStatusSelesai {
    if (_detail == null) return false;
    final numor = _detail!.statusSuratNomor?.trim() ?? '';
    if (numor == '7') return true;
    final ket = (_detail!.statusSuratKeterangan ?? _detail!.status ?? '').toLowerCase();
    return ket.contains('selesai');
  }

  /// Buka modal Disposisikan Surat (Kepada, Isi Disposisi, Tanggal, Catatan). sm_alur_id dari timeline atau disposisi list.
  /// Untuk timeline: pakai baris yang status_aksi '1' (Mendisposisikan) atau keterangan berisi "disposisi"; fallback baris terakhir.
  void _openDisposisikanModal() {
    String? smAlurId = _effectiveDisposisiSmAlurId;
    if (smAlurId == null || smAlurId.isEmpty) {
      if (_timeline.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Timeline belum tersedia. Silakan tarik untuk refresh lalu coba lagi.'),
            backgroundColor: AppColors.warning,
          ),
        );
        _loadTimeline();
        return;
      }
      // Pakai baris timeline untuk langkah "proses disposisi" (status_aksi 1) jika ada; else baris terakhir
      final disposisiStep = _timeline.where((e) {
        final ket = (e.smAlurKeterangan).toLowerCase();
        return e.statusAksi == '1' || ket.contains('disposisi');
      }).toList();
      final item = disposisiStep.isNotEmpty ? disposisiStep.last : _timeline.last;
      smAlurId = item.smAlurId.trim();
      if (smAlurId.isEmpty) {
        smAlurId = _timeline.last.smAlurId.trim();
      }
    }
    final smId = (_detail?.smId ?? widget.smIdOrKodeUnik).trim();
    if (smAlurId.isEmpty || smId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data surat tidak lengkap (sm_alur_id/sm_id).'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    showDisposisikanModal(context, smAlurId: smAlurId, smId: smId)
        .then((success) {
      if (success == true && mounted) {
        _load();
        _loadTimeline();
      }
    });
  }

  /// Dari Surat Masuk: 2 tombol — Batal Selesai (jika sudah selesai) / Tandai Selesai (jika belum), Disposisikan
  Widget _buildSuratMasukActionButtons() {
    final isSelesai = _isStatusSelesai;
    return Row(
      children: [
        Expanded(
          child: isSelesai
              ? FilledButton.icon(
                  onPressed: _batalSelesaiLoading ? null : _showBatalSelesaiDialog,
                  icon: _batalSelesaiLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.cancel_outlined, size: 20),
                  label: Text(
                    _batalSelesaiLoading ? 'Memproses...' : 'Batal Selesai',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                )
              : FilledButton.icon(
                  onPressed: _tandaiSelesaiLoading ? null : _showTandaiSelesaiDialog,
                  icon: _tandaiSelesaiLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded, size: 20),
                  label: Text(
                    _tandaiSelesaiLoading ? 'Memproses...' : 'Tandai Selesai',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gradientBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _openDisposisikanModal,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text(
              'Disposisikan',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.navyBlue,
              side: const BorderSide(color: AppColors.navyBlue),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Dari menu Disposisi: bila status_aksi 2 (Kembalikan) → hanya wording; 3 (Tutup) → Buka Disposisi; else → Kembalikan, Tutup, Disposisikan.
  static const _disposisiBtnPadding = EdgeInsets.symmetric(vertical: 10, horizontal: 6);
  static const _disposisiBtnMinHeight = 56.0;
  static const _disposisiBtnStyle = TextStyle(fontWeight: FontWeight.w600, fontSize: 11);

  /// User bersangkutan sudah mengembalikan disposisi ini (status_aksi 2) → tidak tampil tombol aksi.
  bool get _isDisposisiDikembalikanOlehUser => _effectiveDisposisiStatusAksi?.trim() == '2';
  bool get _isDisposisiTutup => !_disposisiSudahDibuka && _effectiveDisposisiStatusAksi?.trim() == '3';

  Widget _buildDisposisiActionButtons() {
    if (_isDisposisiDikembalikanOlehUser) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: Text(
            'Anda sudah mengembalikan disposisi ini',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    if (_isDisposisiTutup) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: _disposisiBtnMinHeight,
              child: FilledButton.icon(
                onPressed: _bukaDisposisiLoading ? null : _bukaDisposisi,
                icon: _bukaDisposisiLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(
                  _bukaDisposisiLoading ? 'Memproses...' : 'Buka Disposisi',
                  style: _disposisiBtnStyle,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.white,
                  padding: _disposisiBtnPadding,
                  minimumSize: const Size(0, _disposisiBtnMinHeight),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          flex: 1,
          child: SizedBox(
            height: _disposisiBtnMinHeight,
            child: OutlinedButton.icon(
              onPressed: _kembalikanDisposisiLoading ? null : _showKembalikanDisposisiDialog,
              icon: _kembalikanDisposisiLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.error),
                    )
                  : const Icon(Icons.undo_rounded, size: 18),
              label: Text(
                _kembalikanDisposisiLoading ? 'Memproses...' : 'Kembalikan Disposisi',
                style: _disposisiBtnStyle,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                padding: _disposisiBtnPadding,
                minimumSize: const Size(0, _disposisiBtnMinHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 1,
          child: SizedBox(
            height: _disposisiBtnMinHeight,
            child: FilledButton.icon(
              onPressed: _tutupDisposisiLoading ? null : _showTutupDisposisiDialog,
              icon: _tutupDisposisiLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_circle_rounded, size: 18),
              label: Text(
                _tutupDisposisiLoading ? 'Memproses...' : 'Tutup Disposisi',
                style: _disposisiBtnStyle,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                padding: _disposisiBtnPadding,
                minimumSize: const Size(0, _disposisiBtnMinHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 1,
          child: SizedBox(
            height: _disposisiBtnMinHeight,
            child: FilledButton.icon(
              onPressed: _openDisposisikanModal,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text(
                'Disposisikan',
                style: _disposisiBtnStyle,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gradientBlue,
                foregroundColor: Colors.white,
                padding: _disposisiBtnPadding,
                minimumSize: const Size(0, _disposisiBtnMinHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _downloadSuratOfficeFile() async {
    final url = _suratFileUrl;
    if (url == null || url.trim().isEmpty) return;
    final noSurat = (_detail?.noSurat ?? 'surat').replaceAll(RegExp(r'[/\\]'), '_');
    final name = _getSuratFileName('SuratMasuk_$noSurat');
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
      final name = 'SuratMasuk_$noSurat.pdf';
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSizes.lg, AppSizes.sm, AppSizes.lg, AppSizes.lg),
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
        padding: const EdgeInsets.fromLTRB(AppSizes.lg, AppSizes.sm, AppSizes.lg, AppSizes.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeaderCard(),
            if ((_detail!.asal ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: AppSizes.md),
              _buildAsalCard(),
            ],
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
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSizes.sm, AppSizes.sm, AppSizes.sm, AppSizes.xl),
        children: [
          ...List.generate(_timeline.length, (index) {
            final item = _timeline[index];
            final isLast = index == _timeline.length - 1;
            final isFirst = index == 0;
            return _buildTimelineItem(item, isLast, isFirst, index);
          }),
        ],
      ),
    );
  }

  /// Format panjang seperti web: "Senin, 2 Februari 2026 Jam 11:45". Waktu dikonversi ke waktu Indonesia (lokal).
  String _formatTimelineDateLong(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return '';
    try {
      final date = DateTime.parse(dateStr);
      final local = date.isUtc ? date.toLocal() : date;
      const hari = [
        'Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu',
      ];
      const bulan = [
        'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
        'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
      ];
      final h = local.hour.toString().padLeft(2, '0');
      final m = local.minute.toString().padLeft(2, '0');
      return '${hari[local.weekday % 7]}, ${local.day} ${bulan[local.month - 1]} ${local.year} Jam $h:$m';
    } catch (_) {
      return dateStr;
    }
  }

  static const int _expandThreshold = 80;

  Widget _buildExpandableJustify(
    int index,
    String suffix,
    String text, {
    int maxLinesCollapsed = 2,
    double fontSize = 12,
    Color? textColor,
    FontWeight fontWeight = FontWeight.normal,
  }) {
    final key = 'tl_${index}_$suffix';
    final isExpanded = _expandedTimelineSections.contains(key);
    final isLong = text.length > _expandThreshold;
    final effectiveMaxLines = isLong && !isExpanded ? maxLinesCollapsed : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: AppTextStyles.bodySmall.copyWith(
            color: textColor ?? AppColors.textPrimary,
            fontSize: fontSize,
            height: 1.4,
            fontWeight: fontWeight,
          ),
          textAlign: TextAlign.justify,
          maxLines: effectiveMaxLines,
          overflow: effectiveMaxLines != null ? TextOverflow.ellipsis : null,
          softWrap: true,
        ),
        if (isLong)
          GestureDetector(
            onTap: () => setState(() {
              if (isExpanded) {
                _expandedTimelineSections.remove(key);
              } else {
                _expandedTimelineSections.add(key);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                isExpanded ? 'Tampilkan lebih sedikit' : 'Baca selengkapnya',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.gradientBlue,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTimelineItem(SuratMasukTimelineItem item, bool isLast, bool isFirst, int index) {
    final statusColor = _getTimelineStatusColor(item.statusColor);
    final hasAction = item.statusAksi == '1' ||
        (item.waktuAksi != null && item.waktuAksi!.trim().isNotEmpty);
    // Diterima: pakai dari API jika ada; untuk baris pertama (Surat Masuk) jika sudah Dibaca anggap Diterima juga (sama seperti web, waktu sama)
    final hasDiterima = item.statusDiterima == '1' ||
        (index > 0 && (item.waktuDiterima != null || item.createdAt.isNotEmpty)) ||
        (index == 0 && item.statusDibaca == '1');
    final waktuDiterimaDisplay = item.waktuDiterima?.trim().isNotEmpty == true
        ? item.waktuDiterima
        : (index > 0 && item.createdAt.isNotEmpty
            ? item.createdAt
            : (index == 0 && item.statusDibaca == '1' && item.waktuDibaca != null && item.waktuDibaca!.trim().isNotEmpty
                ? item.waktuDibaca
                : null));
    final hasDibaca = item.statusDibaca == '1';
    final dariDate = item.createdAt.isNotEmpty
        ? _formatTimelineDateLong(item.createdAt)
        : '';
    final dariLabel = isFirst
        ? (_detail?.asal?.trim().isNotEmpty == true ? _detail!.asal! : null)
        : (item.namaPendispo?.trim().isNotEmpty == true
            ? '${item.namaPendispo}${item.jabatanPendispo?.trim().isNotEmpty == true ? '\n${item.jabatanPendispo}' : ''}'
            : null);
    final isDisposisi = item.smAlurKeterangan.toLowerCase().contains('disposisi');

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: isLast ? 0 : AppSizes.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.15),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Badge di kiri atas setiap card (diperkecil)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDisposisi
                        ? AppColors.warning.withValues(alpha: 0.18)
                        : AppColors.info.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.smAlurKeterangan,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: isDisposisi ? AppColors.warning : AppColors.info,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Baris Dari [card] → Kepada [card] — keduanya diperkecil & rapi
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.textSecondary.withValues(alpha: 0.1),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (dariDate.isNotEmpty)
                          Text(
                            dariDate,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              height: 1.4,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            softWrap: true,
                          ),
                        if (dariLabel != null && dariLabel.trim().isNotEmpty) ...[
                          if (dariDate.isNotEmpty) const SizedBox(height: 6),
                          _buildExpandableJustify(
                            index,
                            'left',
                            dariLabel,
                            maxLinesCollapsed: 2,
                            fontSize: 11,
                            textColor: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.08),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.person_outline_rounded,
                          size: 16,
                          color: AppColors.navyBlue,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildExpandableJustify(
                                index,
                                'right_nama',
                                item.nama,
                                maxLinesCollapsed: 2,
                                fontSize: 11,
                                textColor: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                              const SizedBox(height: 4),
                              _buildExpandableJustify(
                                index,
                                'right_jabatan',
                                item.jabatanSingkat.isNotEmpty
                                    ? item.jabatanSingkat
                                    : item.jabatan,
                                maxLinesCollapsed: 2,
                                fontSize: 10,
                                textColor: AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Status disposisi: card Diterima / Dibaca / Aksi diperbesar (full width seperti biasa)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: _buildStatusChip(
                    'Diterima',
                    hasDiterima,
                    waktuDiterimaDisplay,
                    useLongDate: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildStatusChip(
                    'Dibaca',
                    hasDibaca,
                    item.waktuDibaca,
                    useLongDate: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildStatusChip(
                    'Aksi',
                    hasAction,
                    item.waktuAksi,
                    activeLabel: hasAction && item.statusAksiDesc2.isNotEmpty
                        ? item.statusAksiDesc2
                        : null,
                    useLongDate: true, // Aksi tampil tanggal, bulan, jam, dan tahun
                  ),
                ),
              ],
            ),
          ),
          if (item.keteranganAksi != null &&
              item.keteranganAksi!.trim().isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.backgroundLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.keteranganAksi!,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          height: 1.4,
                        ),
                        textAlign: TextAlign.justify,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (item.instruksiList.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.info.withValues(alpha: 0.1),
                    width: 1,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.list_alt_rounded,
                      size: 16,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Instruksi',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.info,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ...item.instruksiList.asMap().entries.map((entry) {
                            final fullText = entry.value.trim();
                            if (fullText.isEmpty) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: _buildExpandableJustify(
                                index,
                                'instruksi_${entry.key}',
                                fullText,
                                maxLinesCollapsed: 2,
                                fontSize: 11,
                                textColor: AppColors.textPrimary,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (item.sdCatatan != null &&
              item.sdCatatan!.trim().isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.note_rounded,
                      size: 16,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildExpandableJustify(
                        index,
                        'sd',
                        item.sdCatatan!,
                        maxLinesCollapsed: 3,
                        fontSize: 11,
                        textColor: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildStatusChip(
    String label,
    bool isActive,
    String? timestamp, {
    String? activeLabel,
    bool useLongDate = false,
    bool small = false,
  }) {
    final displayLabel = (isActive && activeLabel != null && activeLabel.isNotEmpty)
        ? activeLabel
        : label;
    final timeText = (isActive && timestamp != null && timestamp.isNotEmpty)
        ? (useLongDate ? _formatTimelineDateMedium(timestamp) : _formatTimelineDateShort(timestamp))
        : null;
    final padV = small ? 6.0 : 10.0;
    final padH = small ? 5.0 : 8.0;
    final iconSize = small ? 14.0 : 18.0;
    final fontSize = small ? 9.0 : (activeLabel != null && activeLabel.isNotEmpty ? 10.0 : 11.0);
    final timeFontSize = small ? 8.0 : 9.0;
    return Container(
      padding: EdgeInsets.symmetric(vertical: padV, horizontal: padH),
      decoration: BoxDecoration(
        color: isActive
            ? (label == 'Dibaca'
                ? AppColors.info.withValues(alpha: 0.12)
                : AppColors.success.withValues(alpha: 0.12))
            : AppColors.textSecondary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(small ? 8 : 10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isActive
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: iconSize,
            color: isActive
                ? (label == 'Dibaca' ? AppColors.info : AppColors.success)
                : AppColors.error.withValues(alpha: 0.8),
          ),
          SizedBox(height: small ? 3 : 6),
          Text(
            displayLabel,
            style: AppTextStyles.bodySmall.copyWith(
              color: isActive
                  ? (label == 'Dibaca' ? AppColors.info : AppColors.success)
                  : AppColors.textSecondary,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              fontSize: fontSize,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            softWrap: true,
          ),
          if (timeText != null && timeText.isNotEmpty) ...[
            SizedBox(height: small ? 2 : 4),
            Text(
              timeText,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
                fontSize: timeFontSize,
                height: 1.25,
              ),
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              softWrap: true,
            ),
          ],
        ],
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

  /// Format tanggal singkat untuk timeline (tanggal, bulan, tahun, jam). Waktu dikonversi ke waktu Indonesia (lokal).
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

  /// Format sedang untuk chip: "9 Apr 2025, 10:53". Waktu dikonversi ke waktu Indonesia (lokal).
  String _formatTimelineDateMedium(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return '';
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

  Widget _buildHeaderCard() {
    final d = _detail!;
    final noSurat = (d.noSurat ?? '').trim().isEmpty ? '—' : d.noSurat!;
    final statusLabel = d.statusSuratKeterangan ?? d.status ?? '';
    final statusColor = _statusColor(d.status);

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
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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

  Widget _buildAsalCard() {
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
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.backgroundLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.business_center_rounded,
              size: 18,
              color: AppColors.gradientBlue,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Asal Surat',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _detail!.asal ?? '—',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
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
            onTap: () => setState(() => _kepadaExpanded = !_kepadaExpanded),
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
                      'Disposisi / Tujuan',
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
    final isOffice = _isOfficeFile(_suratFile?.fileDst);
    final currentFile = _suratFile;
    // Tentukan label tab saat ini: "Surat" untuk file utama, sisanya pakai keterangan.
    String currentLabel = 'Surat';
    if (currentFile != null) {
      final ket = (currentFile.keterangan).trim();
      final flag = (currentFile.flag ?? '').toLowerCase();
      final isSuratLike =
          flag == 'surat' || ket.toLowerCase() == 'surat' || ket.toLowerCase().contains('surat');
      if (!isSuratLike) {
        currentLabel = ket.isNotEmpty ? ket : 'Lampiran';
      }
    }
    if (isOffice && _suratFileUrl != null) {
      final embedUrl =
          '$_officeEmbedBase?src=${Uri.encodeComponent(_suratFileUrl!)}';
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
                Icon(Icons.description_rounded,
                    size: 18, color: AppColors.gradientBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildFileTabsHeader(currentLabel),
                ),
                IconButton(
                  onPressed: _downloadSuratOfficeFile,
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
                  child: _buildFileTabsHeader(currentLabel),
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

  /// Header tab kecil untuk memilih file surat/lampiran di dalam tab "File Surat".
  /// Menggunakan [_fileTabs] sebagai sumber data, dengan label:
  /// - "Surat" untuk file utama
  /// - "Lampiran 1/2/3" jika keterangan kosong/generik
  /// - `keterangan` langsung jika diisi di API.
  Widget _buildFileTabsHeader(String currentLabel) {
    if (_fileTabs.isEmpty) {
      return Text(
        currentLabel,
        style: AppTextStyles.bodyMedium.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      );
    }

    List<Widget> chips = [];
    for (var i = 0; i < _fileTabs.length; i++) {
      final f = _fileTabs[i];
      final isSelected = i == _currentFileTabIndex;
      final flag = (f.flag ?? '').toLowerCase();
      final ket = f.keterangan.trim();
      String label;
      if (i == 0 &&
          (flag == 'surat' ||
              ket.toLowerCase() == 'surat' ||
              ket.toLowerCase().contains('surat'))) {
        label = 'Surat';
      } else {
        if (ket.isEmpty ||
            ket.toLowerCase() == 'lampiran' ||
            ket.toLowerCase().contains('lampiran')) {
          label = 'Lampiran ${i}';
        } else {
          label = ket;
        }
      }
      chips.add(
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            onTap: () {
              if (!isSelected) {
                _selectFileTab(i);
              }
            },
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.gradientBlue.withValues(alpha: 0.12)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSelected
                      ? AppColors.gradientBlue
                      : Colors.grey.shade300,
                  width: 1,
                ),
              ),
              child: Text(
                label,
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight:
                      isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected
                      ? AppColors.gradientBlue
                      : AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: chips,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
          widget.fromDisposisiList ? 'Detail Surat Disposisi' : 'Detail Surat Masuk',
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
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    AppSizes.lg, AppSizes.sm, AppSizes.lg, AppSizes.sm),
                                child: widget.fromDisposisiList
                                    ? _buildDisposisiActionButtons()
                                    : _buildSuratMasukActionButtons(),
                              ),
                              Container(
                                margin: const EdgeInsets.fromLTRB(
                                    AppSizes.lg, 0, AppSizes.lg, 0),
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
                                  isScrollable: false,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 4),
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
                                  unselectedLabelStyle:
                                      AppTextStyles.bodyMedium.copyWith(
                                    fontWeight: FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                  tabs: const [
                                    Tab(
                                      icon: Icon(Icons.picture_as_pdf_rounded, size: 18),
                                      text: 'File Surat',
                                      iconMargin: EdgeInsets.only(bottom: 4),
                                    ),
                                    Tab(
                                      icon: Icon(Icons.description_outlined, size: 18),
                                      text: 'Detail',
                                      iconMargin: EdgeInsets.only(bottom: 4),
                                    ),
                                    Tab(
                                      icon: Icon(Icons.timeline_rounded, size: 18),
                                      text: 'Timeline',
                                      iconMargin: EdgeInsets.only(bottom: 4),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSizes.md),
                              Expanded(
                                child: TabBarView(
                                  controller: _tabController!,
                                  physics: const NeverScrollableScrollPhysics(),
                                  children: [
                                    _KeepAliveTab(child: _buildFileSuratTab()),
                                    _KeepAliveTab(child: _buildDetailTab()),
                                    _KeepAliveTab(child: _buildTimelineTab()),
                                  ],
                                ),
                              ),
                            ],
                          ),
      ),
    );
  }
}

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
