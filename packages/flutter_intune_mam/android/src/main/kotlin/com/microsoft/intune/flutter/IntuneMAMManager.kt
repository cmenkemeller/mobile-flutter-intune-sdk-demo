package com.microsoft.intune.flutter

import android.app.Activity
import android.util.Log
import com.microsoft.intune.mam.client.app.MAMComponents
import com.microsoft.intune.mam.client.notification.MAMNotificationReceiverRegistry
import com.microsoft.intune.mam.policy.notification.MAMEnrollmentNotification
import com.microsoft.intune.mam.policy.notification.MAMComplianceNotification
import com.microsoft.intune.mam.policy.notification.MAMNotificationType
import com.microsoft.intune.mam.policy.MAMEnrollmentManager
import com.microsoft.intune.mam.policy.MAMServiceAuthenticationCallback
import com.microsoft.identity.client.IAccount
import com.microsoft.identity.client.IAuthenticationResult
import com.microsoft.identity.client.IPublicClientApplication
import com.microsoft.identity.client.ISingleAccountPublicClientApplication
import com.microsoft.identity.client.PublicClientApplication
import com.microsoft.identity.client.AcquireTokenSilentParameters
import com.microsoft.identity.client.exception.MsalException
import com.microsoft.identity.client.exception.MsalUiRequiredException
import io.flutter.plugin.common.MethodChannel
import java.io.File

data class AuthConfig(
    val clientId: String,
    val tenantId: String,
    val redirectUri: String,
    val authority: String,
)

class IntuneMAMManager(private val activity: Activity) {

    companion object {
        private const val TAG = "IntuneMAMManager"
    }

    private var authConfig: AuthConfig? = null
    private var msalApp: ISingleAccountPublicClientApplication? = null
    private var currentAccount: IAccount? = null
    private var lastAccessToken: String? = null
    private var lastRefreshToken: String? = null
    private var msalInitError: String? = null

    // Called from onAttachedToActivity — no config needed.
    fun setupMAMNotifications() {
        MAMComponents.get(MAMNotificationReceiverRegistry::class.java)?.apply {
            registerReceiver(
                { notification ->
                    val n = notification as MAMEnrollmentNotification
                    Log.i(TAG, "MAM enrollment result: ${n.enrollmentResult}")
                    true
                },
                MAMNotificationType.MAM_ENROLLMENT_RESULT
            )
            registerReceiver(
                { notification ->
                    val n = notification as MAMComplianceNotification
                    Log.i(TAG, "MAM compliance status: ${n.complianceStatus}")
                    true
                },
                MAMNotificationType.COMPLIANCE_STATUS
            )
            registerReceiver(
                { _ ->
                    Log.w(TAG, "MAM wipe requested — clearing app data")
                    true
                },
                MAMNotificationType.WIPE_USER_DATA
            )
        }
    }

    // Called when the Dart side calls FlutterIntuneMAM.initialize(config).
    fun initialize(config: AuthConfig) {
        authConfig = config

        // Register the MAM service auth callback now that we have the config.
        MAMComponents.get(MAMEnrollmentManager::class.java)
            ?.registerAuthenticationCallback(MAMServiceAuthCallback())

        // Build the MSAL JSON config from the passed values, write to a temp file,
        // and use it to initialise the MSAL client. This avoids any dependency on
        // a raw resource file bundled with the host app.
        val configJson = buildMsalConfigJson(config)
        val configFile = File(activity.cacheDir, "flutter_intune_mam_msal.json")
        configFile.writeText(configJson)

        PublicClientApplication.createSingleAccountPublicClientApplication(
            activity.applicationContext,
            configFile,
            object : IPublicClientApplication.ISingleAccountApplicationCreatedListener {
                override fun onCreated(application: ISingleAccountPublicClientApplication) {
                    msalApp = application
                    Log.i(TAG, "MSAL initialized for clientId=${config.clientId}")
                    Thread {
                        try {
                            currentAccount = application.currentAccount?.currentAccount
                        } catch (e: Exception) {
                            Log.w(TAG, "Could not load cached account: ${e.message}")
                        }
                    }.start()
                }

                override fun onError(exception: MsalException) {
                    msalInitError = exception.message
                    Log.e(TAG, "MSAL init failed: ${exception.message}", exception)
                }
            }
        )
    }

