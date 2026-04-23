import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../config/app_config.dart';

/// Shows the Microsoft login page inside a Flutter InAppWebView.
/// Returns a Map with 'code' and 'code_verifier' on success, or null if cancelled.
class WebViewLoginScreen extends StatefulWidget {
  const WebViewLoginScreen({super.key});

  @override
  State<WebViewLoginScreen> createState() => _WebViewLoginScreenState();
}

class _WebViewLoginScreenState extends State<WebViewLoginScreen> {
  late final String _codeVerifier;
  late final String _codeChallenge;
  late final String _state;
  bool _isLoading = true;
  bool _redirectHandled = false;

  @override
  void initState() {
    super.initState();
    _codeVerifier = _generateCodeVerifier();
    _codeChallenge = _generateCodeChallenge(_codeVerifier);
    _state = _generateRandomString(16);
  }

  String _generateRandomString(int length) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  String _generateCodeVerifier() => _generateRandomString(64);

  String _generateCodeChallenge(String verifier) {
    final bytes = utf8.encode(verifier);
    final digest = sha256.convert(bytes);
    return base64Url.encode(digest.bytes).replaceAll('=', '');
  }

  /// Attempt to intercept the msauth:// redirect and pop with auth code.
  /// Returns true if the URL was handled (i.e. it was an msauth:// redirect).
  bool _tryHandleRedirect(String url) {
    if (_redirectHandled) return true;
    if (!url.startsWith('msauth://')) return false;

    final uri = Uri.parse(url);
    var params = uri.queryParameters;
    if (params.isEmpty && uri.fragment.isNotEmpty) {
      params = Uri.splitQueryString(uri.fragment);
    }
    final code = params['code'];
    final returnedState = params['state'];
    final error = params['error'];

    if (error != null) {
      _redirectHandled = true;
      if (mounted) Navigator.of(context).pop(null);
      return true;
    }

    if (code != null && returnedState == _state) {
      _redirectHandled = true;
      if (mounted) {
        Navigator.of(context).pop({
          'code': code,
          'code_verifier': _codeVerifier,
          'redirect_uri': _redirectUri,
        });
      }
      return true;
    }
    return true; // still an msauth:// URL, just couldn't parse — don't load it
  }

  String get _authorizeUrl {
    final params = {
      'client_id': AppConfig.clientId,
      'response_type': 'code',
      'redirect_uri': _redirectUri,
      'scope': AppConfig.scopes.join(' ') + ' offline_access openid profile',
      'state': _state,
      'code_challenge': _codeChallenge,
      'code_challenge_method': 'S256',
      'prompt': 'select_account',
    };
    final query = params.entries.map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}').join('&');
    return 'https://login.microsoftonline.com/${AppConfig.tenantId}/oauth2/v2.0/authorize?$query';
  }

  // Use the msauth:// redirect URI registered in Azure AD under Mobile and desktop applications
  String get _redirectUri => AppConfig.androidRedirectUri;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign in with Microsoft'),
        backgroundColor: const Color(0xFF0078D4),
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(null),
        ),
      ),
      body: Stack(
        children: [
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(_authorizeUrl)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              useShouldOverrideUrlLoading: true,
              clearCache: false,
              userAgent: 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/125.0.0.0 Mobile Safari/537.36',
            ),
            shouldOverrideUrlLoading: (controller, navigationAction) async {
              final url = navigationAction.request.url?.toString() ?? '';
              if (_tryHandleRedirect(url)) {
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
            onLoadStart: (controller, url) {
              // Backup interception: shouldOverrideUrlLoading may not fire for
              // server-side 302 redirects to custom schemes on some WebView
              // versions.  Intercept here as well.
              final urlStr = url?.toString() ?? '';
              if (_tryHandleRedirect(urlStr)) {
                controller.stopLoading();
                return;
              }
              setState(() => _isLoading = true);
            },
            onLoadStop: (controller, url) {
              setState(() => _isLoading = false);
            },
            onReceivedError: (controller, request, error) {
              // If the error is on the redirect URI (msauth://), that's expected
              final url = request.url.toString();
              if (!url.startsWith('msauth://')) {
                setState(() => _isLoading = false);
              }
            },
          ),
          if (_isLoading)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
