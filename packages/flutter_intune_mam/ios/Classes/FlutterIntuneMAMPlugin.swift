import Flutter
import UIKit
import MSAL
import IntuneMAMSwift

struct AuthConfig {
    let clientId: String
    let tenantId: String
    let redirectUri: String
    let authority: String
}

public class FlutterIntuneMAMPlugin: NSObject, FlutterPlugin {

    private var msalApp: MSALPublicClientApplication?
    private var currentAccount: MSALAccount?
    private var lastAccessToken: String?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "flutter_intune_mam/channel",
            binaryMessenger: registrar.messenger()
        )
        let instance = FlutterIntuneMAMPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
        registrar.addApplicationDelegate(instance)
        instance.setupMAMEnrollment()
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any]
        let scopes = args?["scopes"] as? [String] ?? []

        switch call.method {
        case "initialize":
            guard
                let clientId = args?["clientId"] as? String,
                let tenantId = args?["tenantId"] as? String,
                let redirectUri = args?["iosRedirectUri"] as? String
            else {
                result(FlutterError(code: "INVALID_ARGS",
                                    message: "clientId, tenantId, iosRedirectUri are required",
                                    details: nil))
                return
            }
            let authority = args?["authority"] as? String
                ?? "https://login.microsoftonline.com/\(tenantId)"
            initializeMSAL(config: AuthConfig(
                clientId: clientId,
                tenantId: tenantId,
                redirectUri: redirectUri,
                authority: authority
            ))
            result(nil)

        case "signIn":
            signIn(scopes: scopes, result: result)
        case "acquireTokenSilent":
            acquireTokenSilent(scopes: scopes, result: result)
        case "acquireTokenForScopes":
            acquireTokenForScopes(scopes: scopes, result: result)
        case "signOut":
            signOut(result: result)
        case "getAccessToken":
            result(lastAccessToken)
        case "registerAccount":
            // No-op on iOS — MSAL handles enrollment natively via method swizzling.
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - FlutterApplicationLifeCycleDelegate

    public func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        return MSALPublicClientApplication.handleMSALResponse(
            url,
            sourceApplication: options[.sourceApplication] as? String
        )
    }

    // MARK: - Private

    private func initializeMSAL(config: AuthConfig) {
        do {
            let authorityUrl = URL(string: config.authority)!
            let authority = try MSALAADAuthority(url: authorityUrl)
            let msalConfig = MSALPublicClientApplicationConfig(
                clientId: config.clientId,
                redirectUri: config.redirectUri,
                authority: authority
            )
            msalApp = try MSALPublicClientApplication(configuration: msalConfig)
            NSLog("FlutterIntuneMAMPlugin: MSAL initialized for clientId=\(config.clientId)")
        } catch {
            NSLog("FlutterIntuneMAMPlugin: MSAL init failed: \(error)")
        }
    }

    private func setupMAMEnrollment() {
        IntuneMAMEnrollmentManager.instance().delegate = self
    }

    private func signIn(scopes: [String], result: @escaping FlutterResult) {
        guard let app = msalApp else {
            result(FlutterError(code: "NOT_INITIALIZED",
                                message: "MSAL not initialized — call initialize() first",
                                details: nil))
            return
        }
        guard let viewController = UIApplication.shared.windows.first?.rootViewController else {
            result(FlutterError(code: "NO_VIEW", message: "No root view controller", details: nil))
            return
        }

        let webViewParams = MSALWebviewParameters(authPresentationViewController: viewController)
        let params = MSALInteractiveTokenParameters(scopes: scopes, webviewParameters: webViewParams)

        app.acquireToken(with: params) { [weak self] authResult, error in
            if let nsError = error as NSError? {
                let code = (nsError.domain == MSALErrorDomain && nsError.code == MSALError.userCanceled.rawValue)
                    ? "USER_CANCELLED" : "AUTH_ERROR"
                result(FlutterError(code: code, message: nsError.localizedDescription, details: nil))
                return
            }
            guard let authResult else {
                result(FlutterError(code: "AUTH_ERROR", message: "No result returned", details: nil))
                return
            }
            self?.currentAccount = authResult.account
            self?.lastAccessToken = authResult.accessToken
            self?.registerForMAM(account: authResult.account)
            result(authResult.toMap())
        }
    }

    private func acquireTokenSilent(scopes: [String], result: @escaping FlutterResult) {
        guard let app = msalApp, let account = currentAccount else {
            result(FlutterError(code: "NO_ACCOUNT", message: "No signed-in account", details: nil))
            return
        }

        let params = MSALSilentTokenParameters(scopes: scopes, account: account)
        app.acquireTokenSilent(with: params) { [weak self] authResult, error in
            if let nsError = error as NSError? {
                let code = (nsError.domain == MSALErrorDomain && nsError.code == MSALError.interactionRequired.rawValue)
                    ? "UI_REQUIRED" : "AUTH_ERROR"
                result(FlutterError(code: code, message: nsError.localizedDescription, details: nil))
                return
            }
            guard let authResult else {
                result(FlutterError(code: "AUTH_ERROR", message: "No result returned", details: nil))
                return
            }
            self?.lastAccessToken = authResult.accessToken
            result(authResult.toMap())
        }
    }

    private func acquireTokenForScopes(scopes: [String], result: @escaping FlutterResult) {
        guard let app = msalApp else {
            result(FlutterError(code: "NOT_INITIALIZED",
                                message: "MSAL not initialized — call initialize() first",
                                details: nil))
            return
        }
        guard let account = currentAccount else {
            signIn(scopes: scopes, result: result)
            return
        }

        let params = MSALSilentTokenParameters(scopes: scopes, account: account)
        app.acquireTokenSilent(with: params) { [weak self] authResult, error in
            if let authResult {
                self?.lastAccessToken = authResult.accessToken
                result(authResult.toMap())
            } else {
                self?.signIn(scopes: scopes, result: result)
            }
        }
    }

    private func signOut(result: @escaping FlutterResult) {
        guard let app = msalApp, let account = currentAccount else {
            currentAccount = nil
            lastAccessToken = nil
            result(nil)
            return
        }

        IntuneMAMEnrollmentManager.instance()
            .deRegisterAndUnenrollAccount(account.username ?? "", withWipe: false)

        guard let rootVC = UIApplication.shared.windows.first?.rootViewController else {
            currentAccount = nil
            lastAccessToken = nil
            result(nil)
            return
        }

        let webViewParams = MSALWebviewParameters(authPresentationViewController: rootVC)
        let params = MSALSignoutParameters(webviewParameters: webViewParams)
        params.signoutFromBrowser = false

        app.signout(with: account, signoutParameters: params) { [weak self] _, error in
            self?.currentAccount = nil
            self?.lastAccessToken = nil
            if let error {
                result(FlutterError(code: "SIGNOUT_ERROR",
                                    message: error.localizedDescription,
                                    details: nil))
            } else {
                result(nil)
            }
        }
    }

    private func registerForMAM(account: MSALAccount) {
        let upn = account.username ?? ""
        guard !upn.isEmpty else { return }
        IntuneMAMEnrollmentManager.instance().registerAndEnrollAccount(upn)
        NSLog("FlutterIntuneMAMPlugin: Registered for MAM: \(upn)")
    }
}

// MARK: - IntuneMAMEnrollmentDelegate

extension FlutterIntuneMAMPlugin: IntuneMAMEnrollmentDelegate {
    public func enrollmentRequest(with status: IntuneMAMEnrollmentStatus) {
        NSLog("FlutterIntuneMAMPlugin: Enrollment status: \(status.statusCode.rawValue)")
    }

    public func unenrollRequest(with status: IntuneMAMEnrollmentStatus) {
        NSLog("FlutterIntuneMAMPlugin: Unenrollment status: \(status.statusCode.rawValue)")
    }
}

// MARK: - Helpers

private extension MSALResult {
    func toMap() -> [String: Any] {
        [
            "accessToken": accessToken,
            "expiresOn": Int((expiresOn?.timeIntervalSince1970 ?? 0) * 1000),
            "username": account.username ?? "",
        ]
    }
}
