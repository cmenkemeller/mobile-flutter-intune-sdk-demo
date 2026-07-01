package com.example.flutter_ms_intune_example

import com.microsoft.intune.mam.client.app.MAMApplication
import io.flutter.app.FlutterApplication

// MAMApplication must be the base so the Intune SDK initialises its
// OfflineComponents during Application.onCreate() before any activity starts.
// Flutter's engine init happens via the FlutterActivity path, not FlutterApplication,
// so extending MAMApplication here is safe for Flutter 2+ (embedding v2).
class MainApplication : MAMApplication()
