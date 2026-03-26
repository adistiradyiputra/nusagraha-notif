import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

class WebIFrameView extends StatefulWidget {
  final String url;

  const WebIFrameView({
    super.key,
    required this.url,
  });

  @override
  State<WebIFrameView> createState() => _WebIFrameViewState();
}

class _WebIFrameViewState extends State<WebIFrameView> {
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = 'web-iframe-${DateTime.now().microsecondsSinceEpoch}';

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final iframe = html.IFrameElement()
        ..src = widget.url
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = 'white'
        ..setAttribute('title', 'Web Content')
        // Try to allow common interactions.
        ..setAttribute('allow', 'clipboard-read; clipboard-write; fullscreen');
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}


