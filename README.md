# SharePoint Viewer — Flutter Mobile App with Intune MAM SDK

A Flutter mobile app (Android + iOS) that authenticates with a **Microsoft Work Account** via OAuth2 + PKCE, browses SharePoint / OneDrive for Business files through the Microsoft Graph API, opens documents in-app using a WebView, and integrates the **Microsoft Intune App SDK** for Mobile Application Management (MAM).

## Features

- Sign in with Microsoft Work Account (Azure AD / Entra ID) — in-app WebView (no external browser)
- Browse OneDrive for Business / SharePoint files and folders
- Open and view files directly within the app (WebView)
- Pull-to-refresh file listing
- Token auto-refresh via refresh token grant
- **Intune MAM SDK integration** — App Protection Policies, Conditional Access, DLP
- Platform Channel bridge between Flutter and native Android Intune SDK

## Architecture

```
lib/
├── main.dart                       # App entry point
├── config/
│   └── app_config.dart             # Azure AD client IDs, scopes, redirect URIs
├── screens/
│   ├── login_screen.dart           # Microsoft sign-in screen
│   ├── webview_login_screen.dart   # In-app WebView OAuth2 + PKCE login
│   ├── home_screen.dart            # Post-login: sites, OneDrive, search
│   ├── file_browser_screen.dart    # File/folder listing (Graph API)
│   └── file_viewer_screen.dart     # In-app document viewer (InAppWebView)
└── services/
    ├── auth_service.dart           # Token exchange, refresh, MAM registration
    └── sharepoint_service.dart     # Microsoft Graph API client

android/app/src/main/kotlin/.../
├── MainActivity.kt                 # Platform Channel handler
└── IntuneMAMManager.kt             # MAM enrollment, MSAL init, auth callback
```

## Prerequisites

| Tool | Version |
|---|---|
| Flutter | 3.29+ (tested with 3.29.3) |
| Dart | 3.7+ |
| Android Studio / SDK | compileSdk 34+, minSdk 28 |
| Xcode | 15+ (for iOS, macOS only) |

### Required Licenses & Apps

- **Intune license** — user must have M365 E3/E5 or EMS E3/E5
- **Company Portal** — must be installed on Android device for policy delivery
- **Admin consent** — for Graph API permissions

---

## Quick Start

### 1. Azure AD App Registration

