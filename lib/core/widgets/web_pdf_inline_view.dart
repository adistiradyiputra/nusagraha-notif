import 'dart:typed_data';

import 'web_pdf_inline_view_stub.dart'
    if (dart.library.html) 'web_pdf_inline_view_web.dart' as impl;

/// Web-only inline PDF viewer (iframe). On non-web, it renders a placeholder.
class WebPdfInlineView extends impl.WebPdfInlineView {
  WebPdfInlineView({
    super.key,
    required Uint8List bytes,
    String? filename,
  }) : super(bytes: bytes, filename: filename);
}


