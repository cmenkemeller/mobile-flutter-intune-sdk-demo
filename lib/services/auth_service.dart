import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../screens/webview_login_screen.dart';

/// Auth service that uses an in-app Flutter WebView for interactive sign-in
/// (OAuth2 Authorization Code + PKCE) and the native Intune MAM SDK for
/// MAM enrollment and silent token refresh.
class AuthService {
  static const _channel = MethodChannel('com.example.intunedemo/intune_auth');

  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresOn;
  String? _username;

  bool get isSignedIn => _accessToken != null;
  String? get accessToken => _accessToken;
  String? get displayName => _username;

  /// Interactive sign-in using an in-app WebView.
  /// [context] is needed to push the WebView login screen.
  Future<void> signIn({BuildContext? context}) async {
    if (context == null) {
      throw AuthException('BuildContext required for WebView sign-in');
    }

    // Show the WebView login screen and get the auth code + PKCE verifier
    final result = await Navigator.of(context).push<Map<String, String>?>(
      MaterialPageRoute(
        builder: (_) => const WebViewLoginScreen(),
        fullscreenDialog: true,
      ),
    );

    if (result == null) {
      throw AuthException('User cancelled sign in');
    }

    final code = result['code']!;
    final codeVerifier = result['code_verifier']!;
    final redirectUri = result['redirect_uri']!;

    // Exchange auth code for tokens
    await _exchangeCodeForTokens(code, codeVerifier, redirectUri);

    // Register the account with native MAM SDK for Intune enrollment
    if (_accessToken != null && _username != null) {
      try {
        await _channel.invokeMethod('registerAccount', {
          'accessToken': _accessToken,
          'refreshToken': _refreshToken,
          'username': _username,
        });
      } catch (e) {
        // MAM registration is best-effort; don't block sign-in
      }
    }
  }

  Future<void> _exchangeCodeForTokens(
      String code, String codeVerifier, String redirectUri) async {
    final tokenUrl = Uri.parse(
        'https://login.microsoftonline.com/${AppConfig.tenantId}/oauth2/v2.0/token');

    final response = await http.post(tokenUrl, body: {
      'client_id': AppConfig.clientId,
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': codeVerifier,
      'scope': AppConfig.scopes.join(' ') + ' offline_access openid profile',
    });

    if (response.statusCode != 200) {
      throw AuthException(
          'Token exchange failed (${response.statusCode}): ${response.body}');
    }

    final data = json.decode(response.body) as Map<String, dynamic>;
    _accessToken = data['access_token'] as String?;
    _refreshToken = data['refresh_token'] as String?;
    final expiresIn = data['expires_in'] as int?;
    if (expiresIn != null) {
      _expiresOn = DateTime.now().add(Duration(seconds: expiresIn));
    }

    // Decode the ID token to get the username
    final idToken = data['id_token'] as String?;
    if (idToken != null) {
      _username = _extractUsernameFromIdToken(idToken);
    }
  }

  String? _extractUsernameFromIdToken(String idToken) {
    try {
      final parts = idToken.split('.');
      if (parts.length != 3) return null;
      final payload = parts[1];
      // Add padding if needed
      final normalized = base64Url.normalize(payload);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final claims = json.decode(decoded) as Map<String, dynamic>;
      return (claims['preferred_username'] ?? claims['upn'] ?? claims['email'])
          as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> acquireTokenSilent() async {
    if (_refreshToken == null) {
      throw AuthException('No refresh token available');
    }

    final tokenUrl = Uri.parse(
        'https://login.microsoftonline.com/${AppConfig.tenantId}/oauth2/v2.0/token');

    final response = await http.post(tokenUrl, body: {
      'client_id': AppConfig.clientId,
      'grant_type': 'refresh_token',
      'refresh_token': _refreshToken!,
      'scope': AppConfig.scopes.join(' ') + ' offline_access openid profile',
    });

    if (response.statusCode != 200) {
      // Refresh token expired — need interactive sign-in
      _refreshToken = null;
      throw AuthException('UI_REQUIRED');
    }

    final data = json.decode(response.body) as Map<String, dynamic>;
    _accessToken = data['access_token'] as String?;
    _refreshToken = data['refresh_token'] as String? ?? _refreshToken;
    final expiresIn = data['expires_in'] as int?;
    if (expiresIn != null) {
      _expiresOn = DateTime.now().add(Duration(seconds: expiresIn));
    }
  }

  Future<String> getValidAccessToken() async {
    if (_accessToken == null) {
      throw AuthException('Not signed in');
    }

    if (_expiresOn != null &&
        _expiresOn!.isBefore(DateTime.now().add(const Duration(minutes: 5)))) {
      await acquireTokenSilent();
    }

    return _accessToken!;
  }

  Future<void> signOut() async {
    try {
      await _channel.invokeMethod('signOut');
    } catch (_) {
      // Best-effort sign out
    }
    _accessToken = null;
    _refreshToken = null;
    _expiresOn = null;
    _username = null;
  }

  /// Acquire a token for a specific set of scopes using refresh token.
  Future<String> acquireTokenForScopes(List<String> scopes) async {
    if (_refreshToken == null) {
      throw AuthException('No refresh token — sign in required');
    }

    final tokenUrl = Uri.parse(
        'https://login.microsoftonline.com/${AppConfig.tenantId}/oauth2/v2.0/token');

    final response = await http.post(tokenUrl, body: {
      'client_id': AppConfig.clientId,
      'grant_type': 'refresh_token',
      'refresh_token': _refreshToken!,
      'scope': scopes.join(' ') + ' offline_access',
    });

    if (response.statusCode != 200) {
      throw AuthException('Token acquisition failed');
    }

    final data = json.decode(response.body) as Map<String, dynamic>;
    final token = data['access_token'] as String?;
    _refreshToken = data['refresh_token'] as String? ?? _refreshToken;

    if (token == null) {
      throw AuthException('No token returned');
    }
    return token;
  }
}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);

  @override
  String toString() => 'AuthException: $message';
}
