import 'dart:typed_data';

// Conditional import to keep mobile builds safe (no dart:html import on non-web).
import 'web_pdf_stub.dart' if (dart.library.html) 'web_pdf_web.dart' as impl;

/// Open a PDF (bytes) in a new browser tab (web) or no-op (non-web).
Future<void> openPdfBytesInNewTab(Uint8List bytes, {String? filename}) {
  return impl.openPdfBytesInNewTab(bytes, filename: filename);
}

/// Trigger a download for a PDF (bytes) on web or no-op (non-web).
Future<void> downloadPdfBytes(Uint8List bytes, {String? filename}) {
  return impl.downloadPdfBytes(bytes, filename: filename);
}


