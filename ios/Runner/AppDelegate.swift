import Flutter
import UIKit
import MSAL
import IntuneMAMSwift

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var intuneAuthChannel: IntuneAuthChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // Set up the Flutter platform channel for Intune-wrapped MSAL auth
    if let controller = window?.rootViewController as? FlutterViewController {
      intuneAuthChannel = IntuneAuthChannel(messenger: controller.binaryMessenger)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Handle MSAL redirect callback
  override func application(_ app: UIApplication, open url: URL,
                            options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
    return MSALPublicClientApplication.handleMSALResponse(
      url,
      sourceApplication: options[UIApplication.OpenURLOptionsKey.sourceApplication] as? String
    )
  }
}