    fun signIn(result: MethodChannel.Result, scopes: List<String>) {
        val app = msalApp ?: run {
            result.error("NOT_INITIALIZED", notInitializedMessage(), null)
            return
        }

        app.signOut(object : ISingleAccountPublicClientApplication.SignOutCallback {
            override fun onSignOut() {
                currentAccount = null
                lastAccessToken = null
                doInteractiveSignIn(app, result, scopes)
            }

            override fun onError(exception: MsalException) {
                doInteractiveSignIn(app, result, scopes)
            }
        })
    }

    private fun doInteractiveSignIn(
        app: ISingleAccountPublicClientApplication,
        result: MethodChannel.Result,
        scopes: List<String>
    ) {
        app.signIn(
            activity,
            null,
            scopes.toTypedArray(),
            object : com.microsoft.identity.client.AuthenticationCallback {
                override fun onSuccess(authResult: IAuthenticationResult) {
                    currentAccount = authResult.account
                    lastAccessToken = authResult.accessToken
                    registerForMAM(authResult)
                    result.success(authResult.toMap())
                }

                override fun onError(exception: MsalException) {
                    result.error("AUTH_ERROR", exception.message, null)
                }

                override fun onCancel() {
                    result.error("USER_CANCELLED", "User cancelled sign in", null)
                }
            }
        )
    }

    fun acquireTokenSilent(result: MethodChannel.Result, scopes: List<String>) {
        val app = msalApp ?: run {
            result.error("NOT_INITIALIZED", notInitializedMessage(), null)
            return
        }
        val account = currentAccount ?: run {
            result.error("NO_ACCOUNT", "No signed-in account", null)
            return
        }

        val params = AcquireTokenSilentParameters.Builder()
            .forAccount(account)
            .fromAuthority(account.authority)
            .withScopes(scopes)
            .withCallback(object : com.microsoft.identity.client.SilentAuthenticationCallback {
                override fun onSuccess(authResult: IAuthenticationResult) {
                    lastAccessToken = authResult.accessToken
                    result.success(authResult.toMap())
                }

                override fun onError(exception: MsalException) {
                    val code = if (exception is MsalUiRequiredException) "UI_REQUIRED" else "AUTH_ERROR"
                    result.error(code, exception.message, null)
                }
            })
            .build()

        try {
            app.acquireTokenSilentAsync(params)
        } catch (e: Exception) {
            result.error("AUTH_ERROR", e.message, null)
        }
    }

    fun acquireTokenForScopes(result: MethodChannel.Result, scopes: List<String>) {
        val app = msalApp ?: run {
            result.error("NOT_INITIALIZED", notInitializedMessage(), null)
            return
        }
        val account = currentAccount ?: run {
            signIn(result, scopes)
            return
        }

        val params = AcquireTokenSilentParameters.Builder()
            .forAccount(account)
            .fromAuthority(account.authority)
            .withScopes(scopes)
            .withCallback(object : com.microsoft.identity.client.SilentAuthenticationCallback {
                override fun onSuccess(authResult: IAuthenticationResult) {
                    lastAccessToken = authResult.accessToken
                    result.success(authResult.toMap())
                }

                override fun onError(exception: MsalException) {
                    signIn(result, scopes)
                }
            })
            .build()

        try {
            app.acquireTokenSilentAsync(params)
        } catch (e: Exception) {
            signIn(result, scopes)
        }
    }

    fun signOut(result: MethodChannel.Result) {
        val app = msalApp ?: run {
            result.success(null)
            return
        }

        val upn = currentAccount?.username
        if (upn != null) {
            MAMComponents.get(MAMEnrollmentManager::class.java)?.unregisterAccountForMAM(upn)
        }

        app.signOut(object : ISingleAccountPublicClientApplication.SignOutCallback {
            override fun onSignOut() {
                currentAccount = null
                lastAccessToken = null
                result.success(null)
            }

            override fun onError(exception: MsalException) {
                currentAccount = null
                lastAccessToken = null
                result.error("SIGNOUT_ERROR", exception.message, null)
            }
        })
    }

    fun getAccessToken(): String? = lastAccessToken

    fun registerAccountFromToken(
        result: MethodChannel.Result,
        accessToken: String?,
        refreshToken: String?,
        username: String?,
    ) {
        if (accessToken == null || username == null) {
            result.error("INVALID_ARGS", "accessToken and username are required", null)
            return
        }

        lastAccessToken = accessToken
        lastRefreshToken = refreshToken

        try {
            val claims = decodeJwtPayload(accessToken)
            val aadId = claims["oid"] as? String
            val tenantId = claims["tid"] as? String

            if (aadId != null && tenantId != null) {
                MAMComponents.get(MAMEnrollmentManager::class.java)
                    ?.registerAccountForMAM(username, aadId, tenantId)
                Log.i(TAG, "Registered for MAM via token: upn=$username")
            } else {
                Log.w(TAG, "Could not extract oid/tid from JWT for MAM registration")
            }
            result.success(null)
        } catch (e: Exception) {
            Log.e(TAG, "MAM registration failed: ${e.message}", e)
            result.success(null) // best-effort
        }
    }

