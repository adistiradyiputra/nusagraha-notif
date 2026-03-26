import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pdfx/pdfx.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/services/api_service.dart';

/// Viewer PDF untuk Dokumen Perusahaan. Fetch dengan Bearer token eOffice
/// karena URL office.rpn.co.id membutuhkan autentikasi.
class DokumenPerusahaanPdfViewerScreen extends StatefulWidget {
  final String url;
  final String title;

  const DokumenPerusahaanPdfViewerScreen({
    super.key,
    required this.url,
    required this.title,
  });

  @override
  State<DokumenPerusahaanPdfViewerScreen> createState() =>
      _DokumenPerusahaanPdfViewerScreenState();
}

class _DokumenPerusahaanPdfViewerScreenState
    extends State<DokumenPerusahaanPdfViewerScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  PdfControllerPinch? _pdfController;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  Future<void> _loadPdf() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final uri = Uri.parse(widget.url);
      final headers = ApiService.getEofficeHeaders();
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 401 || response.statusCode == 403) {
        final retry = await http.get(uri);
        if (retry.statusCode != 200) {
          throw Exception('Gagal memuat PDF (${retry.statusCode})');
        }
        _setPdfFromBytes(retry.bodyBytes);
        return;
      }
      if (response.statusCode != 200) {
        throw Exception('Gagal memuat PDF (${response.statusCode})');
      }
      _setPdfFromBytes(response.bodyBytes);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _setPdfFromBytes(Uint8List bytes) {
    if (!mounted) return;
    _pdfController?.dispose();
    setState(() {
      _pdfController = PdfControllerPinch(
        document: PdfDocument.openData(bytes),
        initialPage: 1,
      );
      _isLoading = false;
    });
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
          widget.title,
          style: AppTextStyles.bodyLarge.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        centerTitle: true,
        actions: [
          if (_pdfController != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: () => _loadPdf(),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.gradientBlue,
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            Text(
              'Memuat PDF...',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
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
                _errorMessage!,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.lg),
              FilledButton.icon(
                onPressed: () => _loadPdf(),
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

    if (_pdfController == null) {
      return const Center(child: SizedBox());
    }

    return PdfViewPinch(
      controller: _pdfController!,
    );
  }
}
