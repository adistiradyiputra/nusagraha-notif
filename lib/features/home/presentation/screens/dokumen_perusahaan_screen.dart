import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:lottie/lottie.dart';
import 'package:open_file/open_file.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import 'dokumen_perusahaan_pdf_viewer_screen.dart';
import 'surat_download_io.dart' if (dart.library.html) 'surat_download_stub.dart' as surat_download;

/// Dokumen Perusahaan - Share Files (mirip web eOffice).
/// Menampilkan dokumen yang dibagikan kepada user.
class DokumenPerusahaanScreen extends StatefulWidget {
  const DokumenPerusahaanScreen({super.key});

  @override
  State<DokumenPerusahaanScreen> createState() => _DokumenPerusahaanScreenState();
}

class _DokumenPerusahaanScreenState extends State<DokumenPerusahaanScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _isLoading = true;
  String? _errorMessage;
  List<SharedFileItem> _items = [];
  String _searchQuery = '';
  String? _downloadingFileId;
  String? _downloadingFileName;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _initializeDownloadNotifications();
    _load();
  }

  Future<void> _initializeDownloadNotifications() async {
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _notifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onDownloadNotificationTapped,
      );
      const androidChannel = AndroidNotificationChannel(
        'surat_download_channel',
        'Unduhan Surat',
        description: 'Notifikasi saat dokumen berhasil diunduh',
        importance: Importance.high,
      );
      await _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(androidChannel);
    } catch (_) {}
  }

  void _onDownloadNotificationTapped(NotificationResponse response) {
    if (response.payload != null && response.payload!.isNotEmpty) {
      OpenFile.open(response.payload!);
    }
  }

  Future<void> _sendDownloadNotification(String fileName, String filePath) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'surat_download_channel',
        'Unduhan Surat',
        channelDescription: 'Notifikasi saat dokumen berhasil diunduh',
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
        'Dokumen berhasil diunduh',
        'Ketuk untuk membuka $fileName',
        details,
        payload: filePath,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool isRefresh = false}) async {
    if (!isRefresh) setState(() => _isLoading = true);
    setState(() => _errorMessage = null);

    try {
      final response = await ApiService.getNusareka(
        ApiConstants.nusarekaFilingSharedWithMeEndpoint,
      );
      if (!mounted) return;
      final parsed = _parseResponse(response);
      setState(() {
        _isLoading = false;
        _items = parsed;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  List<SharedFileItem> _parseResponse(Map<String, dynamic> response) {
    final result = response['result'];
    if (result == null || result is! Map) return [];
    final data = result['data'];
    if (data == null || data is! List) return [];
    return data.whereType<Map<String, dynamic>>().map((json) {
      final filesize = json['filesize']?.toString() ?? '0';
      final sizeBytes = int.tryParse(filesize) ?? 0;
      String sizeStr = '$filesize B';
      if (sizeBytes >= 1024 * 1024) {
        sizeStr = '${(sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
      } else if (sizeBytes >= 1024) {
        sizeStr = '${(sizeBytes / 1024).toStringAsFixed(2)} KB';
      }
      return SharedFileItem(
        id: json['id']?.toString() ?? json['file_dst']?.toString() ?? '',
        name: json['fname']?.toString() ?? json['name']?.toString() ?? 'Unnamed',
        lastUpdate: json['last_update']?.toString() ?? '',
        sharedBy: json['nama_owner']?.toString() ?? json['owner']?.toString() ?? '',
        size: sizeStr,
        fileType: json['tipe']?.toString() ?? 'file',
        viewUrl: json['view_url']?.toString(),
        downloadUrl: json['download_url']?.toString(),
      );
    }).toList();
  }

  List<SharedFileItem> get _filteredItems {
    if (_searchQuery.trim().isEmpty) return _items;
    final q = _searchQuery.trim().toLowerCase();
    return _items
        .where((e) =>
            e.name.toLowerCase().contains(q) ||
            (e.sharedBy.toLowerCase().contains(q)))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navyBlue,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Dokumen Perusahaan',
              style: AppTextStyles.h3.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
            if (!_isLoading && _items.isNotEmpty)
              Text(
                'Shared with Me (${_filteredItems.length} ${_filteredItems.length == 1 ? 'Item' : 'Items'})',
                style: AppTextStyles.bodySmall.copyWith(
                  color: Colors.white70,
                  fontSize: 11,
                ),
              ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: () => _load(isRefresh: true),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Search bar
            Container(
              color: AppColors.navyBlue,
              padding: const EdgeInsets.fromLTRB(AppSizes.md, 0, AppSizes.md, AppSizes.md),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Cari file/folder...',
                  hintStyle: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSizes.md,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  _buildBody(),
                  if (_downloadingFileId != null) _buildDownloadingBanner(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadingBanner() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Material(
        elevation: 8,
        color: AppColors.primaryBlue.withValues(alpha: 0.95),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSizes.lg,
              vertical: AppSizes.sm,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: Lottie.asset(
                    'assets/lottie/icon-loading.json',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: AppSizes.md),
                Expanded(
                  child: Text(
                    'Mengunduh ${_downloadingFileName ?? "file"}...',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 80,
              height: 80,
              child: Lottie.asset(
                'assets/lottie/icon-loading.json',
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              'Memuat dokumen...',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 56, color: AppColors.error.withValues(alpha: 0.8)),
              const SizedBox(height: AppSizes.lg),
              Text(
                _errorMessage!,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.lg),
              FilledButton.icon(
                onPressed: () => _load(isRefresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 20),
                label: const Text('Coba Lagi'),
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
              ),
            ],
          ),
        ),
      );
    }

    if (_filteredItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSizes.xl),
              decoration: BoxDecoration(
                color: AppColors.textSecondary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.folder_off_rounded,
                size: 64,
                color: AppColors.textSecondary.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              'Tidak ada dokumen ditemukan',
              style: AppTextStyles.h4.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Coba kata kunci lain'
                  : 'Dokumen yang dibagikan akan muncul di sini',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(isRefresh: true),
      color: AppColors.gradientBlue,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSizes.md),
        itemCount: _filteredItems.length,
        itemBuilder: (context, index) {
          final item = _filteredItems[index];
          final canDownload = (item.downloadUrl != null && item.downloadUrl!.isNotEmpty) ||
              (item.viewUrl != null && item.viewUrl!.isNotEmpty);
          final isDownloading = _downloadingFileId == item.id;
          return _SharedFileCard(
            item: item,
            isDownloading: isDownloading,
            onTap: () => _openFile(context, item),
            onLihatPdf: () => _openFile(context, item),
            onUnduh: canDownload && !isDownloading ? () => _downloadFile(context, item) : null,
          );
        },
      ),
    );
  }

  Future<void> _downloadFile(BuildContext context, SharedFileItem item) async {
    final url = item.downloadUrl ?? item.viewUrl;
    if (url == null || url.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('URL tidak tersedia'), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    final baseName = item.name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    final name = baseName.endsWith('.pdf') ? baseName : '$baseName.pdf';
    if (mounted) setState(() {
      _downloadingFileId = item.id;
      _downloadingFileName = item.name;
    });
    try {
      final uri = Uri.parse(url);
      final headers = ApiService.getEofficeHeaders();
      final response = await http.get(uri, headers: headers);
      if (!context.mounted) return;
      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        final path = await surat_download.saveSuratPdfToAppDir(bytes, name);
        if (!context.mounted) return;
        if (path != null && path.isNotEmpty) {
          await _sendDownloadNotification(name, path);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('File berhasil diunduh. Ketuk notifikasi untuk membuka.'),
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
            content: Text('Gagal mengunduh (${response.statusCode})'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengunduh: ${e.toString().replaceFirst('Exception: ', '')}'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() {
        _downloadingFileId = null;
        _downloadingFileName = null;
      });
    }
  }

  void _openFile(BuildContext context, SharedFileItem item) {
    final url = item.viewUrl ?? item.downloadUrl;
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('URL file tidak tersedia'),
          behavior: SnackBarBehavior.fixed,
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DokumenPerusahaanPdfViewerScreen(
          url: url,
          title: item.name,
        ),
      ),
    );
  }

}

class SharedFileItem {
  final String id;
  final String name;
  final String lastUpdate;
  final String sharedBy;
  final String size;
  final String fileType;
  final String? viewUrl;
  final String? downloadUrl;

  SharedFileItem({
    required this.id,
    required this.name,
    required this.lastUpdate,
    required this.sharedBy,
    required this.size,
    this.fileType = 'file',
    this.viewUrl,
    this.downloadUrl,
  });
}

class _SharedFileCard extends StatelessWidget {
  final SharedFileItem item;
  final bool isDownloading;
  final VoidCallback onTap;
  final VoidCallback onLihatPdf;
  final VoidCallback? onUnduh;

  const _SharedFileCard({
    required this.item,
    this.isDownloading = false,
    required this.onTap,
    required this.onLihatPdf,
    this.onUnduh,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSizes.sm),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        side: BorderSide(color: AppColors.borderLight),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  item.fileType == 'folder'
                      ? Icons.folder_rounded
                      : (item.viewUrl != null || item.downloadUrl != null)
                          ? Icons.picture_as_pdf_rounded
                          : Icons.description_rounded,
                  color: AppColors.primaryBlue,
                  size: 28,
                ),
              ),
              const SizedBox(width: AppSizes.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: AppTextStyles.bodyLarge.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Last update ${item.lastUpdate}',
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      'Shared By ${item.sharedBy}',
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    item.size,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  PopupMenuButton<String>(
                    enabled: !isDownloading,
                    icon: isDownloading
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryBlue,
                            ),
                          )
                        : Icon(
                            Icons.more_vert_rounded,
                            color: AppColors.textSecondary,
                            size: 22,
                          ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                    offset: const Offset(0, 24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    itemBuilder: (context) => [
                      const PopupMenuItem<String>(
                        value: 'lihat',
                        child: Row(
                          children: [
                            Icon(Icons.picture_as_pdf_rounded, size: 20),
                            SizedBox(width: 12),
                            Text('Lihat PDF'),
                          ],
                        ),
                      ),
                      if (onUnduh != null)
                        const PopupMenuItem<String>(
                          value: 'unduh',
                          child: Row(
                            children: [
                              Icon(Icons.download_rounded, size: 20),
                              SizedBox(width: 12),
                              Text('Unduh'),
                            ],
                          ),
                        ),
                    ],
                    onSelected: (value) {
                      if (value == 'lihat') onLihatPdf();
                      if (value == 'unduh') onUnduh?.call();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
