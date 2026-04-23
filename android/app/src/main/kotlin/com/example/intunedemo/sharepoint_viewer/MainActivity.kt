package com.example.intunedemo.sharepoint_viewer

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var mamManager: IntuneMAMManager
    private val CHANNEL = "com.example.intunedemo/intune_auth"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        mamManager = IntuneMAMManager(this)
        mamManager.initialize()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            val scopes = call.argument<List<String>>("scopes") ?: emptyList()

            when (call.method) {
                "signIn" -> mamManager.signIn(result, scopes)
                "acquireTokenSilent" -> mamManager.acquireTokenSilent(result, scopes)
                "acquireTokenForScopes" -> mamManager.acquireTokenForScopes(result, scopes)
                "signOut" -> mamManager.signOut(result)
                "getAccessToken" -> result.success(mamManager.getAccessToken())
                "registerAccount" -> {
                    val accessToken = call.argument<String>("accessToken")
                    val refreshToken = call.argument<String>("refreshToken")
                    val username = call.argument<String>("username")
                    mamManager.registerAccountFromToken(result, accessToken, refreshToken, username)
                }
                else -> result.notImplemented()
            }
        }
    }
}
