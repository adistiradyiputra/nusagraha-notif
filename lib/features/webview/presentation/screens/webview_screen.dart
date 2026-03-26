import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'dart:io';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/widgets/web_iframe_view.dart';

class WebViewScreen extends StatefulWidget {
  final String url;
  final String? title;

  const WebViewScreen({
    super.key,
    required this.url,
    this.title,
  });

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  double _loadingProgress = 0.0;
  Timer? _loadingTimeout;

  @override
  void dispose() {
    _loadingTimeout?.cancel();
    super.dispose();
  }

  void _hideLoading() {
    if (mounted && _isLoading) {
      setState(() => _isLoading = false);
    }
    _loadingTimeout?.cancel();
  }

  void _startLoadingTimeout() {
    _loadingTimeout?.cancel();
    _loadingTimeout = Timer(const Duration(seconds: 5), () {
      _hideLoading();
    });
  }

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initializeWebView();
      _startLoadingTimeout();
    }
  }

  void _initializeWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 10; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36'
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (mounted) {
              setState(() {
                _isLoading = true;
                _loadingProgress = 0.0;
              });
              _startLoadingTimeout();
            }
          },
          onProgress: (int progress) {
            if (mounted) {
              setState(() {
                _loadingProgress = progress / 100;
              });
              // Fallback: halaman forum/SPA kadang tidak trigger onPageFinished
              if (progress >= 80) {
                _hideLoading();
              }
            }
          },
          onPageFinished: (String url) {
            _hideLoading();
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint('WebView error: ${error.description}');
            debugPrint('Error code: ${error.errorCode}');
            debugPrint('Error type: ${error.errorType}');
          },
          onHttpError: (HttpResponseError error) {
            debugPrint('HTTP error: ${error.response?.statusCode}');
          },
        ),
      )
      ..enableZoom(true);

    // Android-specific configuration
    if (Platform.isAndroid) {
      final androidController = _controller.platform as AndroidWebViewController;
      androidController.setMediaPlaybackRequiresUserGesture(false);
    }

    _controller.loadRequest(
      Uri.parse(widget.url),
      headers: {
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
        'Accept-Language': 'id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return _WebViewWebLayout(url: widget.url, title: widget.title);
    }

    return _WebViewNativeLayout(
      controller: _controller,
      isLoading: _isLoading,
      loadingProgress: _loadingProgress,
      title: widget.title,
    );
  }
}

/// Layout untuk platform web (iframe) - dengan overlay loading yang auto-hide
class _WebViewWebLayout extends StatefulWidget {
  final String url;
  final String? title;

  const _WebViewWebLayout({required this.url, this.title});

  @override
  State<_WebViewWebLayout> createState() => _WebViewWebLayoutState();
}

class _WebViewWebLayoutState extends State<_WebViewWebLayout> {
  bool _showLoading = true;

  @override
  void initState() {
    super.initState();
    // Hilangkan loading setelah 5 detik (forum dalam iframe punya loading sendiri)
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) setState(() => _showLoading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.gradientBlue,
                  AppColors.navyBlue,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          leading: IconButton(
            icon: const Icon(
              Icons.chevron_left,
              color: Colors.white,
              size: 28,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            widget.title ?? 'Forum Diskusi',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: Stack(
          children: [
            Container(
              color: Colors.white,
              child: WebIFrameView(url: widget.url),
            ),
            if (_showLoading)
              Container(
                color: Colors.white,
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
                      ),
                      SizedBox(height: AppSizes.md),
                      Text(
                        'Memuat...',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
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
}

/// Layout untuk native (Android/iOS) - WebView dengan loading overlay
class _WebViewNativeLayout extends StatelessWidget {
  final WebViewController controller;
  final bool isLoading;
  final double loadingProgress;
  final String? title;

  const _WebViewNativeLayout({
    required this.controller,
    required this.isLoading,
    required this.loadingProgress,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.gradientBlue,
                AppColors.navyBlue,
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.chevron_left,
            color: Colors.white,
            size: 28,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          title ?? 'Forum Diskusi',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.refresh,
              color: Colors.white,
            ),
            onPressed: () {
              controller.reload();
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: controller),
          if (isLoading)
            Container(
              color: Colors.white,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      'Memuat...',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    SizedBox(
                      width: 200,
                      child: LinearProgressIndicator(
                        value: loadingProgress,
                        backgroundColor: Colors.grey[300],
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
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
}

