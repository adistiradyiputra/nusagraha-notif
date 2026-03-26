import 'dart:typed_data';
import 'package:flutter/material.dart';

class WebPdfInlineView extends StatelessWidget {
  final Uint8List bytes;
  final String? filename;

  const WebPdfInlineView({
    super.key,
    required this.bytes,
    this.filename,
  });

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('PDF inline viewer is only available on Web.'));
  }
}


