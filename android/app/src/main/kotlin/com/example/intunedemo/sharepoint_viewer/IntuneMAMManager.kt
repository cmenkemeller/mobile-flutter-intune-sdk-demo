package com.example.intunedemo.sharepoint_viewer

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
import com.microsoft.identity.client.AcquireTokenParameters
import com.microsoft.identity.client.exception.MsalException
import com.microsoft.identity.client.exception.MsalUiRequiredException
import io.flutter.plugin.common.MethodChannel

class IntuneMAMManager(private val activity: Activity) {

    companion object {
        private const val TAG = "IntuneMAMManager"
    }

    private var msalApp: ISingleAccountPublicClientApplication? = null
    private var currentAccount: IAccount? = null
    private var lastAccessToken: String? = null
    private var lastRefreshToken: String? = null
    private var lastUsername: String? = null
    private var msalInitError: String? = null

    fun initialize() {
        // Register the authentication callback so the MAM SDK can acquire tokens
        val enrollmentManager = MAMComponents.get(MAMEnrollmentManager::class.java)
        enrollmentManager?.registerAuthenticationCallback(MAMServiceAuthCallback())

        // Register for enrollment and compliance notifications
        MAMComponents.get(MAMNotificationReceiverRegistry::class.java)?.apply {
            registerReceiver(
                { notification ->
                    val enrollmentNotification = notification as MAMEnrollmentNotification
                    val result = enrollmentNotification.enrollmentResult
                    Log.i(TAG, "MAM enrollment result: $result")
                    true
                },
                MAMNotificationType.MAM_ENROLLMENT_RESULT
            )
            registerReceiver(
                { notification ->
                    val complianceNotification = notification as MAMComplianceNotification
                    Log.i(TAG, "MAM compliance status: ${complianceNotification.complianceStatus}")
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

        // Initialize MSAL asynchronously using the raw resource config
        PublicClientApplication.createSingleAccountPublicClientApplication(
            activity.applicationContext,
            R.raw.msal_config,
            object : IPublicClientApplication.ISingleAccountApplicationCreatedListener {
                override fun onCreated(application: ISingleAccountPublicClientApplication) {
                    msalApp = application
                    Log.i(TAG, "MSAL initialized successfully")
                    // Load cached account on a background thread (getCurrentAccount cannot run on main thread)
                    Thread {
                        try {
                            val accountResult = application.currentAccount
                            currentAccount = accountResult?.currentAccount
                            if (currentAccount != null) {
                                Log.i(TAG, "Found cached account: ${currentAccount?.username}")
                            }
                        } catch (e: Exception) {
                            Log.w(TAG, "Could not load cached account: ${e.message}")
                        }
                    }.start()
                }

                override fun onError(exception: MsalException) {
                    msalInitError = exception.message
                    Log.e(TAG, "MSAL initialization failed: ${exception.message}", exception)
                }
            }
        )
    }

    fun signIn(result: MethodChannel.Result, scopes: List<String>) {
        val app = msalApp
        if (app == null) {
            result.error("NOT_INITIALIZED", "MSAL not initialized: ${msalInitError ?: "still loading"}", null)
            return
        }

        // Sign out any stale cached account first, then do interactive sign-in.
        // SingleAccountPublicClientApplication throws "account does not match" if
        // there is already a signed-in account from a previous session.
        app.signOut(object : ISingleAccountPublicClientApplication.SignOutCallback {
            override fun onSignOut() {
                currentAccount = null
                lastAccessToken = null
                Log.i(TAG, "Cleared stale account, starting interactive sign-in")
                doInteractiveSignIn(app, result, scopes)
            }

            override fun onError(exception: MsalException) {
                // Even if sign-out fails (e.g. no account), proceed with sign-in
                Log.w(TAG, "Sign-out before sign-in failed: ${exception.message}")
                doInteractiveSignIn(app, result, scopes)
            }
        })
    }

    private fun doInteractiveSignIn(
        app: ISingleAccountPublicClientApplication,
        result: MethodChannel.Result,
        scopes: List<String>
    ) {
        app.signIn(activity, null, scopes.toTypedArray(), object : com.microsoft.identity.client.AuthenticationCallback {
            override fun onSuccess(authResult: IAuthenticationResult) {
                currentAccount = authResult.account
                lastAccessToken = authResult.accessToken
                registerForMAM(authResult)
                result.success(mapOf(
                    "accessToken" to authResult.accessToken,
                    "expiresOn" to authResult.expiresOn.time,
                    "username" to (authResult.account.username ?: "")
                ))
            }

            override fun onError(exception: MsalException) {
                Log.e(TAG, "Sign in failed: ${exception.message}", exception)
                result.error("AUTH_ERROR", exception.message, null)
            }

            override fun onCancel() {
                result.error("USER_CANCELLED", "User cancelled sign in", null)
            }
        })
    }

    fun acquireTokenSilent(result: MethodChannel.Result, scopes: List<String>) {
        val app = msalApp
        if (app == null) {
            result.error("NOT_INITIALIZED", "MSAL not initialized: ${msalInitError ?: "still loading"}", null)
            return
        }

        val account = currentAccount
        if (account == null) {
            result.error("NO_ACCOUNT", "No signed-in account", null)
            return
        }

        try {
            val silentParams = AcquireTokenSilentParameters.Builder()
                .forAccount(account)
                .fromAuthority(account.authority)
                .withScopes(scopes)
                .withCallback(object : com.microsoft.identity.client.SilentAuthenticationCallback {
                    override fun onSuccess(authResult: IAuthenticationResult) {
                        lastAccessToken = authResult.accessToken
                        result.success(mapOf(
                            "accessToken" to authResult.accessToken,
                            "expiresOn" to authResult.expiresOn.time,
                            "username" to (authResult.account.username ?: "")
                        ))
                    }

                    override fun onError(exception: MsalException) {
                        if (exception is MsalUiRequiredException) {
                            result.error("UI_REQUIRED", exception.message, null)
                        } else {
                            result.error("AUTH_ERROR", exception.message, null)
                        }
                    }
                })
                .build()

            app.acquireTokenSilentAsync(silentParams)
        } catch (e: Exception) {
            result.error("AUTH_ERROR", e.message, null)
        }
    }

    fun acquireTokenForScopes(result: MethodChannel.Result, scopes: List<String>) {
        val app = msalApp
        if (app == null) {
            result.error("NOT_INITIALIZED", "MSAL not initialized: ${msalInitError ?: "still loading"}", null)
            return
        }

        val account = currentAccount
        if (account == null) {
            signIn(result, scopes)
            return
        }

        try {
            val silentParams = AcquireTokenSilentParameters.Builder()
                .forAccount(account)
                .fromAuthority(account.authority)
                .withScopes(scopes)
                .withCallback(object : com.microsoft.identity.client.SilentAuthenticationCallback {
                    override fun onSuccess(authResult: IAuthenticationResult) {
                        lastAccessToken = authResult.accessToken
                        result.success(mapOf(
                            "accessToken" to authResult.accessToken,
                            "expiresOn" to authResult.expiresOn.time,
                            "username" to (authResult.account.username ?: "")
                        ))
                    }

                    override fun onError(exception: MsalException) {
                        signIn(result, scopes)
                    }
                })
                .build()

            app.acquireTokenSilentAsync(silentParams)
        } catch (e: Exception) {
            signIn(result, scopes)
        }
    }

    fun signOut(result: MethodChannel.Result) {
        val app = msalApp
        if (app == null) {
            result.success(null)
            return
        }

        try {
            val enrollmentManager = MAMComponents.get(MAMEnrollmentManager::class.java)
            val upn = currentAccount?.username
            if (upn != null) {
                enrollmentManager?.unregisterAccountForMAM(upn)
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
        } catch (e: Exception) {
            currentAccount = null
            lastAccessToken = null
            result.error("SIGNOUT_ERROR", e.message, null)
        }
    }

    fun getAccessToken(): String? = lastAccessToken

    /**
     * Register an account for MAM enrollment using tokens obtained from the Flutter WebView
     * OAuth2 flow. This allows Intune App Protection policies to apply even though the
     * interactive sign-in was done entirely in Flutter.
     */
    fun registerAccountFromToken(result: MethodChannel.Result, accessToken: String?, refreshToken: String?, username: String?) {
        if (accessToken == null || username == null) {
            result.error("INVALID_ARGS", "accessToken and username are required", null)
            return
        }

        lastAccessToken = accessToken
        lastRefreshToken = refreshToken
        lastUsername = username

        try {
            val enrollmentManager = MAMComponents.get(MAMEnrollmentManager::class.java)
            // For MAM registration we need UPN, AAD Object ID, and Tenant ID.
            // We decode the access token JWT to extract oid and tid claims.
            val claims = decodeJwtPayload(accessToken)
            val aadId = claims["oid"] as? String
            val tenantId = claims["tid"] as? String

            if (aadId != null && tenantId != null) {
                enrollmentManager?.registerAccountForMAM(username, aadId, tenantId)
                Log.i(TAG, "Registered for MAM via WebView token: upn=$username, tenantId=$tenantId")
            } else {
                Log.w(TAG, "Could not extract oid/tid from token for MAM registration")
            }
            result.success(null)
        } catch (e: Exception) {
            Log.e(TAG, "MAM registration from token failed: ${e.message}", e)
            // Don't fail — MAM enrollment is best-effort
            result.success(null)
        }
    }

    private fun decodeJwtPayload(jwt: String): Map<String, Any?> {
        return try {
            val parts = jwt.split(".")
            if (parts.size != 3) return emptyMap()
            val payload = parts[1]
            val decoded = android.util.Base64.decode(payload, android.util.Base64.URL_SAFE or android.util.Base64.NO_PADDING or android.util.Base64.NO_WRAP)
            val json = String(decoded, Charsets.UTF_8)
            @Suppress("UNCHECKED_CAST")
            org.json.JSONObject(json).let { obj ->
                obj.keys().asSequence().associateWith { key -> obj.opt(key) }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to decode JWT: ${e.message}")
            emptyMap()
        }
    }

    private fun registerForMAM(authResult: IAuthenticationResult) {
        try {
            val enrollmentManager = MAMComponents.get(MAMEnrollmentManager::class.java)
            val upn = authResult.account.username
            val aadId = authResult.account.id
            val tenantId = authResult.tenantId

            if (upn != null && aadId != null && tenantId != null) {
                enrollmentManager?.registerAccountForMAM(upn, aadId, tenantId)
                Log.i(TAG, "Registered for MAM: upn=$upn, tenantId=$tenantId")
            }
        } catch (e: Exception) {
            Log.e(TAG, "MAM registration failed: ${e.message}", e)
        }
    }

    private inner class MAMServiceAuthCallback : MAMServiceAuthenticationCallback {
        override fun acquireToken(upn: String, aadId: String, resourceId: String): String? {
            // First try native MSAL silent token acquisition
            val app = msalApp
            val account = currentAccount
            if (app != null && account != null) {
                try {
                    val scopes = listOf("$resourceId/.default")
                    val params = AcquireTokenSilentParameters.Builder()
                        .forAccount(account)
                        .fromAuthority(account.authority)
                        .withScopes(scopes)
                        .build()
                    val result = app.acquireTokenSilent(params)
                    return result.accessToken
                } catch (e: Exception) {
                    Log.w(TAG, "Native MSAL silent failed for $resourceId, trying refresh token: ${e.message}")
                }
            }

            // Fallback: use the refresh token from the Dart WebView flow
            val refreshToken = lastRefreshToken ?: return null
            return try {
                val tokenUrl = "https://login.microsoftonline.com/${getStoredTenantId()}/oauth2/v2.0/token"
                val configStream = activity.resources.openRawResource(R.raw.msal_config)
                val configJson = configStream.bufferedReader().use { reader -> reader.readText() }
                val clientId = org.json.JSONObject(configJson).getString("client_id")

                val scope = "$resourceId/.default offline_access"
                val postData = "client_id=${java.net.URLEncoder.encode(clientId, "UTF-8")}" +
                    "&grant_type=refresh_token" +
                    "&refresh_token=${java.net.URLEncoder.encode(refreshToken, "UTF-8")}" +
                    "&scope=${java.net.URLEncoder.encode(scope, "UTF-8")}"

                val url = java.net.URL(tokenUrl)
                val conn = url.openConnection() as java.net.HttpURLConnection
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                conn.outputStream.use { it.write(postData.toByteArray(Charsets.UTF_8)) }

                if (conn.responseCode == 200) {
                    val responseBody = conn.inputStream.bufferedReader().use { it.readText() }
                    val json = org.json.JSONObject(responseBody)
                    // Update refresh token if a new one was issued
                    if (json.has("refresh_token")) {
                        lastRefreshToken = json.getString("refresh_token")
                    }
                    val token = json.getString("access_token")
                    Log.i(TAG, "MAM auth callback acquired token for $resourceId via refresh_token")
                    token
                } else {
                    val errorBody = conn.errorStream?.bufferedReader()?.use { it.readText() } ?: "unknown"
                    Log.e(TAG, "MAM auth callback token request failed (${conn.responseCode}): $errorBody")
                    null
                }
            } catch (e: Exception) {
                Log.e(TAG, "MAM auth callback refresh_token exchange failed: ${e.message}", e)
                null
            }
        }
    }

    private fun getStoredTenantId(): String {
        // Extract tenant ID from the last access token, or fall back to the config
        val token = lastAccessToken
        if (token != null) {
            val claims = decodeJwtPayload(token)
            val tid = claims["tid"] as? String
            if (tid != null) return tid
        }
        // Fallback: read from msal_config
        return try {
            val configStream = activity.resources.openRawResource(R.raw.msal_config)
            val configJson = configStream.bufferedReader().use { it.readText() }
            val authorities = org.json.JSONObject(configJson).getJSONArray("authorities")
            val audienceObj = authorities.getJSONObject(0).getJSONObject("audience")
            audienceObj.getString("tenant_id")
        } catch (e: Exception) {
            Log.w(TAG, "Could not read tenant_id from config: ${e.message}")
            "common"
        }
    }
}
