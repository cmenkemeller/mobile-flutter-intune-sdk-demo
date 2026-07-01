import 'package:flutter/services.dart';

/// Configuration passed to [FlutterIntuneMAM.initialize] once at startup.
///
/// Both redirect URIs are required because Android and iOS use different formats:
///   Android: `msauth://<packageName>/<base64SignatureHash>`
///   iOS:     `msauth.<bundleId>://auth`
class AuthConfiguration {
  final String clientId;
  final String tenantId;
  final String androidRedirectUri;
  final String iosRedirectUri;

  /// AAD authority URL. Defaults to `https://login.microsoftonline.com/<tenantId>`
  /// when omitted.
  final String? authority;

  const AuthConfiguration({
    required this.clientId,
    required this.tenantId,
    required this.androidRedirectUri,
    required this.iosRedirectUri,
    this.authority,
  });

  Map<String, Object?> _toMap() => {
        'clientId': clientId,
        'tenantId': tenantId,
        'androidRedirectUri': androidRedirectUri,
        'iosRedirectUri': iosRedirectUri,
        if (authority != null) 'authority': authority,
      };
}

/// Result returned by MSAL interactive and silent token acquisition.
class IntuneAuthResult {
  final String accessToken;
  final DateTime expiresOn;
  final String username;

  const IntuneAuthResult({
    required this.accessToken,
    required this.expiresOn,
    required this.username,
  });

  factory IntuneAuthResult._fromMap(Map<Object?, Object?> map) {
    return IntuneAuthResult(
      accessToken: map['accessToken'] as String,
      expiresOn: DateTime.fromMillisecondsSinceEpoch(map['expiresOn'] as int),
      username: map['username'] as String? ?? '',
    );
  }
}

/// Exception thrown when a platform channel call fails.
class IntuneMAMException implements Exception {
  final String code;
  final String? message;

  const IntuneMAMException(this.code, [this.message]);

  @override
  String toString() => 'IntuneMAMException($code): $message';
}

/// Flutter interface to the Microsoft Intune MAM SDK (Android + iOS).
///
/// Call [initialize] once before any other method — typically in `main()`
/// after `WidgetsFlutterBinding.ensureInitialized()`.
///
/// All methods may throw [IntuneMAMException] on platform errors.
class FlutterIntuneMAM {
  static const _channel = MethodChannel('flutter_intune_mam/channel');

  /// Initialises the native MSAL client and MAM SDK with the supplied config.
  ///
  /// Must be called once before [signIn], [acquireTokenSilent], etc.
  static Future<void> initialize(AuthConfiguration config) async {
    await _invoke('initialize', config._toMap());
  }

  /// Interactive MSAL sign-in. On Android this shows a system WebView managed
  /// by MSAL; on iOS it uses an in-app ASWebAuthenticationSession.
  ///
  /// Automatically registers the signed-in account for MAM enrollment.
  static Future<IntuneAuthResult> signIn(List<String> scopes) async {
    final result = await _invoke('signIn', {'scopes': scopes});
    return IntuneAuthResult._fromMap(result as Map<Object?, Object?>);
  }

  /// Silent token acquisition using the cached MSAL account.
  ///
  /// Throws [IntuneMAMException] with code `UI_REQUIRED` when interactive
  /// sign-in is needed (e.g. expired session, MFA challenge).
  static Future<IntuneAuthResult> acquireTokenSilent(List<String> scopes) async {
    final result = await _invoke('acquireTokenSilent', {'scopes': scopes});
    return IntuneAuthResult._fromMap(result as Map<Object?, Object?>);
  }

  /// Acquires a token silently, falling back to interactive sign-in if needed.
  static Future<IntuneAuthResult> acquireTokenForScopes(List<String> scopes) async {
    final result = await _invoke('acquireTokenForScopes', {'scopes': scopes});
    return IntuneAuthResult._fromMap(result as Map<Object?, Object?>);
  }

  /// Signs out the current MSAL account and unregisters it from MAM.
  static Future<void> signOut() async {
    await _invoke('signOut', null);
  }

  /// Returns the most recently acquired access token from the in-memory cache,
  /// or `null` if no token has been obtained yet.
  static Future<String?> getAccessToken() async {
    return await _channel.invokeMethod<String>('getAccessToken');
  }

  /// Registers an account obtained via a Flutter-side OAuth2/PKCE WebView flow
  /// with the native MAM SDK so that Intune App Protection Policies are applied.
  ///
  /// Pass [refreshToken] so the MAM service authentication callback can acquire
  /// tokens for the Intune service when native MSAL silent fails (which is common
  /// when the interactive login happened in a Flutter WebView).
  ///
  /// On iOS this is a no-op — MSAL handles enrollment natively.
  static Future<void> registerAccount({
    required String accessToken,
    String? refreshToken,
    required String username,
  }) async {
    await _invoke('registerAccount', {
      'accessToken': accessToken,
      if (refreshToken != null) 'refreshToken': refreshToken,
      'username': username,
    });
  }

  static Future<Object?> _invoke(String method, Map<String, Object?>? args) async {
    try {
      return await _channel.invokeMethod<Object>(method, args);
    } on PlatformException catch (e) {
      throw IntuneMAMException(e.code, e.message);
    }
  }
}
