// ---------------------------------------------------------------
// SETUP: Copy this file to app_config.dart in the same directory:
//   cp app_config.example.dart app_config.dart
//
// Then replace the placeholder values below with your own
// Azure AD App Registration values.
// ---------------------------------------------------------------
class AppConfig {
  /// Azure AD Application (client) ID from Azure Portal > App registrations
  static const String clientId = 'YOUR_CLIENT_ID';

  /// Azure AD Tenant ID (Directory ID)
  static const String tenantId = 'YOUR_TENANT_ID';

  // Android redirect URI from Azure Portal > App registrations > Authentication
  // Format: msauth://<package_name>/<url_encoded_base64_signature_hash>
  // To get the signature hash, run:
  //   keytool -exportcert -alias androiddebugkey -keystore ~/.android/debug.keystore | openssl sha1 -binary | openssl base64
  static const String androidRedirectUri =
      'msauth://com.example.intunedemo.sharepoint_viewer/YOUR_BASE64_SIGNATURE_HASH';

  // iOS redirect URI from Azure Portal > App registrations > Authentication
  static const String iosRedirectUri =
      'msauth.com.example.intunedemo.sharepointViewer://auth';

  /// Microsoft Graph scopes required for SharePoint file access
  static const List<String> scopes = [
    'https://graph.microsoft.com/User.Read',
    'https://graph.microsoft.com/Sites.Read.All',
    'https://graph.microsoft.com/Files.Read.All',
  ];

  /// Microsoft Graph API base URL
  static const String graphBaseUrl = 'https://graph.microsoft.com/v1.0';
}
