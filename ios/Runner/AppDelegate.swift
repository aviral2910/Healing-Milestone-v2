import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let screenChannel = FlutterMethodChannel(
      name: "com.genesisapps.healingmilestones/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    screenChannel.setMethodCallHandler { call, result in
      if call.method == "setKeepScreenOn" {
        let args = call.arguments as? [String: Any]
        let enabled = args?["enabled"] as? Bool ?? false
        DispatchQueue.main.async {
          UIApplication.shared.isIdleTimerDisabled = enabled
        }
        result(true)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
