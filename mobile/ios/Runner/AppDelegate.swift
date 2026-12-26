import Flutter
import UIKit
import MultipeerConnectivity
import CoreBluetooth
import AudioToolbox
import CoreHaptics

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let privacy = PrivacyShield()
  private let nearby = NearbyBridge()
  private let haptics = HapticBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NotificationCenter.default.addObserver(
      forName: UIApplication.userDidTakeScreenshotNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      if self?.privacy.isSecureEnabled == true {
        self?.privacy.emit("screenshot")
      }
    }
    NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      if UIScreen.main.isCaptured {
        if self?.privacy.isSecureEnabled == true {
          self?.privacy.emit("recording")
          self?.privacy.showBlur()
        }
      } else if self?.privacy.isSecureEnabled == true {
        self?.privacy.hideBlur()
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    privacy.attach(messenger: messenger)
    nearby.attach(messenger: messenger)
    haptics.attach(messenger: messenger)
  }

  override func applicationWillResignActive(_ application: UIApplication) {
    privacy.showBlur()
    privacy.emit("background")
    super.applicationWillResignActive(application)
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    if !(privacy.isSecureEnabled && UIScreen.main.isCaptured) {
      privacy.hideBlur()
    }
    privacy.emit("foreground")
    super.applicationDidBecomeActive(application)
  }
}

final class PrivacyShield {
  private var sink: FlutterEventSink?
  private var blur: UIVisualEffectView?
  private var secureField: UITextField?
  private var originalSuperlayer: CALayer?
  private var secureEnabled = false
  var isSecureEnabled: Bool { secureEnabled }

  func attach(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "app.ark8.messenger/privacy", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "enableSecureFlag" {
          self.enableSecureField()
          result(true)
        } else if call.method == "disableSecureFlag" {
          self.disableSecureField()
          result(true)
        } else if call.method == "excludeFromBackup" {
          let path = (call.arguments as? [String: Any])?["path"] as? String ?? ""
          var url = URL(fileURLWithPath: path)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try? url.setResourceValues(values)
          result(true)
        } else if call.method == "setBlurShield" {
          let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
          enabled ? self.showBlur() : self.hideBlur()
          result(true)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    FlutterEventChannel(name: "app.ark8.messenger/privacy_events", binaryMessenger: messenger)
      .setStreamHandler(EventSinkHandler { sink in self.sink = sink })
  }

  func emit(_ event: String) {
    sink?(event)
  }

  func showBlur() {
    guard blur == nil, let window = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene }).first?.windows.first else { return }
    let view = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    view.frame = window.bounds
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(view)
    blur = view
  }

  func hideBlur() {
    blur?.removeFromSuperview()
    blur = nil
  }

  func enableSecureField() {
    secureEnabled = true
    guard let window = keyWindow() else { return }
    if let field = secureField {
      field.isSecureTextEntry = true
      return
    }
    let field = UITextField()
    field.isSecureTextEntry = true
    field.isUserInteractionEnabled = false
    window.addSubview(field)
    originalSuperlayer = window.layer.superlayer
    originalSuperlayer?.addSublayer(field.layer)
    field.layer.sublayers?.first?.addSublayer(window.layer)
    secureField = field
  }

  func disableSecureField() {
    secureEnabled = false
    hideBlur()
    if let window = keyWindow() {
      originalSuperlayer?.addSublayer(window.layer)
    }
    if let field = secureField {
      field.isSecureTextEntry = false
      field.layer.removeFromSuperlayer()
      field.removeFromSuperview()
    }
    secureField = nil
    originalSuperlayer = nil
  }

  private func keyWindow() -> UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap(\.windows)
      .first(where: \.isKeyWindow)
      ?? UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene }).first?.windows.first
  }
}

final class HapticBridge {
  private var engine: CHHapticEngine?

