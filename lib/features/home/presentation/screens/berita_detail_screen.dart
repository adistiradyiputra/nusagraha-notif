import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/services/api_service.dart';
import '../models/berita_model.dart';

/// Layar detail berita: data dari API GET /api/berita/{id_berita}, lalu hero image, judul, penulis, tanggal, isi (HTML di WebView).
class BeritaDetailScreen extends StatefulWidget {
  final BeritaItem item;

  const BeritaDetailScreen({super.key, required this.item});

  @override
  State<BeritaDetailScreen> createState() => _BeritaDetailScreenState();
}

class _BeritaDetailScreenState extends State<BeritaDetailScreen> {
  WebViewController? _webController;
  bool _webLoading = true;
  BeritaItem? _detail;
  bool _loadingDetail = true;
  String? _errorDetail;
  double _contentHeight = 400;
  String _loadedBeritaId = '';

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void didUpdateWidget(covariant BeritaDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.idBerita != widget.item.idBerita) {
      setState(() {
        _detail = null;
        _loadingDetail = true;
        _errorDetail = null;
        _webLoading = true;
        _contentHeight = 400;
        _loadedBeritaId = '';
        _webController = null;
      });
      _loadDetail();
    }
  }

  WebViewController _createWebViewController() {
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'BeritaContentHeight',
        onMessageReceived: (JavaScriptMessage msg) {
          final h = double.tryParse(msg.message);
          if (h != null && h > 0 && mounted) {
            setState(() => _contentHeight = h.clamp(200.0, 20000.0));
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _webLoading = false);
          },
        ),
      );
    if (!kIsWeb && Platform.isAndroid) {
      (c.platform as AndroidWebViewController?)
          ?.setMediaPlaybackRequiresUserGesture(false);
    }
    return c;
  }

  Future<void> _loadDetail() async {
    final id = widget.item.idBerita.trim();
    String isiBerita = widget.item.isiBerita;
    BeritaItem? detailItem;

    if (id.isNotEmpty) {
      try {
        final endpoint = '${ApiConstants.nusarekaBeritaEndpoint}/$id';
        final response = await ApiService.getNusareka(endpoint);
        final result = response['result'];
        if (result is Map<String, dynamic>) {
          detailItem = BeritaItem.fromJson(result);
          isiBerita = detailItem.isiBerita;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _errorDetail = e.toString().replaceAll('Exception: ', '');
        });
      }
    }

    if (!mounted) return;
    _webController = _createWebViewController();
    final html = _wrapHtml(_sanitizeHtml(isiBerita));
    setState(() {
      if (detailItem != null) _detail = detailItem;
      _loadingDetail = false;
      _loadedBeritaId = id.isEmpty ? widget.item.idBerita : id;
    });
    // Load HTML setelah WebView terpasang di tree (native view siap), agar isi tampil di berita kedua dst
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _webController == null) return;
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted || _webController == null) return;
      _webController!.loadHtmlString(html, baseUrl: 'https://office.rpn.co.id/');
    });
  }

  /// Hapus tag VML/Office yang tidak didukung WebView agar isi tetap terbaca.
  String _sanitizeHtml(String html) {
    if (html.isEmpty) return html;
    String s = html;
    while (s.contains(RegExp(r'<v:\w+[^>]*>[\s\S]*?</v:\w+>', caseSensitive: false))) {
      s = s.replaceAll(RegExp(r'<v:\w+[^>]*>[\s\S]*?</v:\w+>', caseSensitive: false), '');
    }
    s = s.replaceAll(RegExp(r'<v:\w+[^/]*/>', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'<o:p>[\s\S]*?</o:p>', caseSensitive: false), '');
    return s;
  }

  String _wrapHtml(String body) {
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=yes">
  <style>
    * { box-sizing: border-box; }
    html { -webkit-text-size-adjust: 100%; }
    html, body { overflow: hidden !important; height: auto !important; margin: 0; padding: 0; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", sans-serif;
      font-size: 16px;
      line-height: 1.65;
      color: #1a1a1a;
      padding: 20px 18px 24px;
      word-wrap: break-word;
      overflow-wrap: break-word;
      word-break: break-word;
      text-align: left;
    }
    p { margin: 0 0 14px 0; text-align: left; }
    p:last-child { margin-bottom: 0; }
    strong, b { font-weight: 700; }
    em, i { font-style: italic; }
    h1, h2, h3, h4 { margin: 16px 0 8px; font-weight: 700; line-height: 1.35; text-align: left; }
    h1 { font-size: 1.35em; }
    h2 { font-size: 1.2em; }
    h3, h4 { font-size: 1.1em; }
    ul, ol { margin: 0 0 14px 0; padding-left: 24px; text-align: left; }
    li { margin-bottom: 4px; }
    div { margin: 0 0 14px 0; text-align: left; padding: 0; }
    span { text-align: left; }
    img { max-width: 100%; height: auto; display: block; }
    a { color: #1565c0; text-decoration: none; }
  </style>
</head>
<body>$body</body>
<script>
(function() {
  function sendHeight() {
    var h = Math.max(document.body.scrollHeight, document.documentElement.scrollHeight, 200);
    if (window.BeritaContentHeight) window.BeritaContentHeight.postMessage(String(Math.ceil(h)));
  }
  if (document.readyState === 'complete') sendHeight();
  else window.onload = sendHeight;
  setTimeout(sendHeight, 300);
  setTimeout(sendHeight, 1000);
})();
</script>
</html>''';
  }

  String _formatDateLong(String? tgl) {
    if (tgl == null || tgl.isEmpty) return '';
    final d = DateTime.tryParse(tgl);
    if (d == null) return tgl;
    const hari = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
    const bulan = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    return '${hari[d.weekday % 7]}, ${d.day} ${bulan[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final item = _detail ?? widget.item;
    if (_loadingDetail && _detail == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildAppBar(widget.item),
            const Expanded(
              child: Center(
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.gradientBlue,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAppBar(item),
            if (_errorDetail != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: AppColors.warning.withValues(alpha: 0.12),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Menampilkan data dari daftar',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.warning,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (item.imageUrl.isNotEmpty)
                    ClipRRect(
                      child: Image.network(
                        item.imageUrl,
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          height: 180,
                          color: AppColors.backgroundLight,
                          child: const Icon(Icons.article_rounded, size: 56, color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                  Text(
                    item.judulBerita,
                    style: AppTextStyles.h3.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (item.nama != null && item.nama!.isNotEmpty) ...[
                        Icon(Icons.person_outline_rounded, size: 18, color: AppColors.textSecondary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.nama!,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _formatDateLong(item.tglBerita),
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: kIsWeb
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Isi berita tidak dapat ditampilkan di web. Buka di aplikasi mobile.',
                              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                            ),
                          )
                        : SizedBox(
                            height: _contentHeight,
                            child: Stack(
                              children: [
                                if (_webController != null)
                                  WebViewWidget(
                                    key: ValueKey('berita_$_loadedBeritaId'),
                                    controller: _webController!,
                                  ),
                                if (_webLoading)
                                  const Center(
                                    child: SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.gradientBlue,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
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
    );
  }


  Widget _buildAppBar(BeritaItem item) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.gradientBlue, AppColors.navyBlue],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Text(
                'Berita',
                style: AppTextStyles.bodyLarge.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        ),
      ),
    );
  }
}
