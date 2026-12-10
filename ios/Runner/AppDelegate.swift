
import Flutter
import UIKit
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(
    _ engineBridge: FlutterImplicitEngineBridge
  ) {
    // Keep existing Flutter plugin registration.
    GeneratedPluginRegistrant.register(
      with: engineBridge.pluginRegistry
    )

    // Register the native iPhone flashlight channel.
    let channel = FlutterMethodChannel(
      name: "sensle/flashlight",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { call, result in

      guard let device = AVCaptureDevice.default(for: .video),
            device.hasTorch else {
        result(FlutterError(
          code: "NO_FLASHLIGHT",
          message: "This device has no flashlight.",
          details: nil
        ))
        return
      }

      do {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        switch call.method {

        case "setBrightness":
          guard let arguments = call.arguments as? [String: Any],
                let level = arguments["level"] as? NSNumber else {
            result(FlutterError(
              code: "INVALID_LEVEL",
              message: "Missing brightness level.",
              details: nil
            ))
            return
          }

          let brightness = level.floatValue

          if brightness <= 0 {
            device.torchMode = .off
          } else {
            try device.setTorchModeOn(
              level: min(max(brightness, 0.01), 1.0)
            )
          }

          result(nil)

        case "turnOff":
          device.torchMode = .off
          result(nil)

        default:
          result(FlutterMethodNotImplemented)
        }

      } catch {
        result(FlutterError(
          code: "FLASHLIGHT_ERROR",
          message: error.localizedDescription,
          details: nil
        ))
      }
    }
  }
}
