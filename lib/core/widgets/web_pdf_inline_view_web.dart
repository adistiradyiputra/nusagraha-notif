import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

import '../utils/web_pdf.dart';

class WebPdfInlineView extends StatefulWidget {
  final Uint8List bytes;
  final String? filename;

  const WebPdfInlineView({
    super.key,
    required this.bytes,
    this.filename,
  });

  @override
  State<WebPdfInlineView> createState() => _WebPdfInlineViewState();
}

class _WebPdfInlineViewState extends State<WebPdfInlineView> {
  late final String _viewType;
  String? _objectUrl;
  late final bool _isMobileWeb;

  bool _detectMobileWeb() {
    final ua = html.window.navigator.userAgent.toLowerCase();

    // Signal 1: UA (best-effort; can be reduced by privacy features)
    final uaSaysMobile = ua.contains('android') ||
        ua.contains('iphone') ||
        ua.contains('ipad') ||
        ua.contains('ipod') ||
        ua.contains('mobile');

    // Signal 2: coarse pointer / touch environment (more robust)
    final touchPoints = html.window.navigator.maxTouchPoints ?? 0;
    final hasTouch = touchPoints > 0;

    bool coarsePointer = false;
    try {
      coarsePointer = html.window.matchMedia('(pointer: coarse)').matches;
    } catch (_) {
      coarsePointer = false;
    }

    // Signal 3: small screen as a tie-breaker
    final width = html.window.innerWidth ?? 0;
    final looksLikePhoneWidth = width > 0 && width < 900;

    // Treat as "mobile web" if any strong mobile signal exists.
    return uaSaysMobile || (hasTouch && (coarsePointer || looksLikePhoneWidth));
  }

  @override
  void initState() {
    super.initState();
    _viewType = 'web-pdf-inline-${DateTime.now().microsecondsSinceEpoch}';
    _isMobileWeb = _detectMobileWeb();

    // Only create iframe-based viewer for desktop web.
    if (!_isMobileWeb) {
      _objectUrl = html.Url.createObjectUrlFromBlob(
        html.Blob(<dynamic>[widget.bytes], 'application/pdf'),
      );

      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
        final iframe = html.IFrameElement()
          ..src = _objectUrl
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.backgroundColor = 'white'
          ..setAttribute('title', 'PDF');
        return iframe;
      });
    }
  }

  @override
  void dispose() {
    final url = _objectUrl;
    if (url != null) {
      html.Url.revokeObjectUrl(url);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isMobileWeb) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.picture_as_pdf, size: 48),
              const SizedBox(height: 12),
              const Text(
                'Preview PDF di browser mobile tidak selalu didukung.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Silakan buka PDF di tab baru atau download.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => openPdfBytesInNewTab(
                      widget.bytes,
                      filename: widget.filename,
                    ),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Buka'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => downloadPdfBytes(
                      widget.bytes,
                      filename: widget.filename ?? 'document.pdf',
                    ),
                    icon: const Icon(Icons.download),
                    label: const Text('Download'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return HtmlElementView(viewType: _viewType);
  }
}


