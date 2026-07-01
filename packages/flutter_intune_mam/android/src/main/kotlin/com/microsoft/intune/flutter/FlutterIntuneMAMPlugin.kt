package com.microsoft.intune.flutter

import android.app.Activity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

class FlutterIntuneMAMPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {

    private lateinit var channel: MethodChannel
    private var mamManager: IntuneMAMManager? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "flutter_intune_mam/channel")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        mamManager = IntuneMAMManager(binding.activity).also {
            it.setupMAMNotifications()
        }
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        mamManager = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        val manager = mamManager ?: run {
            result.error("NOT_INITIALIZED", "Activity not attached", null)
            return
        }

        when (call.method) {
            "initialize" -> {
                val clientId = call.argument<String>("clientId") ?: ""
                val tenantId = call.argument<String>("tenantId") ?: ""
                val redirectUri = call.argument<String>("androidRedirectUri") ?: ""
                val authority = call.argument<String>("authority")
                    ?: "https://login.microsoftonline.com/$tenantId"
                manager.initialize(AuthConfig(clientId, tenantId, redirectUri, authority))
                result.success(null)
            }
            "signIn" -> manager.signIn(result, scopes(call))
            "acquireTokenSilent" -> manager.acquireTokenSilent(result, scopes(call))
            "acquireTokenForScopes" -> manager.acquireTokenForScopes(result, scopes(call))
            "signOut" -> manager.signOut(result)
            "getAccessToken" -> result.success(manager.getAccessToken())
            "registerAccount" -> manager.registerAccountFromToken(
                result,
                accessToken = call.argument("accessToken"),
                refreshToken = call.argument("refreshToken"),
                username = call.argument("username"),
            )
            else -> result.notImplemented()
        }
    }

    private fun scopes(call: MethodCall) = call.argument<List<String>>("scopes") ?: emptyList()
}
