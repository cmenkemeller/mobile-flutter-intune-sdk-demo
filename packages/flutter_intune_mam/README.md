# flutter_intune_mam

Flutter plugin that bridges the Microsoft Intune MAM SDK and MSAL for Android and iOS via a platform channel. It handles MAM enrollment, MSAL token acquisition, and the MAM service authentication callback.

---

## Quick Start

Call `FlutterIntuneMAM.initialize()` once at startup — before any other plugin method:

```dart
// lib/main.dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FlutterIntuneMAM.initialize(AuthConfiguration(
    clientId: 'YOUR_CLIENT_ID',
    tenantId: 'YOUR_TENANT_ID',
    androidRedirectUri: 'msauth://com.example.app/YOUR_BASE64_HASH',
    iosRedirectUri:     'msauth.com.example.app://auth',
  ));

  runApp(const MyApp());
}
```

`initialize()` configures the native MSAL client from these values directly — no `msal_config.json` file required.

---

## Dart API

```dart
// Register an account obtained from a Flutter WebView OAuth2/PKCE flow
await FlutterIntuneMAM.registerAccount(
  accessToken: accessToken,
  refreshToken: refreshToken,  // pass this — required for the MAM service callback
  username: upn,
);

// Native MSAL interactive sign-in (system WebView / ASWebAuthenticationSession)
final IntuneAuthResult r = await FlutterIntuneMAM.signIn(scopes);
print(r.accessToken);  // String
print(r.expiresOn);    // DateTime
print(r.username);     // String (UPN)

// Silent token — throws IntuneMAMException('UI_REQUIRED') if interaction needed
final IntuneAuthResult r = await FlutterIntuneMAM.acquireTokenSilent(scopes);

// Silent with interactive fallback
final IntuneAuthResult r = await FlutterIntuneMAM.acquireTokenForScopes(scopes);

await FlutterIntuneMAM.signOut();

final String? token = await FlutterIntuneMAM.getAccessToken();
```

