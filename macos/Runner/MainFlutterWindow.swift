import Carbon
import Cocoa
import FlutterMacOS

private final class MacGlobalHotkeys {
  private let channel: FlutterMethodChannel
  private var refs: [UInt32: EventHotKeyRef] = [:]
  private var eventHandler: EventHandlerRef?
  // FourCC 'RFLY'
  private let signature: OSType = 0x5246_4C59

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "riflay/global_hotkeys", binaryMessenger: messenger)
    installHandler()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "isSupported":
        result(true)
      case "register":
        guard let args = call.arguments as? [String: Any],
              let id = args["id"] as? Int,
              let keyCode = args["keyCode"] as? Int,
              let modifiers = args["modifiers"] as? Int
        else {
          return result(FlutterError(code: "bad-args", message: "id, keyCode and modifiers required", details: nil))
        }
        result(self.register(id: UInt32(id), keyCode: UInt32(keyCode), modifiers: modifiers))
      case "unregister":
        if let args = call.arguments as? [String: Any], let id = args["id"] as? Int {
          self.unregister(id: UInt32(id))
        }
        result(nil)
      case "unregisterAll":
        self.unregisterAll()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  deinit {
    unregisterAll()
    if let handler = eventHandler {
      RemoveEventHandler(handler)
    }
  }

  private func installHandler() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let userData = Unmanaged.passUnretained(self).toOpaque()
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, userData -> OSStatus in
        guard let userData = userData, let event = event else { return OSStatus(eventNotHandledErr) }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
          event,
          EventParamName(kEventParamDirectObject),
          EventParamType(typeEventHotKeyID),
          nil,
          MemoryLayout<EventHotKeyID>.size,
          nil,
          &hotKeyID
        )
        guard status == noErr else { return status }
        let owner = Unmanaged<MacGlobalHotkeys>.fromOpaque(userData).takeUnretainedValue()
        DispatchQueue.main.async {
          owner.channel.invokeMethod("onHotkey", arguments: Int(hotKeyID.id))
        }
        return noErr
      },
      1,
      &spec,
      userData,
      &eventHandler
    )
  }

  private func register(id: UInt32, keyCode: UInt32, modifiers: Int) -> Bool {
    unregister(id: id)
    // Shared bitmask: 1 = Alt/Option, 2 = Ctrl, 4 = Shift, 8 = Meta/Cmd.
    var carbonMods: UInt32 = 0
    if (modifiers & 1) != 0 { carbonMods |= UInt32(optionKey) }
    if (modifiers & 2) != 0 { carbonMods |= UInt32(controlKey) }
    if (modifiers & 4) != 0 { carbonMods |= UInt32(shiftKey) }
    if (modifiers & 8) != 0 { carbonMods |= UInt32(cmdKey) }

    var ref: EventHotKeyRef?
    let hotKeyID = EventHotKeyID(signature: signature, id: id)
    let status = RegisterEventHotKey(keyCode, carbonMods, hotKeyID, GetApplicationEventTarget(), 0, &ref)
    if status == noErr, let ref = ref {
      refs[id] = ref
      return true
    }
    return false
  }

  private func unregister(id: UInt32) {
    if let ref = refs.removeValue(forKey: id) {
      UnregisterEventHotKey(ref)
    }
  }

  private func unregisterAll() {
    for ref in refs.values {
      UnregisterEventHotKey(ref)
    }
    refs.removeAll()
  }
}

class MainFlutterWindow: NSWindow {
  // Behind the Flutter view; shown only while Settings > Appearance > Window opacity is below 100%.
  private let blur = NSVisualEffectView()
  private var globalHotkeys: MacGlobalHotkeys?
  private var seeThrough = false
  private var inSplash = false
  private var savedStyleMask: NSWindow.StyleMask?

  private func applyWindowAppearance(flutterViewController: FlutterViewController?) {
    if inSplash {
      isOpaque = false
      backgroundColor = .clear
      flutterViewController?.backgroundColor = .clear
      blur.isHidden = true
      hasShadow = false
      level = .floating
    } else {
      level = .normal
      hasShadow = true
      isOpaque = !seeThrough
      backgroundColor = seeThrough ? .clear : .windowBackgroundColor
      flutterViewController?.backgroundColor = seeThrough ? .clear : .windowBackgroundColor
      blur.isHidden = !seeThrough
    }
    invalidateShadow()
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    blur.blendingMode = .behindWindow
    blur.material = .underWindowBackground
    blur.state = .active
    blur.isHidden = true
    blur.frame = flutterViewController.view.bounds
    blur.autoresizingMask = [.width, .height]
    flutterViewController.view.addSubview(blur, positioned: .below, relativeTo: nil)

    // Opaque windows are cheaper, so the window turns see-through only when asked.
    FlutterMethodChannel(name: "riflay/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
      .setMethodCallHandler { [weak self, weak flutterViewController] call, result in
        guard let self = self else { return result(nil) }
        switch call.method {
        case "setSeeThrough":
          guard let on = call.arguments as? Bool else {
            return result(FlutterMethodNotImplemented)
          }
          self.seeThrough = on
          self.applyWindowAppearance(flutterViewController: flutterViewController)
          result(nil)
        case "setSplash":
          guard let on = call.arguments as? Bool else {
            return result(FlutterMethodNotImplemented)
          }
          if on && !self.inSplash {
            self.savedStyleMask = self.styleMask
            self.inSplash = true
            self.styleMask = [.borderless]
            self.titleVisibility = .hidden
            self.titlebarAppearsTransparent = true
          } else if !on && self.inSplash {
            self.inSplash = false
            if let mask = self.savedStyleMask {
              self.styleMask = mask
            }
            self.titleVisibility = .hidden
            self.titlebarAppearsTransparent = true
          }
          self.applyWindowAppearance(flutterViewController: flutterViewController)
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }

    globalHotkeys = MacGlobalHotkeys(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