1. Go to [Azure Portal → App registrations](https://portal.azure.com/#blade/Microsoft_AAD_RegisteredApps/ApplicationsListBlade) and create a **New registration**.
2. Set **Supported account types** to *Accounts in this organizational directory only* (single tenant).
3. Note down the **Application (client) ID** and **Directory (tenant) ID**.

#### Add Android Platform

1. In the app registration → **Authentication → Add a platform → Android**.
2. Package name: `YOUR_ANDROID_PACKAGE_NAME` (must match `APP_PACKAGE_NAME` in `android/local.properties`)
3. Generate a signature hash:
   ```bash
   # Debug key
   keytool -exportcert -alias androiddebugkey -keystore ~/.android/debug.keystore \
     -storepass android -keypass android | openssl sha1 -binary | openssl base64
   ```
4. Note the generated **Redirect URI** (format: `msauth://<package>/<hash>`).

#### Add iOS Platform

1. In the app registration → **Authentication → Add a platform → iOS / macOS**.
2. Bundle ID: `YOUR_IOS_BUNDLE_ID` (must match `IOS_BUNDLE_ID` in `ios/Flutter/IntuneSecrets.xcconfig`)

#### Add API Permissions

Add these **Delegated** permissions under **Microsoft Graph**:

- `User.Read`
- `Sites.Read.All`
- `Files.Read.All`

Click **Grant admin consent** if required by your organization.

### 2. Download the Intune MAM SDK

The Intune MAM SDK AAR is **not included** in the repository (it is gitignored).

1. Download the latest Intune App SDK for Android from the [Microsoft Intune GitHub releases](https://github.com/microsoftconnect/ms-intune-app-sdk-android/releases)
2. Copy `Microsoft.Intune.MAM.SDK.aar` to `android/app/libs/`
3. Create the `libs` directory if it doesn't exist:
   ```bash
   mkdir -p android/app/libs
   cp /path/to/Microsoft.Intune.MAM.SDK.aar android/app/libs/
   ```

### 3. Configure the App

The repository ships with `.example` template files. Copy them and fill in your Azure AD values:

```bash
# Required — copy the example config files:
cp lib/config/app_config.example.dart  lib/config/app_config.dart
cp assets/msal_config.example.json     assets/msal_config.json
cp msal_config.android.example.json    android/app/src/main/res/raw/msal_config.json
cp android/local.properties.example    android/local.properties
cp ios/Flutter/IntuneSecrets.xcconfig.example ios/Flutter/IntuneSecrets.xcconfig
```

Then replace every `YOUR_*` placeholder in the copied files:

| Placeholder | Value | Where to find it |
|---|---|---|
| `YOUR_CLIENT_ID` | Application (client) ID | Azure Portal → App registrations |
| `YOUR_TENANT_ID` | Directory (tenant) ID | Azure Portal → App registrations |
| `YOUR_ANDROID_PACKAGE_NAME` | Android application package name (e.g. `com.example.intunedemo.sharepoint_viewer`) | Android app ID / Azure app registration Android platform |
| `YOUR_IOS_BUNDLE_ID` | iOS bundle identifier (e.g. `com.example.intunedemo.sharepointViewer`) | iOS app ID / Azure app registration iOS platform |
| `YOUR_BASE64_SIGNATURE_HASH` | Signature hash from `keytool` output (`TZ7Y...=`). Use URL-encoded form (`%3D`) only where specified. | Output of `keytool … \| openssl base64` |
| `YOUR_ANDROID_SDK_PATH` | Absolute Android SDK path | Local machine SDK installation path |

#### a) `lib/config/app_config.dart`

```dart
static const String clientId = 'YOUR_CLIENT_ID';       // Application (client) ID
static const String tenantId = 'YOUR_TENANT_ID';       // Directory (tenant) ID
static const String androidRedirectUri =
    'msauth://YOUR_ANDROID_PACKAGE_NAME/YOUR_BASE64_SIGNATURE_HASH';
```

#### b) `assets/msal_config.json`

Replace `YOUR_CLIENT_ID`, `YOUR_TENANT_ID`, and `YOUR_BASE64_SIGNATURE_HASH` (URL-encoded in the redirect URI, e.g., `=` becomes `%3D`).

#### c) `android/app/src/main/res/raw/msal_config.json`

Same replacements as above. This file is used by the native MSAL SDK.

#### d) `android/local.properties`

Replace placeholders in your copied `android/local.properties` file:

```properties
sdk.dir=YOUR_ANDROID_SDK_PATH
APP_PACKAGE_NAME=YOUR_ANDROID_PACKAGE_NAME
MSAL_REDIRECT_SIGNATURE_HASH=YOUR_BASE64_SIGNATURE_HASH
```

The manifest reads this via Gradle placeholders. **Do NOT URL-encode** this hash (use `=` not `%3D`).

Resulting manifest values are:

```xml
<data
    android:host="${applicationId}"
    android:path="/${msalRedirectSignatureHash}"
    android:scheme="msauth" />
```

#### e) `ios/Flutter/IntuneSecrets.xcconfig`

Replace `YOUR_IOS_BUNDLE_ID`, `YOUR_CLIENT_ID`, and `YOUR_TENANT_ID` in `ios/Flutter/IntuneSecrets.xcconfig`.
`ios/Runner/Info.plist` now reads these values from build settings and should remain committed without real IDs.

### 4. iOS Setup (macOS only)

Open `ios/Runner.xcworkspace` in Xcode, go to the Runner target → **Signing & Capabilities**, and add the **Keychain Sharing** capability with the group: `com.microsoft.adalcache`.

### 5. Build and Run

```bash
# Get dependencies
flutter pub get

# Run on Android emulator (Skia renderer recommended for emulators)
flutter run -d android --no-enable-impeller

# Run on iOS (macOS only)
cd ios && pod install && cd ..
flutter run -d ios
```

---

## Configuration Files Summary

| Example File (committed) | Actual File (gitignored) | Placeholders to Replace |
|---|---|---|
| `lib/config/app_config.example.dart` | `lib/config/app_config.dart` | `YOUR_CLIENT_ID`, `YOUR_TENANT_ID`, `YOUR_ANDROID_PACKAGE_NAME`, `YOUR_IOS_BUNDLE_ID`, `YOUR_BASE64_SIGNATURE_HASH` |
| `assets/msal_config.example.json` | `assets/msal_config.json` | `YOUR_CLIENT_ID`, `YOUR_TENANT_ID`, `YOUR_ANDROID_PACKAGE_NAME`, `YOUR_BASE64_SIGNATURE_HASH` |
| `msal_config.android.example.json` (project root) | `android/.../res/raw/msal_config.json` | `YOUR_CLIENT_ID`, `YOUR_TENANT_ID`, `YOUR_ANDROID_PACKAGE_NAME`, `YOUR_BASE64_SIGNATURE_HASH` |
| `android/local.properties.example` | `android/local.properties` | `YOUR_ANDROID_SDK_PATH`, `YOUR_ANDROID_PACKAGE_NAME`, `YOUR_BASE64_SIGNATURE_HASH` |
| `ios/Flutter/IntuneSecrets.xcconfig.example` | `ios/Flutter/IntuneSecrets.xcconfig` | `YOUR_IOS_BUNDLE_ID`, `YOUR_CLIENT_ID`, `YOUR_TENANT_ID` |

---

## Packages Used

| Package | Version | Purpose |
|---|---|---|
| [flutter_inappwebview](https://pub.dev/packages/flutter_inappwebview) | 6.1.5 | In-app WebView for OAuth2 login and file viewing |
| [http](https://pub.dev/packages/http) | ^1.2.0 | HTTP client for token exchange and Graph API calls |
| [crypto](https://pub.dev/packages/crypto) | ^3.0.3 | SHA-256 for PKCE code challenge |

### Native Android Dependencies

| Dependency | Version | Source |
|---|---|---|
| Intune MAM SDK | 12.0.3+ | Local AAR in `android/app/libs/` ([download](https://github.com/microsoftconnect/ms-intune-app-sdk-android/releases)) |
| MSAL Android | 5.+ | Maven: `com.microsoft.identity.client:msal` |

---

## Intune Admin Setup

After the app is deployed, the Intune admin needs to:

1. **Upload the APK as a Line-of-Business app** in Microsoft Intune admin center → Apps → All apps → Add
2. **Create an App Protection Policy** targeting your configured Android package (`YOUR_ANDROID_PACKAGE_NAME`)
3. **Optionally create a Conditional Access policy** requiring App Protection Policy for SharePoint / Graph access

See [INTUNE_SDK_INTEGRATION.md](INTUNE_SDK_INTEGRATION.md) for detailed Intune configuration steps.

---

## Additional Documentation

- [INTUNE_SDK_INTEGRATION.md](INTUNE_SDK_INTEGRATION.md) — Detailed MAM SDK integration architecture, auth flow, MAM enrollment, troubleshooting
- [INTUNE_SDK_IMPLEMENTATION.md](INTUNE_SDK_IMPLEMENTATION.md) — Step-by-step implementation changes from the base app

---

## Troubleshooting

- **"Unreachable" error after login**: The WebView's redirect interception uses a dual-layer approach. If you still see this, ensure `webview_login_screen.dart` has both `shouldOverrideUrlLoading` and `onLoadStart` interceptors.
- **"No accounts found"**: Ensure you have granted admin consent for the API permissions in Azure Portal.
- **Android build fails**: Verify the Intune MAM SDK AAR is in `android/app/libs/` and the MSAL Maven repository is in `android/build.gradle.kts`.
- **iOS pod install fails**: Run `cd ios && pod repo update && pod install`.
- **Token errors**: Double-check that `clientId`, `tenantId`, redirect URIs, and signature hashes are all correct and match the Azure Portal configuration.
- **MAM enrollment fails**: Ensure the user has an Intune license and Company Portal is installed on the device.
- **Emulator performance**: Use `--no-enable-impeller` flag and launch the emulator with `-gpu swiftshader_indirect`.