All methods throw `IntuneMAMException(code, message)` on failure (see [Error Codes](#error-codes)).

---

## AuthConfiguration

| Field | Type | Required | Notes |
|---|---|---|---|
| `clientId` | String | ✅ | Azure AD Application (client) ID |
| `tenantId` | String | ✅ | Azure AD Directory (tenant) ID |
| `androidRedirectUri` | String | ✅ | `msauth://<packageName>/<base64Hash>` |
| `iosRedirectUri` | String | ✅ | `msauth.<bundleId>://auth` |
| `authority` | String? | — | Defaults to `https://login.microsoftonline.com/<tenantId>` |

---

## Android Setup

### 1. Download the Intune MAM SDK AAR

The AAR is not on Maven Central. Download `Microsoft.Intune.MAM.SDK.aar` from the
[Intune App SDK for Android releases](https://github.com/microsoftconnect/ms-intune-app-sdk-android/releases)
and place it at:

```
android/app/libs/Microsoft.Intune.MAM.SDK.aar
```

### 2. Add it as a runtime dependency

The plugin references the AAR as `compileOnly` so the plugin code compiles. The host app must
include it for runtime. In `android/app/build.gradle.kts`:

```kotlin
dependencies {
    implementation(files("libs/Microsoft.Intune.MAM.SDK.aar"))
}
```

### 3. Configure AndroidManifest.xml

Three changes are required in `android/app/src/main/AndroidManifest.xml`:

**a) Set the application class to MAMApplication:**
```xml
<application
    android:name="com.microsoft.intune.mam.client.app.MAMApplication"
    android:fullBackupContent="false"
    android:allowBackup="false"
    ...>
```

**b) Register BrowserTabActivity for the MSAL redirect:**
```xml
<activity android:name="com.microsoft.identity.client.BrowserTabActivity">
    <intent-filter>
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data
            android:host="${applicationId}"
            android:path="/${msalRedirectSignatureHash}"
            android:scheme="msauth" />
    </intent-filter>
</activity>
```

The `${msalRedirectSignatureHash}` placeholder is filled from `android/local.properties`.

### 4. Configure local.properties

```properties
sdk.dir=/path/to/Android/sdk
APP_PACKAGE_NAME=com.example.yourapp
MSAL_REDIRECT_SIGNATURE_HASH=YOUR_BASE64_SIGNATURE_HASH
```

Generate the signature hash:
```bash
keytool -exportcert -alias androiddebugkey -keystore ~/.android/debug.keystore \
  -storepass android -keypass android | openssl sha1 -binary | openssl base64
```

Use the raw base64 value in `local.properties` (with `=`).
In `androidRedirectUri` passed to `AuthConfiguration`, URL-encode it (`=` → `%3D`).

> **No `msal_config.json` file is needed.** The plugin builds the MSAL config from the
> `AuthConfiguration` values passed at runtime and writes it to a temp file in the app's cache dir.

---

## iOS Setup

### 1. Pods are declared automatically

`MSAL (~> 1.3)` and `IntuneMAMSwift (~> 20.9)` are declared as dependencies in the plugin's
podspec — no changes to the host app's `Podfile` are needed. Run `pod install` after adding
the plugin.

### 2. Configure Info.plist

**MSAL redirect URL scheme** — required for the auth redirect:
```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>msauth.$(PRODUCT_BUNDLE_IDENTIFIER)</string>
        </array>
    </dict>
</array>
```

**Broker query schemes** — required for Company Portal / Authenticator:
```xml
<key>LSApplicationQueriesSchemes</key>
<array>
    <string>msauthv2</string>
    <string>msauthv3</string>
</array>
```

**Intune MAM Settings** — required for MAM enrollment (read directly by the `IntuneMAMSwift` SDK):
```xml
<key>IntuneMAMSettings</key>
<dict>
    <key>ADALClientId</key>
    <string>$(INTUNE_MAM_CLIENT_ID)</string>
    <key>ADALRedirectUri</key>
    <string>msauth.$(PRODUCT_BUNDLE_IDENTIFIER)://auth</string>
    <key>ADALAuthority</key>
    <string>https://login.microsoftonline.com/$(INTUNE_MAM_TENANT_ID)</string>
    <key>AutoEnrollOnLaunch</key>
    <true/>
</dict>
```

The build variables `INTUNE_MAM_CLIENT_ID` and `INTUNE_MAM_TENANT_ID` are set in
`ios/Flutter/IntuneSecrets.xcconfig` (gitignored — copy from `IntuneSecrets.xcconfig.example`).

> The plugin's MSAL client is configured programmatically from the `AuthConfiguration` values
> passed to `initialize()` — no JSON config file is read on iOS.

### 3. Add Keychain Sharing capability

In Xcode → Runner target → **Signing & Capabilities** → **+ Capability** → **Keychain Sharing**.
Add both groups:

```xml
<!-- ios/Runner/Runner.entitlements -->
<key>keychain-access-groups</key>
<array>
    <string>$(AppIdentifierPrefix)com.microsoft.adalcache</string>
    <string>$(AppIdentifierPrefix)com.microsoft.intune.mam-keychain</string>
</array>
```

### 4. MSAL URL handling

The plugin registers as a `FlutterApplicationLifeCycleDelegate` so it automatically intercepts
the MSAL redirect in `application(_:open:url:options:)`. No changes to `AppDelegate.swift`
are required.

---

## Channel Reference

Channel name: `flutter_intune_mam/channel`

| Method | Args | Returns | Notes |
|---|---|---|---|
| `initialize` | `{clientId, tenantId, androidRedirectUri, iosRedirectUri, authority?}` | `null` | Must be called first |
| `signIn` | `{scopes}` | `{accessToken, expiresOn, username}` | Interactive; clears stale cached account first |
| `acquireTokenSilent` | `{scopes}` | `{accessToken, expiresOn, username}` | Throws `UI_REQUIRED` if interaction needed |
| `acquireTokenForScopes` | `{scopes}` | `{accessToken, expiresOn, username}` | Silent with interactive fallback |
| `signOut` | — | `null` | Unregisters MAM + clears MSAL cache |
| `getAccessToken` | — | `String?` | Last cached token from memory |
| `registerAccount` | `{accessToken, refreshToken?, username}` | `null` | MAM enrollment for WebView OAuth2 flow; no-op on iOS |

### MAM Service Authentication Callback (Android)

When the Intune SDK needs a token for its own service calls (policy download, compliance
reporting), it invokes `MAMServiceAuthenticationCallback.acquireToken()`. The plugin handles
this with a two-tier strategy:

1. **Native MSAL silent** — if a native MSAL account is cached (sign-in via `signIn()`)
2. **Refresh token HTTP fallback** — uses the `refreshToken` from `registerAccount()` to POST
   directly to the token endpoint. This is the common path when sign-in happened in a Flutter
   WebView and the native MSAL cache is empty.

Always pass `refreshToken` to `registerAccount()` to ensure the MAM service callback works.

---

## Error Codes

| Code | Cause |
|---|---|
| `NOT_INITIALIZED` | `initialize()` not called yet, or the activity is not attached |
| `NO_ACCOUNT` | No signed-in MSAL account in cache |
| `UI_REQUIRED` | Silent token failed; call `signIn()` |
| `AUTH_ERROR` | MSAL returned an error |
| `USER_CANCELLED` | User dismissed the auth UI |
| `SIGNOUT_ERROR` | MSAL sign-out failed (account state is still cleared) |
| `INVALID_ARGS` | `registerAccount` called without `accessToken` or `username` |
