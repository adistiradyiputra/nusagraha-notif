import 'dart:html' as html;
import 'dart:typed_data';

Future<void> openPdfBytesInNewTab(Uint8List bytes, {String? filename}) async {
  final blob = html.Blob(<dynamic>[bytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);

  // IMPORTANT:
  // - Do NOT open in the same tab on mobile, because navigating away from the
  //   Flutter app often causes a full reload when users go "Back", and in-memory
  //   auth state/tokens can be lost.
  // - Prefer opening a new tab/window. If blocked, fallback to download.

  bool opened = false;

  // Most reliable: open a blank tab/window synchronously from the user gesture,
  // then set its location to the blob URL.
  try {
    final w = html.window.open('about:blank', '_blank');
    try {
      w.location.href = url;
      opened = true;
    } catch (_) {
      // ignore
    }
  } catch (_) {
    // ignore
  }

  // Next: user-initiated anchor click (sometimes works when window.open is blocked).
  if (!opened) {
    try {
      final a = html.AnchorElement(href: url)
        ..target = '_blank'
        ..rel = 'noopener noreferrer'
        ..style.display = 'none';
      html.document.body?.append(a);
      a.click();
      a.remove();
      opened = true;
    } catch (_) {
      // ignore
    }
  }

  // Final fallback: download (always stays in-app).
  if (!opened) {
    await downloadPdfBytes(bytes, filename: filename ?? 'document.pdf');
  }

  // Best-effort cleanup (delay longer; mobile PDF viewers may take time to load).
  Future<void>.delayed(const Duration(minutes: 5), () {
    html.Url.revokeObjectUrl(url);
  });
}

Future<void> downloadPdfBytes(Uint8List bytes, {String? filename}) async {
  final blob = html.Blob(<dynamic>[bytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final a = html.AnchorElement(href: url)
    ..style.display = 'none'
    ..download = (filename?.trim().isNotEmpty == true) ? filename!.trim() : 'document.pdf';
  html.document.body?.append(a);
  a.click();
  a.remove();
  html.Url.revokeObjectUrl(url);
}


