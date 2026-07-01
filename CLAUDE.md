# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Install dependencies
flutter pub get

# Run on Android (use Skia renderer on emulators)
flutter run -d android --no-enable-impeller

# Run on iOS (macOS only — install pods first)
cd ios && pod install && cd ..
flutter run -d ios

# Run tests
flutter test

# Analyze code
flutter analyze
```

## Setup Before Building

Several config files are gitignored and must be created from `.example` templates:

```bash
cp lib/config/app_config.example.dart  lib/config/app_config.dart
cp assets/msal_config.example.json     assets/msal_config.json
cp msal_config.android.example.json    android/app/src/main/res/raw/msal_config.json
cp android/local.properties.example   android/local.properties
cp ios/Flutter/IntuneSecrets.xcconfig.example ios/Flutter/IntuneSecrets.xcconfig
```

The Intune MAM SDK AAR is also not included — download from [GitHub releases](https://github.com/microsoftconnect/ms-intune-app-sdk-android/releases) and place at `android/app/libs/Microsoft.Intune.MAM.SDK.aar`.

## Architecture

### Flutter layer (`lib/`)

- **`config/app_config.dart`** — Azure AD client ID, tenant ID, redirect URIs, OAuth scopes
- **`services/auth_service.dart`** — OAuth2 + PKCE token exchange, silent refresh via `RefreshToken` grant, MAM registration trigger. Communicates with native side over `MethodChannel('com.example.intunedemo/intune_auth')`.
- **`services/sharepoint_service.dart`** — Microsoft Graph API calls (drives, files, download URLs)
- **`screens/webview_login_screen.dart`** — In-app WebView OAuth2 flow; intercepts the MSAL redirect URI in both `shouldOverrideUrlLoading` and `onLoadStart` to extract the auth code
- **`screens/`** — `login_screen.dart`, `home_screen.dart`, `file_browser_screen.dart`, `file_viewer_screen.dart`

### Native Android layer

- **`MainActivity.kt`** — Registers the `MethodChannel` and dispatches calls to `IntuneMAMManager`
- **`IntuneMAMManager.kt`** — Wraps the Intune MAM SDK: MSAL initialization, MAM enrollment, auth callbacks, silent token acquisition

### Auth flow

1. `WebViewLoginScreen` performs OAuth2 Authorization Code + PKCE (in-app WebView, no external browser)
2. `AuthService` exchanges the code for tokens via HTTP POST to the token endpoint
3. `AuthService` calls the native channel to register the account with the Intune MAM SDK
4. MAM enrollment happens asynchronously on the native side; subsequent silent tokens can be fetched via the native channel

### Platform channel contract

Method name: `registerForMAM` — payload: `{ upn, aadId, tenantId, authorityURL }`  
Method name: `getMAMToken` — returns an access token from the native MSAL cache

## Key Notes

- `android/local.properties` drives Gradle manifest placeholders for the MSAL redirect URI scheme — the signature hash must **not** be URL-encoded here (use `=`, not `%3D`)
- In `assets/msal_config.json` (used by the Flutter HTTP path) the hash **must** be URL-encoded in the redirect URI
- iOS Keychain Sharing capability must be added in Xcode with group `com.microsoft.adalcache`
- Detailed MAM SDK integration notes: [INTUNE_SDK_INTEGRATION.md](INTUNE_SDK_INTEGRATION.md)
