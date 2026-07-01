import 'flutter_ms_intune_platform_interface.dart';

export 'flutter_ms_intune_platform_interface.dart' show FlutterMsIntunePlatform;

/// Configuration passed to [FlutterMsIntune.initialize] once at startup.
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
class IntuneException implements Exception {
  final String code;
  final String? message;

  const IntuneException(this.code, [this.message]);

  @override
  String toString() => 'IntuneException($code): $message';
}

/// Flutter interface to the Microsoft Intune MAM SDK (Android + iOS).
///
/// Call [initialize] once before any other method — typically in `main()`
/// after `WidgetsFlutterBinding.ensureInitialized()`.
///
/// All methods may throw [IntuneException] on platform errors.
class FlutterMsIntune {
  /// Initialises the native MSAL client and MAM SDK with the supplied config.
  ///
  /// Must be called before [signIn], [acquireTokenSilent], etc.
  static Future<void> initialize(AuthConfiguration config) {
    return FlutterMsIntunePlatform.instance.initialize(config);
  }

  /// Interactive MSAL sign-in. On Android this shows a system WebView managed
  /// by MSAL; on iOS it uses an in-app ASWebAuthenticationSession.
  ///
  /// Automatically registers the signed-in account for MAM enrollment.
  static Future<IntuneAuthResult> signIn(List<String> scopes) {
    return FlutterMsIntunePlatform.instance.signIn(scopes);
  }

  /// Silent token acquisition using the cached MSAL account.
  ///
  /// Throws [IntuneException] with code `UI_REQUIRED` when interactive
  /// sign-in is needed (e.g. expired session, MFA challenge).
  static Future<IntuneAuthResult> acquireTokenSilent(List<String> scopes) {
    return FlutterMsIntunePlatform.instance.acquireTokenSilent(scopes);
  }

  /// Acquires a token silently, falling back to interactive sign-in if needed.
  static Future<IntuneAuthResult> acquireTokenForScopes(List<String> scopes) {
    return FlutterMsIntunePlatform.instance.acquireTokenForScopes(scopes);
  }

  /// Signs out the current MSAL account and unregisters it from MAM.
  static Future<void> signOut() {
    return FlutterMsIntunePlatform.instance.signOut();
  }

  /// Returns the most recently acquired access token from the in-memory cache,
  /// or `null` if no token has been obtained yet.
  static Future<String?> getAccessToken() {
    return FlutterMsIntunePlatform.instance.getAccessToken();
  }

  /// Registers an account obtained via a Flutter-side OAuth2/PKCE WebView flow
  /// with the native MAM SDK so that Intune App Protection Policies are applied.
  ///
  /// Pass [refreshToken] so the MAM service authentication callback can acquire
  /// tokens for the Intune service when native MSAL silent fails.
  ///
  /// On iOS this is a no-op — MSAL handles enrollment natively.
  static Future<void> registerAccount({
    required String accessToken,
    String? refreshToken,
    required String username,
  }) {
    return FlutterMsIntunePlatform.instance.registerAccount(
      accessToken: accessToken,
      refreshToken: refreshToken,
      username: username,
    );
  }
}
