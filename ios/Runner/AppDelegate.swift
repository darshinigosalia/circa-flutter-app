import Flutter
import Photos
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

    let channel = FlutterMethodChannel(
      name: "circa_app/stealth",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "supportsAlternateIcons":
        result(UIApplication.shared.supportsAlternateIcons)

      case "setAlternateIconName":
        let args = call.arguments as? [String: Any]
        let iconName = args?["iconName"] as? String
        UIApplication.shared.setAlternateIconName(iconName) { error in
          if let error = error {
            result(FlutterError(
              code: "ICON_ERROR",
              message: error.localizedDescription,
              details: nil
            ))
          } else {
            result(nil)
          }
        }

      case "saveImageToGallery":
        guard let args = call.arguments as? [String: Any],
              let typedData = args["bytes"] as? FlutterStandardTypedData,
              let image = UIImage(data: typedData.data) else {
          result(FlutterError(
            code: "INVALID_ARGS",
            message: "Expected valid image bytes.",
            details: nil
          ))
          return
        }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
          guard status == .authorized || status == .limited else {
            result(FlutterError(
              code: "PERMISSION_DENIED",
              message: "Photo library add permission denied.",
              details: nil
            ))
            return
          }

          PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAsset(from: image)
          }) { success, error in
            DispatchQueue.main.async {
              if let error = error {
                result(FlutterError(
                  code: "SAVE_ERROR",
                  message: error.localizedDescription,
                  details: nil
                ))
              } else {
                result(success)
              }
            }
          }
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
