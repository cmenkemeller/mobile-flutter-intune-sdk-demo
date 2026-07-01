# flutter_ms_intune

Flutter plugin for Microsoft Intune MAM SDK — MSAL authentication and MAM enrollment for Android and iOS.

---

## Quick Start

Call `FlutterMsIntune.initialize()` once at app startup before any other method:

```dart
// lib/main.dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FlutterMsIntune.initialize(AuthConfiguration(
    clientId:           'YOUR_CLIENT_ID',
    tenantId:           'YOUR_TENANT_ID',
    androidRedirectUri: 'msauth://com.example.app/YOUR_BASE64_HASH',
    iosRedirectUri:     'msauth.com.example.app://auth',
  ));

  runApp(const MyApp());
}
```

---

## Dart API

```dart
import 'package:flutter_ms_intune/flutter_ms_intune.dart';

// Register an account obtained from a Flutter WebView OAuth2/PKCE flow
await FlutterMsIntune.registerAccount(
  accessToken: accessToken,
  refreshToken: refreshToken,  // required for the MAM service callback
  username: upn,
);

// Native MSAL interactive sign-in
final IntuneAuthResult r = await FlutterMsIntune.signIn(scopes);
// r.accessToken, r.expiresOn, r.username

// Silent token — throws IntuneException('UI_REQUIRED') if interaction needed
final IntuneAuthResult r = await FlutterMsIntune.acquireTokenSilent(scopes);

// Silent with interactive fallback
final IntuneAuthResult r = await FlutterMsIntune.acquireTokenForScopes(scopes);

await FlutterMsIntune.signOut();

final String? token = await FlutterMsIntune.getAccessToken();
```

All methods throw `IntuneException(code, message)` on failure. See [Error Codes](#error-codes).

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

The AAR is not published to Maven Central and must be added **to the host app** (the Flutter
app that depends on this plugin), not to this plugin package itself.

Download `Microsoft.Intune.MAM.SDK.aar` from the
[Intune App SDK for Android releases](https://github.com/microsoftconnect/ms-intune-app-sdk-android/releases)
and place it in your **host app** at:

```
<your_flutter_app>/android/app/libs/Microsoft.Intune.MAM.SDK.aar
```

> **Why the host app?** This plugin's `build.gradle.kts` references the AAR as `compileOnly`
> using `rootProject.file("app/libs")`, which resolves to the host app's `android/app/libs/`
> at build time. `compileOnly` makes the SDK classes available for the plugin to compile
> against, but does not bundle the AAR into the plugin — the host app must include it at
> runtime via its own `implementation` declaration (see step 2).

### 2. Add the AAR as a runtime dependency in the host app

In your Flutter app's `android/app/build.gradle.kts`:

```kotlin
dependencies {
    implementation(files("libs/Microsoft.Intune.MAM.SDK.aar"))
}
```

### 3. Configure AndroidManifest.xml

In `android/app/src/main/AndroidManifest.xml`:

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

### 4. Add the Microsoft Surface Duo SDK Maven repository

MSAL's `common` dependency transitively requires `com.microsoft.device.display:display-mask`,
which is not published to Maven Central or Google's Maven. Add this repository in your host
app's `android/settings.gradle.kts` (`pluginManagement.repositories`) **and**
`android/build.gradle.kts` (`allprojects.repositories`):

```kotlin
maven { url = uri("https://pkgs.dev.azure.com/MicrosoftDeviceSDK/DuoSDK-Public/_packaging/Duo-SDK-Feed/maven/v1") }
```

Without this, `assembleDebug` fails with `Could not find com.microsoft.device.display:display-mask:0.3.0`.

### 5. Configure local.properties

`android/local.properties`:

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

Use the raw base64 value here (with `=`). In `androidRedirectUri` passed to
`AuthConfiguration`, URL-encode it (`=` → `%3D`).

> **No `msal_config.json` file is needed.** The plugin builds the MSAL config from the
> `AuthConfiguration` values at runtime and writes it to the app's cache directory.

---

## iOS Setup

### 1. Pods are declared automatically

`MSAL (~> 1.3)` and `IntuneMAMSwift (~> 20.9)` are declared in the plugin's podspec —
no changes to the host app's `Podfile` are needed. Run `pod install` after adding the plugin.

### 2. Configure Info.plist

**MSAL redirect URL scheme:**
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

**Broker query schemes:**
```xml
<key>LSApplicationQueriesSchemes</key>
<array>
    <string>msauthv2</string>
    <string>msauthv3</string>
</array>
```

**Intune MAM Settings** (read directly by the `IntuneMAMSwift` SDK at startup):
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

### 3. Add Keychain Sharing capability

In Xcode → Runner target → **Signing & Capabilities** → **Keychain Sharing**. Add:

```xml
<key>keychain-access-groups</key>
<array>
    <string>$(AppIdentifierPrefix)com.microsoft.adalcache</string>
    <string>$(AppIdentifierPrefix)com.microsoft.intune.mam-keychain</string>
</array>
```

### 4. MSAL URL handling

The plugin registers as a `FlutterApplicationLifeCycleDelegate` and automatically intercepts
the MSAL redirect in `application(_:open:url:options:)`. No changes to `AppDelegate.swift`
are needed.

---

## Error Codes

| Code | Cause |
|---|---|
| `NOT_INITIALIZED` | `initialize()` not called yet, or activity not attached |
| `NO_ACCOUNT` | No signed-in MSAL account in cache |
| `UI_REQUIRED` | Silent token failed; call `signIn()` |
| `AUTH_ERROR` | MSAL returned an error |
| `USER_CANCELLED` | User dismissed the auth UI |
| `SIGNOUT_ERROR` | MSAL sign-out failed (account state is still cleared) |
| `INVALID_ARGS` | `registerAccount` called without `accessToken` or `username` |
