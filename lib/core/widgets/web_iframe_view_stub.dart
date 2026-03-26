import 'package:flutter/material.dart';

class WebIFrameView extends StatelessWidget {
  final String url;

  const WebIFrameView({
    super.key,
    required this.url,
  });

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Inline web view is only available on Web.'));
  }
}


