import Foundation
import Flutter
import MSAL
import IntuneMAMSwift

/// Handles the Flutter ↔ iOS platform channel for Intune MAM-wrapped MSAL authentication.
class IntuneAuthChannel: NSObject {
    private let channel: FlutterMethodChannel
    private var msalApp: MSALPublicClientApplication?
    private var currentAccount: MSALAccount?
    private var lastAccessToken: String?

    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "com.example.intunedemo/intune_auth", binaryMessenger: messenger)
        super.init()

        initializeMSAL()
        setupEnrollment()

        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            let args = call.arguments as? [String: Any]
            let scopes = args?["scopes"] as? [String] ?? []

            switch call.method {
            case "signIn":
                self.signIn(scopes: scopes, result: result)
            case "acquireTokenSilent":
                self.acquireTokenSilent(scopes: scopes, result: result)
            case "acquireTokenForScopes":
                self.acquireTokenForScopes(scopes: scopes, result: result)
            case "signOut":
                self.signOut(result: result)
            case "getAccessToken":
                result(self.lastAccessToken)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func initializeMSAL() {
        guard let configPath = Bundle.main.path(forResource: "msal_config", ofType: "json"),
              let configData = try? Data(contentsOf: URL(fileURLWithPath: configPath)),
              let config = try? JSONSerialization.jsonObject(with: configData) as? [String: Any],
              let clientId = config["client_id"] as? String else {
            NSLog("IntuneAuthChannel: Failed to read MSAL config")
            return
        }

        do {
            let authority = try MSALAADAuthority(url: URL(string: "https://login.microsoftonline.com/common")!)
            let msalConfig = MSALPublicClientApplicationConfig(clientId: clientId, redirectUri: nil, authority: authority)
            msalApp = try MSALPublicClientApplication(configuration: msalConfig)
            NSLog("IntuneAuthChannel: MSAL initialized")
        } catch {
            NSLog("IntuneAuthChannel: MSAL init failed: \(error)")
        }
    }

    private func setupEnrollment() {
        // The IntuneMAM SDK on iOS uses method swizzling to automatically
        // intercept MSAL calls. We just need to set the delegate for
        // enrollment status callbacks.
        IntuneMAMEnrollmentManager.instance().delegate = self
    }

    private func signIn(scopes: [String], result: @escaping FlutterResult) {
        guard let app = msalApp else {
            result(FlutterError(code: "NOT_INITIALIZED", message: "MSAL not initialized", details: nil))
            return
        }

        guard let viewController = UIApplication.shared.windows.first?.rootViewController else {
            result(FlutterError(code: "NO_VIEW", message: "No root view controller", details: nil))
            return
        }

        let webViewParams = MSALWebviewParameters(authPresentationViewController: viewController)
        let interactiveParams = MSALInteractiveTokenParameters(scopes: scopes, webviewParameters: webViewParams)

        app.acquireToken(with: interactiveParams) { [weak self] (authResult, error) in
            if let error = error as NSError? {
                if error.domain == MSALErrorDomain && error.code == MSALError.userCanceled.rawValue {
                    result(FlutterError(code: "USER_CANCELLED", message: "User cancelled sign in", details: nil))
                } else {
                    result(FlutterError(code: "AUTH_ERROR", message: error.localizedDescription, details: nil))
                }
                return
            }

            guard let authResult = authResult else {
                result(FlutterError(code: "AUTH_ERROR", message: "No result returned", details: nil))
                return
            }

            self?.currentAccount = authResult.account
            self?.lastAccessToken = authResult.accessToken
            self?.registerForMAM(account: authResult.account)

            result([
                "accessToken": authResult.accessToken,
                "expiresOn": Int(authResult.expiresOn?.timeIntervalSince1970 ?? 0) * 1000,
                "username": authResult.account.username ?? ""
            ])
        }
    }

    private func acquireTokenSilent(scopes: [String], result: @escaping FlutterResult) {
        guard let app = msalApp, let account = currentAccount else {
            result(FlutterError(code: "NO_ACCOUNT", message: "No signed-in account", details: nil))
            return
        }

        let silentParams = MSALSilentTokenParameters(scopes: scopes, account: account)

        app.acquireTokenSilent(with: silentParams) { [weak self] (authResult, error) in
            if let error = error as NSError? {
                if error.domain == MSALErrorDomain && error.code == MSALError.interactionRequired.rawValue {
                    result(FlutterError(code: "UI_REQUIRED", message: "Interactive auth required", details: nil))
                } else {
                    result(FlutterError(code: "AUTH_ERROR", message: error.localizedDescription, details: nil))
                }
                return
            }

            guard let authResult = authResult else {
                result(FlutterError(code: "AUTH_ERROR", message: "No result returned", details: nil))
                return
            }

            self?.lastAccessToken = authResult.accessToken
            result([
                "accessToken": authResult.accessToken,
                "expiresOn": Int(authResult.expiresOn?.timeIntervalSince1970 ?? 0) * 1000,
                "username": authResult.account.username ?? ""
            ])
        }
    }

    private func acquireTokenForScopes(scopes: [String], result: @escaping FlutterResult) {
        guard let app = msalApp else {
            result(FlutterError(code: "NOT_INITIALIZED", message: "MSAL not initialized", details: nil))
            return
        }

        guard let account = currentAccount else {
            signIn(scopes: scopes, result: result)
            return
        }

        // Try silent, fall back to interactive
        let silentParams = MSALSilentTokenParameters(scopes: scopes, account: account)
        app.acquireTokenSilent(with: silentParams) { [weak self] (authResult, error) in
            if let authResult = authResult {
                self?.lastAccessToken = authResult.accessToken
                result([
                    "accessToken": authResult.accessToken,
                    "expiresOn": Int(authResult.expiresOn?.timeIntervalSince1970 ?? 0) * 1000,
                    "username": authResult.account.username ?? ""
                ])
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

        // Unregister from MAM
        IntuneMAMEnrollmentManager.instance().deRegisterAndUnenrollAccount(account.username ?? "", withWipe: false)

        let signoutParams = MSALSignoutParameters(webviewParameters: MSALWebviewParameters(authPresentationViewController: UIApplication.shared.windows.first!.rootViewController!))
        signoutParams.signoutFromBrowser = false

        app.signout(with: account, signoutParameters: signoutParams) { [weak self] (_, error) in
            self?.currentAccount = nil
            self?.lastAccessToken = nil
            if let error = error {
                result(FlutterError(code: "SIGNOUT_ERROR", message: error.localizedDescription, details: nil))
            } else {
                result(nil)
            }
        }
    }

    private func registerForMAM(account: MSALAccount) {
        let upn = account.username ?? ""
        let aadId = account.identifier ?? ""
        if !upn.isEmpty {
            IntuneMAMEnrollmentManager.instance().registerAndEnrollAccount(upn)
            NSLog("IntuneAuthChannel: Registered for MAM: \(upn)")
        }
    }
}

// MARK: - IntuneMAMEnrollmentDelegate
extension IntuneAuthChannel: IntuneMAMEnrollmentDelegate {
    func enrollmentRequest(with status: IntuneMAMEnrollmentStatus) {
        NSLog("IntuneAuthChannel: Enrollment status: \(status.statusCode.rawValue)")
    }

    func unenrollRequest(with status: IntuneMAMEnrollmentStatus) {
        NSLog("IntuneAuthChannel: Unenrollment status: \(status.statusCode.rawValue)")
    }
}
