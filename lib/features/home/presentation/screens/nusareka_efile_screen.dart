import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import 'dokumen_perusahaan_screen.dart';
import 'dokumen_perusahaan_pdf_viewer_screen.dart';

/// eFile - My Files. API: GET /api/filing/my-files.
/// Tombol "Shared with Me" mengarah ke Dokumen Perusahaan.
class NusarekaEfileScreen extends StatefulWidget {
  const NusarekaEfileScreen({super.key});

  @override
  State<NusarekaEfileScreen> createState() => _NusarekaEfileScreenState();
}

class _NusarekaEfileScreenState extends State<NusarekaEfileScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = true;
  String? _errorMessage;
  List<_MyFileItem> _folders = [];
  List<_MyFileItem> _files = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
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
        ApiConstants.nusarekaFilingMyFilesEndpoint,
      );
      if (!mounted) return;
      final parsed = _parseResponse(response);
      setState(() {
        _isLoading = false;
        _folders = parsed['folders']!;
        _files = parsed['files']!;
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

  Map<String, dynamic> _parseResponse(Map<String, dynamic> response) {
    final result = response['result'];
    if (result == null || result is! Map) {
      return {'folders': <_MyFileItem>[], 'files': <_MyFileItem>[]};
    }
    final foldersRaw = result['folders'];
    final filesRaw = result['files'];
    List<_MyFileItem> folders = [];
    List<_MyFileItem> files = [];
    if (foldersRaw is List) {
      for (final e in foldersRaw) {
        if (e is Map<String, dynamic>) {
          folders.add(_MyFileItem.fromJson(e, isFolder: true));
        }
      }
    }
    if (filesRaw is List) {
      for (final e in filesRaw) {
        if (e is Map<String, dynamic>) {
          files.add(_MyFileItem.fromJson(e, isFolder: false));
        }
      }
    }
    return {'folders': folders, 'files': files};
  }

  List<_MyFileItem> get _filteredFolders {
    if (_searchQuery.trim().isEmpty) return _folders;
    final q = _searchQuery.trim().toLowerCase();
    return _folders.where((e) => (e.name ?? '').toLowerCase().contains(q)).toList();
  }

  List<_MyFileItem> get _filteredFiles {
    if (_searchQuery.trim().isEmpty) return _files;
    final q = _searchQuery.trim().toLowerCase();
    return _files.where((e) => (e.name ?? '').toLowerCase().contains(q)).toList();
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
        title: Text(
          'eFile',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.2,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: () => _load(isRefresh: true),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Search bar + Shared with Me
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(AppSizes.md),
            child: Row(
              children: [
                Expanded(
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
                      fillColor: AppColors.surface,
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
                const SizedBox(width: AppSizes.sm),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const DokumenPerusahaanScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.folder_shared_rounded, size: 18),
                  label: const Text('Shared with Me'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.gradientBlue,
                    side: BorderSide(color: AppColors.gradientBlue),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.md,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading && _folders.isEmpty && _files.isEmpty
                ? Center(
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
                          'Memuat...',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : _errorMessage != null && _folders.isEmpty && _files.isEmpty
                    ? _buildErrorState()
                    : _buildMyFilesContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 56,
              color: AppColors.error.withValues(alpha: 0.8),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              _errorMessage ?? 'Gagal memuat',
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

  void _openFile(_MyFileItem item) {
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
          title: item.name ?? 'File',
        ),
      ),
    );
  }

  Widget _buildMyFilesContent() {
    final hasContent = _filteredFolders.isNotEmpty || _filteredFiles.isNotEmpty;
    if (!hasContent) {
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
                Icons.folder_rounded,
                size: 64,
                color: AppColors.textSecondary.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              'Tidak ditemukan Folders/Files',
              style: AppTextStyles.h4.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Coba kata kunci lain'
                  : 'Folder dan file My Files akan muncul di sini',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            FilledButton.icon(
              onPressed: () => _load(isRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('Refresh'),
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
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(isRefresh: true),
      color: AppColors.gradientBlue,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSizes.md),
        children: [
          if (_filteredFolders.isNotEmpty) ...[
            Text(
              'Folders (${_filteredFolders.length})',
              style: AppTextStyles.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSizes.sm),
            ..._filteredFolders.map((item) => _buildListItem(item, isFolder: true)),
            const SizedBox(height: AppSizes.md),
          ],
          if (_filteredFiles.isNotEmpty) ...[
            Text(
              'Files (${_filteredFiles.length})',
              style: AppTextStyles.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSizes.sm),
            ..._filteredFiles.map((item) => _buildListItem(item, isFolder: false)),
          ],
        ],
      ),
    );
  }

  Widget _buildListItem(_MyFileItem item, {required bool isFolder}) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSizes.sm),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        side: BorderSide(color: AppColors.borderLight),
      ),
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            isFolder ? Icons.folder_rounded : Icons.picture_as_pdf_rounded,
            color: AppColors.primaryBlue,
            size: 24,
          ),
        ),
        title: Text(
          item.name ?? 'Unnamed',
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        subtitle: item.size != null && item.size!.isNotEmpty
            ? Text(
                item.size!,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              )
            : null,
        trailing: isFolder
            ? const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary)
            : null,
        onTap: () {
          if (isFolder) {
            // TODO: Navigasi ke isi folder (perlu API folder detail)
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Detail folder akan tersedia'),
                behavior: SnackBarBehavior.fixed,
              ),
            );
          } else {
            _openFile(item);
          }
        },
      ),
    );
  }
}

class _MyFileItem {
  final String? id;
  final String? name;
  final String? path;
  final String? size;
  final String? viewUrl;
  final String? downloadUrl;
  final String? lastUpdate;

  _MyFileItem({
    this.id,
    this.name,
    this.path,
    this.size,
    this.viewUrl,
    this.downloadUrl,
    this.lastUpdate,
  });

  static _MyFileItem fromJson(Map<String, dynamic> json, {required bool isFolder}) {
    String? sizeStr;
    final fs = json['filesize'] ?? json['file_size'] ?? json['size'];
    if (fs != null) {
      if (fs is int) {
        if (fs >= 1024 * 1024) {
          sizeStr = '${(fs / (1024 * 1024)).toStringAsFixed(2)} MB';
        } else if (fs >= 1024) {
          sizeStr = '${(fs / 1024).toStringAsFixed(2)} KB';
        } else {
          sizeStr = '$fs B';
        }
      } else {
        sizeStr = fs.toString();
      }
    }
    return _MyFileItem(
      id: json['id']?.toString(),
      name: json['name']?.toString() ?? json['fname']?.toString() ?? 'Unnamed',
      path: json['path']?.toString(),
      size: sizeStr,
      viewUrl: json['view_url']?.toString(),
      downloadUrl: json['download_url']?.toString(),
      lastUpdate: json['last_update']?.toString(),
    );
  }
}
