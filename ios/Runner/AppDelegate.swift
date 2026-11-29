import Spotiflac
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let spotiflac = SpotiflacHost()
  private let folders = FolderAccess()
  private let route = AudioRoute()
  private var downloadTask = UIBackgroundTaskIdentifier.invalid

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets flutter_local_notifications show and answer download notifications.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "Spotiflac")?.messenger() {
      spotiflac.register(messenger)
    }
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "FolderAccess")?.messenger() {
      folders.register(with: messenger)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AudioRoute") {
      route.register(with: registrar)
    }
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "LauncherIcons")?.messenger() {
      registerLauncherIcons(messenger)
    }
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "DownloadsBackground")?.messenger() {
      // Downloads ask for extra running time while the app is in the background. iOS grants about
      // 30 seconds unless audio is playing (the audio background mode keeps the app alive then).
      FlutterMethodChannel(name: "riflay/downloads", binaryMessenger: messenger).setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return result(nil) }
        switch call.method {
        case "start":
          if self.downloadTask == .invalid {
            self.downloadTask = UIApplication.shared.beginBackgroundTask(withName: "riflay-downloads") { [weak self] in
              guard let self = self else { return }
              UIApplication.shared.endBackgroundTask(self.downloadTask)
              self.downloadTask = .invalid
            }
          }
          result(nil)
        case "stop":
          if self.downloadTask != .invalid {
            UIApplication.shared.endBackgroundTask(self.downloadTask)
            self.downloadTask = .invalid
          }
          result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private func registerLauncherIcons(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "riflay/app_icons", binaryMessenger: messenger).setMethodCallHandler { call, result in
      let application = UIApplication.shared
      let icons = [
        "violet": "AppIcon-Violet",
        "midnight": "AppIcon-Midnight",
        "jade": "AppIcon-Jade",
        "rose": "AppIcon-Rose",
        "amber": "AppIcon-Amber",
        "plumPop": "AppIcon-PlumPop",
        "creamMix": "AppIcon-CreamMix",
      ]
      switch call.method {
      case "current":
        guard application.supportsAlternateIcons else { return result(nil) }
        let selected = icons.first { $0.value == application.alternateIconName }?.key
        result(selected ?? "original")
      case "set":
        guard application.supportsAlternateIcons, let style = call.arguments as? String else {
          return result(FlutterError(code: "app_icon", message: nil, details: nil))
        }
        let name = icons[style]
        guard style == "original" || name != nil else {
          return result(FlutterError(code: "app_icon", message: nil, details: nil))
        }
        guard application.alternateIconName != name else { return result(nil) }
        application.setAlternateIconName(name) { error in
          DispatchQueue.main.async {
            if let error = error {
              NSLog("LauncherIcons: %@", error.localizedDescription)
              result(FlutterError(code: "app_icon", message: nil, details: nil))
            } else {
              result(nil)
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

private final class SpotiflacHost {
  private var root: String?
  private let lock = NSLock()
  func register(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "riflay/spotiflac", binaryMessenger: messenger).setMethodCallHandler { [self] call, result in
      DispatchQueue.global(qos: .utility).async {
        do {
          let args = call.arguments as? [String: String] ?? [:]
          var reply: Any? = nil
          switch call.method {
          case "initialize":
            guard let path = args["directory"] else { throw NSError(domain: "extension", code: 1) }
            lock.lock()
            defer { lock.unlock() }
            if root != path {
              // A Go function that returns an error comes over as a C function with an error pointer, not `throws`.
              var failure: NSError?
              guard BridgeInitialize(path, &failure) else { throw failure ?? NSError(domain: "extension", code: 2) }
              root = path
            }
          case "invoke":
            lock.lock(); let directory = root; lock.unlock()
            guard let directory = directory, let payload = args["payload"] else { throw NSError(domain: "extension", code: 1) }
            reply = BridgeInvoke(payload, directory)
          case "shutdown":
            lock.lock(); defer { lock.unlock() }
            BridgeShutdown(); root = nil
          default:
            DispatchQueue.main.async { result(FlutterMethodNotImplemented) }; return
          }
          let response = reply
          DispatchQueue.main.async { result(response) }
        } catch {
          DispatchQueue.main.async { result(FlutterError(code: "extension", message: "Couldn't complete the extension request.", details: nil)) }
        }
      }
    }
  }
}
