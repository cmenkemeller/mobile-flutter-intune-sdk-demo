# Intune SDK Implementation — SharePoint Viewer Flutter App

This document describes all changes made to integrate the **Microsoft Intune App SDK** into the Flutter SharePoint Viewer app, enabling Mobile Application Management (MAM), App Protection Policies, and Conditional Access support.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Files Created](#files-created)
- [Files Modified](#files-modified)
- [Android Changes](#android-changes)
- [iOS Changes](#ios-changes)
- [Flutter / Dart Changes](#flutter--dart-changes)
- [MSAL Configuration Changes](#msal-configuration-changes)
- [How MAM Enrollment Works](#how-mam-enrollment-works)
- [Azure Portal Prerequisites](#azure-portal-prerequisites)
- [Testing Checklist](#testing-checklist)

---

## Architecture Overview

The Intune App SDK is native-only (Android: Kotlin, iOS: Swift). Since this is a Flutter app, we use **Platform Channels** to bridge Flutter ↔ native Intune-wrapped MSAL authentication.

```
┌──────────────────────────────────────────────────────┐
│                    Flutter (Dart)                      │
│  ┌─────────────────────────────────────────────────┐  │
│  │  auth_service.dart                              │  │
│  │  MethodChannel: com.example.intunedemo/         │  │
│  │                  intune_auth                     │  │
│  └────────────────────────┬────────────────────────┘  │
│                           │                           │
├───────────────────────────┼───────────────────────────┤
│     Android (Kotlin)      │       iOS (Swift)         │
│  ┌────────────────────┐   │  ┌─────────────────────┐  │
│  │ IntuneMAMManager   │   │  │ IntuneAuthChannel   │  │
│  │ + MAM Build Plugin │   │  │ + IntuneMAMSwift    │  │
│  │ + MSAL 5.x         │   │  │ + MSAL (bundled)    │  │
│  └────────────────────┘   │  └─────────────────────┘  │
└───────────────────────────┴───────────────────────────┘
```

**Key change:** The `msal_auth` Flutter package was **removed** and replaced with native Platform Channel calls. This avoids duplicate MSAL library conflicts — the Intune SDK bundles its own MSAL and wraps it for MAM policy enforcement.

---

## Files Created

| File | Purpose |
|---|---|
| `android/app/src/main/kotlin/.../IntuneMAMManager.kt` | Native Android MAM manager — handles MSAL auth, MAM enrollment, compliance/wipe notifications, and the `MAMServiceAuthenticationCallback` |
| `ios/Runner/IntuneAuthChannel.swift` | Native iOS Platform Channel handler — MSAL auth with IntuneMAM enrollment delegate |
| `ios/Podfile` | CocoaPods config adding `IntuneMAMSwift` pod for iOS |
| `INTUNE_SDK_IMPLEMENTATION.md` | This file |

---

## Files Modified

| File | What Changed |
|---|---|
| `android/settings.gradle.kts` | Added `com.microsoft.intune.mam` build plugin (v10.5.0) |
| `android/app/build.gradle.kts` | Added MAM plugin, raised `minSdk` 21→28, added Intune SDK + MSAL dependencies |
| `android/app/src/main/AndroidManifest.xml` | Added `android:fullBackupContent="false"` and `android:allowBackup="false"` to prevent corporate data leakage via backup |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Added Platform Channel wiring to IntuneMAMManager |
| `ios/Runner/AppDelegate.swift` | Added `import IntuneMAMSwift`, instantiated `IntuneAuthChannel` |
| `ios/Runner/Info.plist` | Added `IntuneMAMSettings` dict (client ID, redirect URI, authority, auto-enroll) |
| `ios/Runner/Runner.entitlements` | Added `com.microsoft.intune.mam-keychain` keychain group |
| `assets/msal_config.json` | Enabled broker auth, changed auth agent to DEFAULT, added explicit client_id and redirect_uri |
| `pubspec.yaml` | Removed `msal_auth: ^3.3.0` dependency |
| `lib/services/auth_service.dart` | Replaced msal_auth calls with Platform Channel calls to native Intune-wrapped MSAL |
| `lib/screens/login_screen.dart` | Removed `msal_auth` import, updated exception handling to use `AuthException` |
| `lib/config/app_config.dart` | Removed `msalConfigPath` (no longer used) |

---

## Android Changes

### 1. Gradle Build Configuration

**`android/settings.gradle.kts`** — Added the MAM build plugin:
```kotlin
id("com.microsoft.intune.mam") version "10.5.0" apply false
```

**`android/app/build.gradle.kts`** — Three changes:
```kotlin
// 1. Apply the MAM build plugin (auto-rewrites bytecode)
id("com.microsoft.intune.mam")

// 2. Raise minSdk for App Protection Policy enforcement
minSdk = 28  // was 21

// 3. Add native dependencies
dependencies {
    implementation("com.microsoft.intune.mam:android-sdk:10.5.0")
    implementation("com.microsoft.identity.client:msal:5.+")
}
```

The **MAM Build Plugin** automatically rewrites Android framework classes at compile time:
- `Activity` → `MAMActivity`
- `Application` → `MAMApplication`  
- `WebViewClient` → `MAMWebViewClient`
- MSAL classes → MAM-wrapped equivalents

### 2. IntuneMAMManager.kt (New)

This is the core native Android integration. It:

- **Initializes MSAL** using the `msal_config.json` asset
- **Handles Flutter method calls** via Platform Channel (`signIn`, `acquireTokenSilent`, `acquireTokenForScopes`, `signOut`)
- **Registers for MAM** after successful sign-in via `MAMEnrollmentManager.registerAccountForMAM(upn, aadId, tenantId)`
- **Implements `MAMServiceAuthenticationCallback`** so the Intune SDK can acquire tokens for its own service calls (policy delivery, compliance reporting)
- **Registers notification receivers** for:
  - `MAM_ENROLLMENT_RESULT` — enrollment success/failure
  - `COMPLIANCE_STATUS` — CA compliance updates
  - `WIPE_USER_DATA` — selective wipe commands from admin

### 3. MainActivity.kt (Modified)

Wires the Platform Channel `com.example.intunedemo/intune_auth` to the `IntuneMAMManager`:

```kotlin
MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
    when (call.method) {
        "signIn" -> mamManager.signIn(result, scopes)
        "acquireTokenSilent" -> mamManager.acquireTokenSilent(result, scopes)
        "acquireTokenForScopes" -> mamManager.acquireTokenForScopes(result, scopes)
        "signOut" -> mamManager.signOut(result)
        "getAccessToken" -> result.success(mamManager.getAccessToken())
    }
}
```

### 4. AndroidManifest.xml (Modified)

Added backup restrictions to prevent corporate data leakage:
```xml
android:fullBackupContent="false"
android:allowBackup="false"
```

---

## iOS Changes

### 1. Podfile (New)

Created CocoaPods configuration targeting iOS 17.0+ with the Intune SDK:
```ruby
platform :ios, '17.0'
pod 'IntuneMAMSwift', '~> 20.9'
```

### 2. IntuneAuthChannel.swift (New)

iOS Platform Channel handler that:
- Initializes MSAL using the app's config
- Handles all auth method calls from Flutter
- Registers for MAM enrollment via `IntuneMAMEnrollmentManager.instance().registerAndEnrollAccount(upn)`
- Implements `IntuneMAMEnrollmentDelegate` for enrollment status callbacks
- On sign-out, calls `deRegisterAndUnenrollAccount`

Note: On iOS, the Intune SDK uses **method swizzling** to automatically intercept MSAL calls — no manual class replacement needed (unlike Android's bytecode rewriting).

### 3. AppDelegate.swift (Modified)

- Added `import IntuneMAMSwift`
- Instantiates `IntuneAuthChannel` in `application:didFinishLaunchingWithOptions:`

### 4. Info.plist (Modified)

Added `IntuneMAMSettings` dictionary:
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

### 5. Runner.entitlements (Modified)

Added MAM keychain access group:
```xml
<string>$(AppIdentifierPrefix)com.microsoft.intune.mam-keychain</string>
```

---

## Flutter / Dart Changes

### auth_service.dart (Rewritten)

**Before:** Used the `msal_auth` Flutter package directly.  
**After:** Uses `MethodChannel('com.example.intunedemo/intune_auth')` to call into native Intune-wrapped MSAL.

Platform Channel methods:
| Method | Description |
|---|---|
| `signIn` | Interactive auth with MAM enrollment on success |
| `acquireTokenSilent` | Silent token refresh; returns `UI_REQUIRED` error if interaction needed |
| `acquireTokenForScopes` | Token for arbitrary scopes (e.g., SharePoint); tries silent then interactive |
| `signOut` | Sign out + MAM unenrollment |
| `getAccessToken` | Returns cached token (synchronous) |

New `AuthException` class replaces `MsalException` for error handling.

### login_screen.dart (Modified)

- Removed `import 'package:msal_auth/msal_auth.dart'`
- Changed `MsalException` catch to `AuthException`

### pubspec.yaml (Modified)

- Removed `msal_auth: ^3.3.0` — replaced by native Platform Channel auth

### app_config.dart (Modified)

- Removed `msalConfigPath` constant (no longer needed — native code reads config directly)

---

## MSAL Configuration Changes

**`assets/msal_config.json`** was updated for broker authentication:

| Setting | Before | After | Why |
|---|---|---|---|
| `client_id` | *(absent)* | `YOUR_CLIENT_ID` | Explicit client ID required by native MSAL init |
| `broker_redirect_uri_registered` | `false` | `true` | Enables Company Portal / Authenticator broker |
| `authorization_user_agent` | `WEBVIEW` | `DEFAULT` | Lets MSAL auto-select: broker → system browser → WebView |
| `redirect_uri` | *(absent)* | `msauth://...` | Explicit redirect URI |

Broker auth is **required** for:
- Intune MAM enrollment
- App Protection Conditional Access
- Single Sign-On across managed apps

---

## How MAM Enrollment Works

```
1. User opens app → taps "Sign In"
2. Flutter calls native signIn() via Platform Channel
3. Native MSAL acquires token (via broker if available)
4. On success, native code calls:
   - Android: MAMEnrollmentManager.registerAccountForMAM(upn, aadId, tenantId)
   - iOS:     IntuneMAMEnrollmentManager.instance().registerAndEnrollAccount(upn)
5. Intune service delivers App Protection Policy to the device
6. MAM SDK enforces policies (PIN, encryption, copy/paste, screenshots)
7. If Conditional Access requires app protection:
   - Azure AD checks if app has active APP via Intune MAM service
   - If enrolled → token granted
   - If not enrolled → claims challenge → SDK auto-enrolls → retry
```

---

## Azure Portal Prerequisites

### 1. API Permissions

Ensure the app registration has:
- `Microsoft Graph` → Delegated: `User.Read`, `Sites.Read.All`, `Files.Read.All`
- `Microsoft Mobile Application Management` → Delegated: `DeviceManagementManagedApps.ReadWrite`
- **Admin consent granted** for all permissions

### 2. App Protection Policy

In **Microsoft Intune admin center** → Apps → App protection policies:

1. Create Android policy targeting package: `com.example.intunedemo.sharepoint_viewer`
2. Create iOS policy targeting bundle: `com.example.intunedemo.sharepointViewer`
3. Configure data protection (cut/paste restrictions, encryption, screenshot blocking)
4. Configure access requirements (PIN, biometric)
5. Assign to target user group

### 3. Conditional Access (Optional)

In **Microsoft Entra ID** → Security → Conditional Access:

Create a policy:
- Target: Mobile apps and desktop clients
- Cloud apps: Microsoft Graph, SharePoint Online
- Grant: **Require app protection policy**
- Assign to pilot group first

### 4. Broker Redirect URI

In Azure Portal → App Registration → Authentication → Android:

Add broker redirect URI:
```
msauth://com.example.intunedemo.sharepoint_viewer/BrokerRedirect
```

---

## Testing Checklist

### Phase 1: Basic Functionality
- [ ] App builds successfully on Android (minSdk 28)
- [ ] App builds successfully on iOS (deployment target 17.0)
- [ ] Sign-in works via broker (Company Portal / Authenticator)
- [ ] SharePoint sites load after sign-in
- [ ] File browsing works
- [ ] File/page viewing in WebView works
- [ ] Sign-out works and clears session

### Phase 2: MAM Enrollment
- [ ] After sign-in, check Intune admin center → Apps → Monitor → App protection status
- [ ] App appears as enrolled for the signed-in user
- [ ] Enrollment notification logged on device (check `adb logcat | grep IntuneMAM`)

### Phase 3: App Protection Policies
- [ ] PIN prompt appears on app launch (if configured)
- [ ] Copy/paste is restricted between managed/unmanaged apps
- [ ] Screenshot blocking works on Android
- [ ] Selective wipe from admin center clears app data

### Phase 4: Conditional Access
- [ ] With CA policy active, app can acquire tokens (has APP)
- [ ] Unmanaged apps are blocked by the same CA policy
- [ ] Claims challenge flow works (if token initially denied)