  func attach(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "app.ark8.messenger/haptics", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "play" {
          let pattern = (call.arguments as? [String: Any])?["pattern"] as? String ?? "nudge"
          if pattern == "nudge" {
            self.playNudge()
            result(true)
          } else {
            result(false)
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func playNudge() {
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
    do {
      if engine == nil {
        engine = try CHHapticEngine()
        try engine?.start()
      }
      func tap(_ time: TimeInterval, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
          eventType: .hapticTransient,
          parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
          ],
          relativeTime: time
        )
      }
      let events = [
        tap(0.08, 1.0, 0.9),
        tap(0.21, 1.0, 0.85),
        tap(0.38, 1.0, 0.95),
        tap(0.60, 1.0, 1.0),
        tap(0.91, 1.0, 0.92),
        tap(1.06, 1.0, 0.88),
        tap(1.25, 1.0, 0.96),
        tap(1.49, 1.0, 1.0),
      ]
      let hapticPattern = try CHHapticPattern(events: events, parameters: [])
      let player = try engine?.makePlayer(with: hapticPattern)
      try player?.start(atTime: 0)
    } catch {
      AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
  }
}

final class NearbyBridge: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
  private var sink: FlutterEventSink?
  private var peerId: MCPeerID?
  private var session: MCSession?
  private var advertiser: MCNearbyServiceAdvertiser?
  private var browser: MCNearbyServiceBrowser?
  private var found: [String: MCPeerID] = [:]
  private let serviceType = "ark8-nearby"

  func attach(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "app.ark8.messenger/nearby", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "start":
          self.start()
          result(true)
        case "stop":
          self.stop()
          result(true)
        case "advertise":
          let pin = (call.arguments as? [String: Any])?["pin"] as? String ?? "ARK8"
          self.advertise(pin: pin)
          result(true)
        case "discover":
          result(self.found.map { ["id": $0.key, "pin": $0.key] })
        case "send":
          let args = call.arguments as? [String: Any]
          let peer = args?["peerId"] as? String ?? ""
          if let data = args?["frame"] as? FlutterStandardTypedData {
            self.send(peerId: peer, data: data.data)
          }
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    FlutterEventChannel(name: "app.ark8.messenger/nearby_events", binaryMessenger: messenger)
      .setStreamHandler(EventSinkHandler { sink in self.sink = sink })
  }

  private func start() {
    if peerId == nil {
      peerId = MCPeerID(displayName: UIDevice.current.name)
      session = MCSession(peer: peerId!, securityIdentity: nil, encryptionPreference: .required)
      session?.delegate = self
    }
  }

  private func advertise(pin: String) {
    start()
    advertiser = MCNearbyServiceAdvertiser(peer: peerId!, discoveryInfo: ["pin": pin], serviceType: serviceType)
    advertiser?.delegate = self
    advertiser?.startAdvertisingPeer()
    browser = MCNearbyServiceBrowser(peer: peerId!, serviceType: serviceType)
    browser?.delegate = self
    browser?.startBrowsingForPeers()
  }

  private func stop() {
    advertiser?.stopAdvertisingPeer()
    browser?.stopBrowsingForPeers()
    session?.disconnect()
  }

  private func send(peerId: String, data: Data) {
    guard let peer = found[peerId], let session else { return }
    try? session.send(data, toPeers: [peer], with: .reliable)
  }

  func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {}
  func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
    sink?(["peerId": peerID.displayName, "frame": FlutterStandardTypedData(bytes: data)])
  }
  func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
  func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
  func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

  func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
    invitationHandler(true, session)
  }

  func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String : String]?) {
    found[peerID.displayName] = peerID
    browser.invitePeer(peerID, to: session!, withContext: nil, timeout: 10)
  }

  func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
    found.removeValue(forKey: peerID.displayName)
  }
}

final class EventSinkHandler: NSObject, FlutterStreamHandler {
  let onListenSink: (FlutterEventSink?) -> Void
  init(_ onListenSink: @escaping (FlutterEventSink?) -> Void) {
    self.onListenSink = onListenSink
  }
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    onListenSink(events)
    return nil
  }
  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    onListenSink(nil)
    return nil
  }
}
