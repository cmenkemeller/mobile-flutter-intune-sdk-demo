import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import '../services/auth_service.dart';

class FileViewerScreen extends StatefulWidget {
  final String url;
  final String fileName;
  final AuthService authService;

  const FileViewerScreen({
    super.key,
    required this.url,
    required this.fileName,
    required this.authService,
  });

  @override
  State<FileViewerScreen> createState() => _FileViewerScreenState();
}

class _FileViewerScreenState extends State<FileViewerScreen> {
  double _progress = 0;
  bool _isLoading = true;
  bool _cookiesReady = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _injectAuthCookies();
  }

  /// Acquire a SharePoint-scoped token, exchange it for auth cookies,
  /// and inject them into the WebView's cookie manager before loading.
  Future<void> _injectAuthCookies() async {
    try {
      final uri = Uri.parse(widget.url);
      final origin = '${uri.scheme}://${uri.host}';

      // Acquire a token scoped to the SharePoint site (not Graph)
      final spToken = await widget.authService.acquireTokenForScopes([
        '$origin/AllSites.Read',
      ]);

      // Hit a SharePoint REST API endpoint with the SP-scoped Bearer token.
      // SharePoint responds with FedAuth/rtFa Set-Cookie headers.
      final apiUrl = Uri.parse('$origin/_api/web/currentuser');
      final response = await http.get(apiUrl, headers: {
        'Authorization': 'Bearer $spToken',
        'Accept': 'application/json',
      });

      if (response.statusCode != 200) {
        throw Exception('Auth cookie exchange failed: ${response.statusCode}');
      }

      // Extract cookies from the response
      final setCookieHeaders = response.headersSplitValues['set-cookie'];
      if (setCookieHeaders != null) {
        final cookieManager = CookieManager.instance();
        for (final cookieStr in setCookieHeaders) {
          final cookie = _parseCookie(cookieStr, uri.host);
          if (cookie != null) {
            await cookieManager.setCookie(
              url: WebUri(origin),
              name: cookie.name,
              value: cookie.value,
              domain: cookie.domain,
              path: cookie.path ?? '/',
              isSecure: cookie.isSecure,
              isHttpOnly: cookie.isHttpOnly,
            );
          }
        }
      }

      if (!mounted) return;
      setState(() => _cookiesReady = true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  /// Parse a Set-Cookie header string into its components.
  _CookieData? _parseCookie(String setCookie, String defaultDomain) {
    final parts = setCookie.split(';').map((s) => s.trim()).toList();
    if (parts.isEmpty) return null;

    final nameValue = parts.first.split('=');
    if (nameValue.length < 2) return null;

    final name = nameValue[0].trim();
    final value = nameValue.sublist(1).join('=').trim();

    String? domain;
    String? path;
    bool secure = false;
    bool httpOnly = false;

    for (var i = 1; i < parts.length; i++) {
      final attr = parts[i].toLowerCase();
      if (attr.startsWith('domain=')) {
        domain = parts[i].substring(7).trim();
      } else if (attr.startsWith('path=')) {
        path = parts[i].substring(5).trim();
      } else if (attr == 'secure') {
        secure = true;
      } else if (attr == 'httponly') {
        httpOnly = true;
      }
    }

    return _CookieData(
      name: name,
      value: value,
      domain: domain ?? defaultDomain,
      path: path ?? '/',
      isSecure: secure,
      isHttpOnly: httpOnly,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: const Color(0xFF0078D4),
        foregroundColor: Colors.white,
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Colors.red),
                    const SizedBox(height: 16),
                    Text(_error!, textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                if (_cookiesReady)
                  InAppWebView(
                    initialUrlRequest: URLRequest(
                      url: WebUri(widget.url),
                    ),
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      supportZoom: true,
                      builtInZoomControls: true,
                      useWideViewPort: true,
                      loadWithOverviewMode: true,
                      allowFileAccess: true,
                      allowContentAccess: true,
                      mixedContentMode:
                          MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
                    ),
                    onProgressChanged: (controller, progress) {
                      setState(() {
                        _progress = progress / 100;
                        if (progress == 100) _isLoading = false;
                      });
                    },
                    onLoadStop: (controller, url) {
                      setState(() => _isLoading = false);
                    },
                    onReceivedError: (controller, request, error) {
                      setState(() => _isLoading = false);
                    },
                  ),
                if (_isLoading)
                  LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    backgroundColor: Colors.grey[200],
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(Color(0xFF0078D4)),
                  ),
              ],
            ),
      bottomNavigationBar: BottomAppBar(
        color: const Color(0xFF0078D4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.home, color: Colors.white),
              label: const Text('Home', style: TextStyle(color: Colors.white)),
              onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
            ),
          ],
        ),
      ),
    );
  }
}

class _CookieData {
  final String name;
  final String value;
  final String? domain;
  final String? path;
  final bool isSecure;
  final bool isHttpOnly;

  _CookieData({
    required this.name,
    required this.value,
    this.domain,
    this.path,
    this.isSecure = false,
    this.isHttpOnly = false,
  });
}