    private fun registerForMAM(authResult: IAuthenticationResult) {
        try {
            val upn = authResult.account.username ?: return
            val aadId = authResult.account.id ?: return
            val tenantId = authResult.tenantId ?: return
            MAMComponents.get(MAMEnrollmentManager::class.java)
                ?.registerAccountForMAM(upn, aadId, tenantId)
            Log.i(TAG, "Registered for MAM: upn=$upn")
        } catch (e: Exception) {
            Log.e(TAG, "MAM registration failed: ${e.message}", e)
        }
    }

    private fun decodeJwtPayload(jwt: String): Map<String, Any?> {
        return try {
            val parts = jwt.split(".")
            if (parts.size != 3) return emptyMap()
            val decoded = android.util.Base64.decode(
                parts[1],
                android.util.Base64.URL_SAFE or android.util.Base64.NO_PADDING or android.util.Base64.NO_WRAP
            )
            val obj = org.json.JSONObject(String(decoded, Charsets.UTF_8))
            obj.keys().asSequence().associateWith { obj.opt(it) }
        } catch (e: Exception) {
            emptyMap()
        }
    }

    private fun notInitializedMessage(): String {
        val reason = when {
            authConfig == null -> "initialize() has not been called yet"
            msalInitError != null -> "MSAL init failed: $msalInitError"
            else -> "MSAL is still loading"
        }
        return reason
    }

    private fun buildMsalConfigJson(config: AuthConfig): String =
        """
        {
          "client_id": "${config.clientId}",
          "account_mode": "SINGLE",
          "broker_redirect_uri_registered": false,
          "authorization_user_agent": "WEBVIEW",
          "redirect_uri": "${config.redirectUri}",
          "authorities": [
            {
              "type": "AAD",
              "audience": {
                "type": "AzureADMyOrg",
                "tenant_id": "${config.tenantId}"
              }
            }
          ]
        }
        """.trimIndent()

    private inner class MAMServiceAuthCallback : MAMServiceAuthenticationCallback {
        override fun acquireToken(upn: String, aadId: String, resourceId: String): String? {
            // Tier 1: native MSAL silent (works when sign-in happened via native MSAL)
            val app = msalApp
            val account = currentAccount
            if (app != null && account != null) {
                try {
                    val params = AcquireTokenSilentParameters.Builder()
                        .forAccount(account)
                        .fromAuthority(account.authority)
                        .withScopes(listOf("$resourceId/.default"))
                        .build()
                    return app.acquireTokenSilent(params).accessToken
                } catch (e: Exception) {
                    Log.w(TAG, "Native MSAL silent failed for $resourceId: ${e.message}")
                }
            }

            // Tier 2: refresh token HTTP fallback (covers the Flutter WebView sign-in path
            // where the native MSAL cache is empty)
            val refreshToken = lastRefreshToken ?: return null
            val config = authConfig ?: return null
            return try {
                val tenantId = decodeJwtPayload(lastAccessToken ?: "")["tid"] as? String
                    ?: config.tenantId
                val tokenUrl = "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token"
                val body = "client_id=${enc(config.clientId)}" +
                    "&grant_type=refresh_token" +
                    "&refresh_token=${enc(refreshToken)}" +
                    "&scope=${enc("$resourceId/.default offline_access")}"

                val conn = java.net.URL(tokenUrl).openConnection() as java.net.HttpURLConnection
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }

                if (conn.responseCode == 200) {
                    val json = org.json.JSONObject(
                        conn.inputStream.bufferedReader().use { it.readText() }
                    )
                    if (json.has("refresh_token")) lastRefreshToken = json.getString("refresh_token")
                    json.getString("access_token")
                } else {
                    Log.e(TAG, "MAM callback token request failed (${conn.responseCode})")
                    null
                }
            } catch (e: Exception) {
                Log.e(TAG, "MAM callback refresh failed: ${e.message}", e)
                null
            }
        }

        private fun enc(s: String) = java.net.URLEncoder.encode(s, "UTF-8")
    }

    private fun IAuthenticationResult.toMap() = mapOf(
        "accessToken" to accessToken,
        "expiresOn" to expiresOn.time,
        "username" to (account.username ?: ""),
    )
}
