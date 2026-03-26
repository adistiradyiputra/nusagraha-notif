import 'web_iframe_view_stub.dart' if (dart.library.html) 'web_iframe_view_web.dart' as impl;

/// Web-only inline iframe view. On non-web, it renders a placeholder.
class WebIFrameView extends impl.WebIFrameView {
  WebIFrameView({
    super.key,
    required String url,
  }) : super(url: url);
}


