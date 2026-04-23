# Intune MAM SDK Integration — SharePoint Viewer Flutter App

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Current Configuration](#current-configuration)
- [Android Integration (Implemented)](#android-integration-implemented)
- [Authentication Flow (Implemented)](#authentication-flow-implemented)
- [MAM Enrollment Flow](#mam-enrollment-flow)
- [Key Files Reference](#key-files-reference)
- [iOS Integration (Planned)](#ios-integration-planned)
- [Azure Portal Configuration](#azure-portal-configuration)
- [Intune Admin Configuration](#intune-admin-configuration)
- [Conditional Access Policy Setup](#conditional-access-policy-setup)
- [Troubleshooting](#troubleshooting)
- [Testing Strategy](#testing-strategy)
- [References](#references)

---

## Overview

This Flutter app integrates the **Microsoft Intune App SDK (MAM)** for Android to enable Mobile Application Management. The integration enables:

1. **App Protection Policies (APP)** — PIN requirements, encryption, copy/paste restrictions, selective wipe
2. **App-based Conditional Access** — Azure AD CA policies that require "app protection policy" will allow this app
3. **Data Loss Prevention (DLP)** — Restrict screenshots, sharing to unmanaged apps, and data transfer

**Flutter does not have an official Intune SDK plugin**, so the integration uses **Platform Channels** to bridge between Dart and native Kotlin code.

---

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Flutter (Dart)                         │
│  ┌───────────────────────────────────────────────────┐   │
│  │  WebViewLoginScreen    OAuth2 Auth Code + PKCE    │   │
│  │  AuthService           Token exchange & refresh   │   │
│  │  MethodChannel  ──►  "com.example.intunedemo/     │   │
│  │                       intune_auth"                │   │
│  └────────────────────────┬──────────────────────────┘   │
│                           │                              │
├───────────────────────────┼──────────────────────────────┤
│         Android (Kotlin)  │                              │
│  ┌────────────────────────┴──────────────────────────┐   │
│  │  MainActivity          Platform Channel handler   │   │
│  │  IntuneMAMManager      MAM enrollment, auth       │   │
│  │                        callback, MSAL init        │   │
│  │  MAMApplication        Application class          │   │
│  │  MSAL 5.+ (native)    Silent token for MAM       │   │
│  │  Intune MAM SDK AAR   v12.0.3                    │   │
│  └───────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────┘
```

**Key design decision**: Interactive sign-in happens in a Flutter **InAppWebView** (not native MSAL or external browser), because this avoids opening Chrome and keeps the auth flow entirely inside the app. The WebView performs a full OAuth2 Authorization Code + PKCE flow. Tokens are then passed to the native layer via Platform Channel for MAM enrollment.

---

## Prerequisites

| Requirement | Details |
|---|---|
| **Intune License** | User must have an Intune license (M365 E3/E5, EMS E3/E5) |
| **Company Portal (Android)** | Must be installed on device for policy delivery |
| **Admin Consent** | `User.Read`, `Sites.Read.All`, `Files.Read.All` must have admin consent |
| **Android minSdk** | 28 (Android 9.0) — **already set** |
| **Flutter SDK** | ^3.7.2 |
| **Dart SDK** | ^3.7.2 |

---

## Current Configuration

### App Registration (Azure AD)

| Setting | Value |
|---|---|
| **Client ID** | `YOUR_CLIENT_ID` |
| **Tenant ID** | `YOUR_TENANT_ID` |
| **Package Name** | `com.example.intunedemo.sharepoint_viewer` |
| **Redirect URI** | `msauth://com.example.intunedemo.sharepoint_viewer/YOUR_BASE64_SIGNATURE_HASH` |
| **Platform** | Android — Mobile and desktop applications |

### Graph API Scopes

```
https://graph.microsoft.com/User.Read
https://graph.microsoft.com/Sites.Read.All
https://graph.microsoft.com/Files.Read.All
offline_access openid profile
```

### Flutter Dependencies (`pubspec.yaml`)

| Package | Version | Purpose |
|---|---|---|
| `flutter_inappwebview` | `6.1.5` | In-app WebView for OAuth2 login |
| `http` | `^1.2.0` | HTTP client for token exchange |
| `crypto` | `^3.0.3` | SHA-256 for PKCE code challenge |
| `cupertino_icons` | `^1.0.8` | Icons |

### Native Android Dependencies (`android/app/build.gradle.kts`)

| Dependency | Version | Source |
|---|---|---|
| **Intune MAM SDK** | `12.0.3` | Local AAR: `android/app/libs/Microsoft.Intune.MAM.SDK.aar` |
| **MSAL Android** | `5.+` | Maven: `com.microsoft.identity.client:msal` |

---

## Android Integration (Implemented)

### AndroidManifest.xml

**File**: `android/app/src/main/AndroidManifest.xml`

Key configurations:
- **Application class** set to `com.microsoft.intune.mam.client.app.MAMApplication` — required for MAM policy enforcement
- **BrowserTabActivity** registered with `msauth://` intent-filter for MSAL redirect handling
- **Backup disabled** (`android:fullBackupContent="false"`, `android:allowBackup="false"`) to prevent data leakage

```xml
<application
    android:name="com.microsoft.intune.mam.client.app.MAMApplication"
    android:fullBackupContent="false"
    android:allowBackup="false">

    <!-- MSAL BrowserTabActivity for auth redirect -->
    <activity android:name="com.microsoft.identity.client.BrowserTabActivity">
        <intent-filter>
            <action android:name="android.intent.action.VIEW" />
            <category android:name="android.intent.category.DEFAULT" />
            <category android:name="android.intent.category.BROWSABLE" />
            <data
                android:host="com.example.intunedemo.sharepoint_viewer"
                android:path="/YOUR_BASE64_SIGNATURE_HASH"
                android:scheme="msauth" />
        </intent-filter>
    </activity>
</application>
```

### build.gradle.kts

**File**: `android/app/build.gradle.kts`

```kotlin
android {
    namespace = "com.example.intunedemo.sharepoint_viewer"
    defaultConfig {
        applicationId = "com.example.intunedemo.sharepoint_viewer"
        minSdk = 28
    }
}

dependencies {
    implementation(files("libs/Microsoft.Intune.MAM.SDK.aar"))
    implementation("com.microsoft.identity.client:msal:5.+")
}
```

### MSAL Native Config

**File**: `android/app/src/main/res/raw/msal_config.json`

```json
{
  "client_id": "YOUR_CLIENT_ID",
  "account_mode": "SINGLE",
  "broker_redirect_uri_registered": false,
  "authorization_user_agent": "WEBVIEW",
  "redirect_uri": "msauth://com.example.intunedemo.sharepoint_viewer/YOUR_BASE64_SIGNATURE_HASH",
  "authorities": [
    {
      "type": "AAD",
      "audience": {
        "type": "AzureADMyOrg",
        "tenant_id": "YOUR_TENANT_ID"
      }
    }
  ]
}
```

> **Note**: `broker_redirect_uri_registered` is `false` and `authorization_user_agent` is `WEBVIEW` because interactive sign-in is handled by the Flutter WebView, not native MSAL. The native MSAL instance is only used for the MAM SDK's silent token acquisition callback.

---

## Authentication Flow (Implemented)

### Step 1: Interactive Sign-In (Flutter WebView)

**File**: `lib/screens/webview_login_screen.dart`

The login flow uses OAuth2 Authorization Code with PKCE, entirely in a Flutter InAppWebView:

1. Generate `code_verifier` (64 random chars) and `code_challenge` (SHA-256 → base64url)
2. Build authorize URL: `https://login.microsoftonline.com/{tenantId}/oauth2/v2.0/authorize`
   - `response_type=code`
   - `redirect_uri=msauth://com.example.intunedemo.sharepoint_viewer/...`
   - `code_challenge_method=S256`
   - `prompt=select_account`
3. Load URL in `InAppWebView`
4. Intercept the `msauth://` redirect to extract the auth code
5. Return `{code, code_verifier, redirect_uri}` via `Navigator.pop()`

**Redirect interception** uses a dual-layer approach (fixes "unreachable" error on some WebView versions):

```dart
// _tryHandleRedirect() is called from two places:
//
// 1. shouldOverrideUrlLoading — fires for client-side navigations
// 2. onLoadStart — backup for server-side 302 redirects to custom
//    schemes, which bypass shouldOverrideUrlLoading on some WebView versions
//
// A _redirectHandled flag prevents double-processing.
```

The `_tryHandleRedirect()` method:
- Checks if URL starts with `msauth://`
- Parses query params (or fragment params as fallback)
- Extracts `code` and validates `state`
- Pops the screen with the auth code, or pops with `null` on error

`onReceivedError` also checks for `msauth://` prefix to suppress WebView error pages for the expected custom-scheme redirect.

### Step 2: Token Exchange (Dart)

**File**: `lib/services/auth_service.dart`

After receiving the auth code from the WebView:

1. POST to `https://login.microsoftonline.com/{tenantId}/oauth2/v2.0/token`
   - `grant_type=authorization_code`
   - `code={auth_code}`
   - `code_verifier={pkce_verifier}`
   - `redirect_uri=msauth://...`
   - `scope=User.Read Sites.Read.All Files.Read.All offline_access openid profile`
2. Store `access_token`, `refresh_token`, `expires_in`
3. Decode `id_token` JWT to extract `preferred_username` / `upn`

### Step 3: MAM Registration (Platform Channel → Native)

After token exchange, the Dart `AuthService` calls:

```dart
await _channel.invokeMethod('registerAccount', {
  'accessToken': _accessToken,
  'refreshToken': _refreshToken,
  'username': _username,
});
```

This sends the tokens to native Kotlin via the `com.example.intunedemo/intune_auth` MethodChannel.

### Step 4: Native MAM Enrollment

**File**: `android/app/src/main/kotlin/.../IntuneMAMManager.kt`

`registerAccountFromToken()`:
1. Stores `accessToken`, `refreshToken`, `username`
2. Decodes the JWT to extract `oid` (AAD Object ID) and `tid` (Tenant ID)
3. Calls `MAMEnrollmentManager.registerAccountForMAM(upn, aadId, tenantId)`

### Step 5: Token Refresh (Silent)

**File**: `lib/services/auth_service.dart` — `acquireTokenSilent()`

- Uses `refresh_token` grant to get new tokens from Azure AD
- Called automatically by `getValidAccessToken()` when the access token is within 5 minutes of expiry

---

## MAM Enrollment Flow

### How MAM Enrollment Works

After `registerAccountForMAM()` is called, the Intune MAM SDK:

1. Contacts the Intune MAM service to check if the user has an App Protection Policy targeting this app
2. If a policy exists, the SDK calls the registered `MAMServiceAuthenticationCallback.acquireToken()` to get a token for the MAM service resource
3. The SDK uses that token to download and enforce the policy

### MAM Auth Callback (Critical Component)

**File**: `android/app/src/main/kotlin/.../IntuneMAMManager.kt` — `MAMServiceAuthCallback`

The callback implements `MAMServiceAuthenticationCallback.acquireToken(upn, aadId, resourceId)` and uses a **two-tier token acquisition strategy**:

**Tier 1 — Native MSAL Silent**:
```kotlin
// Try native MSAL acquireTokenSilent with scope "{resourceId}/.default"
val params = AcquireTokenSilentParameters.Builder()
    .forAccount(account)
    .fromAuthority(account.authority)
    .withScopes(listOf("$resourceId/.default"))
    .build()
val result = app.acquireTokenSilent(params)
return result.accessToken
```

**Tier 2 — Refresh Token HTTP Fallback**:

Since interactive sign-in happens in the Flutter WebView (not native MSAL), the native MSAL cache may not have a matching account. In this case, the callback falls back to a direct HTTP token request using the refresh token passed from Dart:

```kotlin
// POST to https://login.microsoftonline.com/{tenantId}/oauth2/v2.0/token
// grant_type=refresh_token
// scope={resourceId}/.default offline_access
// client_id read from R.raw.msal_config JSON
// refresh_token from lastRefreshToken (stored via registerAccountFromToken)
```

The callback reads `client_id` from `R.raw.msal_config` and `tenant_id` from the JWT access token or the msal_config fallback via `getStoredTenantId()`.

If a new refresh token is issued in the response, `lastRefreshToken` is updated.

### Enrollment Notifications

The `IntuneMAMManager` registers for three notification types:

| Notification | Handler |
|---|---|
| `MAM_ENROLLMENT_RESULT` | Logs enrollment success/failure |
| `COMPLIANCE_STATUS` | Logs compliance status changes |
| `WIPE_USER_DATA` | Logs wipe request (should clear corporate data) |

---

## Key Files Reference

### Dart (Flutter) Files

| File | Purpose |
|---|---|
| `lib/main.dart` | App entry point |
| `lib/config/app_config.dart` | Client ID, Tenant ID, redirect URIs, scopes |
| `lib/screens/webview_login_screen.dart` | In-app WebView OAuth2 + PKCE login with dual-layer `msauth://` redirect interception |
| `lib/screens/login_screen.dart` | Login UI with sign-in button, error display |
| `lib/screens/home_screen.dart` | Post-login: site listing, OneDrive, search |
| `lib/screens/file_browser_screen.dart` | SharePoint file/folder browser |
| `lib/screens/file_viewer_screen.dart` | File preview (WebView-based) |
| `lib/services/auth_service.dart` | Token exchange, refresh, MAM registration via Platform Channel |
| `lib/services/sharepoint_service.dart` | Microsoft Graph API calls for sites/files |

### Android (Kotlin) Files

| File | Purpose |
|---|---|
| `android/app/src/main/kotlin/.../MainActivity.kt` | Platform Channel handler, initializes `IntuneMAMManager` |
| `android/app/src/main/kotlin/.../IntuneMAMManager.kt` | MAM enrollment, MSAL init, auth callback with refresh token fallback |
| `android/app/src/main/res/raw/msal_config.json` | Native MSAL configuration |
| `android/app/src/main/AndroidManifest.xml` | MAMApplication, BrowserTabActivity, permissions |
| `android/app/build.gradle.kts` | Dependencies: Intune MAM SDK AAR, MSAL 5.+ |
| `android/app/libs/Microsoft.Intune.MAM.SDK.aar` | Intune MAM SDK v12.0.3 binary |

### Platform Channel Methods

Channel name: `com.example.intunedemo/intune_auth`

| Method | Direction | Parameters | Purpose |
|---|---|---|---|
| `registerAccount` | Dart → Kotlin | `{accessToken, refreshToken, username}` | Register for MAM enrollment with WebView-obtained tokens |
| `signIn` | Dart → Kotlin | `{scopes}` | Native MSAL interactive sign-in (alternative path) |
| `acquireTokenSilent` | Dart → Kotlin | `{scopes}` | Native MSAL silent token |
| `acquireTokenForScopes` | Dart → Kotlin | `{scopes}` | Get token for specific scopes |
| `signOut` | Dart → Kotlin | — | Unregister MAM + MSAL sign out |
| `getAccessToken` | Dart → Kotlin | — | Get last cached access token |

---

## iOS Integration (Planned)

### CocoaPods

**File**: `ios/Podfile`

```ruby
target 'Runner' do
  use_frameworks!
  pod 'IntuneMAMSwift', '~> 21.5'
end
```

### Info.plist

**File**: `ios/Runner/Info.plist`

```xml
<key>IntuneMAMSettings</key>
<dict>
    <key>ADALClientId</key>
    <string>YOUR_CLIENT_ID</string>
    <key>ADALRedirectUri</key>
    <string>msauth.com.example.intunedemo.sharepointViewer://auth</string>
    <key>ADALAuthority</key>
    <string>https://login.microsoftonline.com/YOUR_TENANT_ID</string>
    <key>AutoEnrollOnLaunch</key>
    <true/>
</dict>
```

### Keychain Sharing

Add keychain group: `$(AppIdentifierPrefix)com.microsoft.intune.mam-keychain`

---

## Azure Portal Configuration

### API Permissions (App Registration)

Required permissions with **admin consent**:

| API | Permission | Type |
|---|---|---|
| Microsoft Graph | `User.Read` | Delegated |
| Microsoft Graph | `Sites.Read.All` | Delegated |
| Microsoft Graph | `Files.Read.All` | Delegated |
| Microsoft Mobile Application Management | `DeviceManagementManagedApps.ReadWrite` | Delegated |

### Platform Configuration

| Platform | Redirect URI | Package / Bundle ID |
|---|---|---|
| Android | `msauth://com.example.intunedemo.sharepoint_viewer/YOUR_BASE64_SIGNATURE_HASH` | `com.example.intunedemo.sharepoint_viewer` |
| iOS | `msauth.com.example.intunedemo.sharepointViewer://auth` | `com.example.intunedemo.sharepointViewer` |

---

## Intune Admin Configuration

### Step 1: Upload App as LOB (Line of Business)

1. **Microsoft Intune admin center** → **Apps** → **All apps** → **Add**
2. App type: **Line-of-business app**
3. Upload the APK: `build/app/outputs/flutter-apk/app-debug.apk`
4. Set package ID: `com.example.intunedemo.sharepoint_viewer`
5. Assign to target user group

### Step 2: Create App Protection Policy

1. **Intune admin center** → **Apps** → **App protection policies** → **Create policy** → **Android**
2. **Apps** → **Custom apps** → Package: `com.example.intunedemo.sharepoint_viewer`
3. **Data protection**:
   - Restrict cut/copy/paste: **Policy managed apps**
   - Encrypt org data: **Yes**
   - Screen capture: **Block**
4. **Access requirements**:
   - PIN for access: **Yes**
   - Work or school account credentials: **Yes**
5. **Conditional launch**:
   - Max PIN attempts: **5** (Reset PIN)
   - Offline grace period: **720 min** (Block access)
   - Rooted devices: **Block access**
6. **Assignments** → Target user group

---

## Conditional Access Policy Setup

### Policy: Require App Protection Policy

In **Azure Portal → Microsoft Entra ID → Security → Conditional Access → Policies**:

| Setting | Value |
|---|---|
| **Name** | Require App Protection – SharePoint Viewer |
| **Users** | Pilot group (expand later) |
| **Cloud apps** | Microsoft Graph, SharePoint Online |
| **Conditions → Client apps** | Mobile apps and desktop clients |
| **Grant** | **Require app protection policy** |

### How It Works at Runtime

```
1. User opens app → signs in via in-app WebView (OAuth2 + PKCE)
2. Dart exchanges auth code for tokens (access_token, refresh_token, id_token)
3. Dart sends tokens + username to native layer via Platform Channel
4. Native IntuneMAMManager calls registerAccountForMAM(upn, aadId, tenantId)
5. MAM SDK calls acquireToken() callback for MAM service resource
   a. Tries native MSAL silent (tier 1)
   b. Falls back to HTTP refresh_token exchange (tier 2)
6. MAM SDK downloads App Protection Policy
7. Policy enforced: PIN, encryption, DLP restrictions
8. Conditional Access satisfied: app has active APP
9. SharePoint data access via Graph API succeeds
```

---

## Troubleshooting

### "Unreachable" Error After Login

**Cause**: WebView's `shouldOverrideUrlLoading` doesn't fire for server-side 302 redirects to custom schemes (`msauth://`) on some Android WebView versions. The WebView tries to load `msauth://...` as a URL and shows an "unreachable" page.

**Fix**: Intercept the redirect in **both** `shouldOverrideUrlLoading` and `onLoadStart`. A `_redirectHandled` flag prevents double-processing:

```dart
shouldOverrideUrlLoading: (controller, navigationAction) async {
  final url = navigationAction.request.url?.toString() ?? '';
  if (_tryHandleRedirect(url)) return NavigationActionPolicy.CANCEL;
  return NavigationActionPolicy.ALLOW;
},
onLoadStart: (controller, url) {
  final urlStr = url?.toString() ?? '';
  if (_tryHandleRedirect(urlStr)) {
    controller.stopLoading();
    return;
  }
  setState(() => _isLoading = true);
},
```

### MAM AUTHORIZATION_NEEDED Loop

**Cause**: The MAM SDK's `acquireToken()` callback returns null because native MSAL has no cached account (sign-in happened in Flutter WebView, not native MSAL). The SDK retries with exponential backoff (2min, 5min, 10min, etc.).

**Fix**: Pass the `refresh_token` from Dart to native via Platform Channel's `registerAccount` method. The MAM auth callback uses it as a fallback to acquire tokens via HTTP POST to the token endpoint when native MSAL silent fails.

### Redirect URI Mismatch

**Cause**: The authorize URL used a different redirect URI (e.g., `nativeclient`) than what's registered in Azure AD (`msauth://...`).

**Fix**: Use `AppConfig.androidRedirectUri` (`msauth://...`) consistently — in the authorize URL, token exchange, and WebView redirect interception.

### Build Error: R.string.msal_client_id_placeholder

**Cause**: Non-existent string resource referenced in Kotlin code.

**Fix**: Read `client_id` directly from `R.raw.msal_config` JSON file instead:

```kotlin
val configStream = activity.resources.openRawResource(R.raw.msal_config)
val configJson = configStream.bufferedReader().use { it.readText() }
val clientId = org.json.JSONObject(configJson).getString("client_id")
```

### Emulator Performance

**Renderer**: Use `--no-enable-impeller` flag with `flutter run` to use Skia renderer instead of Impeller on emulator for better performance.

**GPU**: Use `-gpu swiftshader_indirect` when launching the emulator for software rendering.

---

## Testing Strategy

### Phase 1: Basic Auth Flow ✅

- [x] App builds and deploys to emulator
- [x] WebView login screen appears inside the app (not Chrome)
- [x] User can enter email and password
- [x] OAuth2 + PKCE flow completes successfully
- [x] `msauth://` redirect intercepted without "unreachable" error
- [x] Token exchange succeeds (access_token, refresh_token, id_token)
- [x] Username extracted from id_token
- [x] User navigated to Home screen after login

### Phase 2: MAM Enrollment

- [ ] `registerAccountForMAM()` called after sign-in
- [ ] MAM auth callback acquires token via refresh_token fallback
- [ ] Enrollment result notification received (success)
- [ ] App visible in Intune admin center under "App protection status"

### Phase 3: App Protection Policy

- [ ] Create APP targeting the package name
- [ ] PIN prompt on app launch
- [ ] Copy/paste restricted to managed apps
- [ ] Screenshot blocking (Android)
- [ ] Selective wipe clears app data

### Phase 4: Conditional Access

- [ ] CA policy "Require app protection policy" enabled
- [ ] App satisfies CA requirement (has active APP)
- [ ] Unmanaged app blocked by CA policy
- [ ] Wipe → re-enrollment flow works

---

## References

- [Intune App SDK for Android — Developer Guide](https://learn.microsoft.com/en-us/mem/intune/developer/app-sdk-android-phase1)
- [Intune App SDK for iOS — Developer Guide](https://learn.microsoft.com/en-us/mem/intune/developer/app-sdk-ios-phase1)
- [Support App Protection CA (Android)](https://learn.microsoft.com/en-us/mem/intune/developer/app-sdk/android-phase-7#support-app-protection-ca)
- [Conditional Access — Require App Protection Policy](https://learn.microsoft.com/en-us/azure/active-directory/conditional-access/howto-policy-approved-app-or-app-protection)
- [Intune SDK Android Releases](https://github.com/microsoftconnect/ms-intune-app-sdk-android/releases)
- [Intune SDK iOS Releases](https://github.com/microsoftconnect/ms-intune-app-sdk-ios/releases)
- [MSAL Android](https://github.com/AzureAD/microsoft-authentication-library-for-android)
