import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Key comes from Info.plist (GMSApiKey = $(GOOGLE_MAPS_API_KEY)), set in ios/Flutter/MapsKey.xcconfig.
  private lazy var mapsApiKey: String = {
    let value = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String ?? ""
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.hasPrefix("$(") ? "" : trimmed
  }()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if !mapsApiKey.isEmpty {
      GMSServices.provideAPIKey(mapsApiKey)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MyTrackConfig") else { return }
    let channel = FlutterMethodChannel(name: "mytrack/config", binaryMessenger: registrar.messenger())
    let configured = !mapsApiKey.isEmpty
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isMapsConfigured": result(configured)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }
}
