import Flutter
import UIKit
import AutomaticAssessmentConfiguration

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var assessment: AnyObject?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ application: UIApplication,
    shouldAllowExtensionPointIdentifier extensionPointIdentifier: UIApplication.ExtensionPointIdentifier
  ) -> Bool {
    // Keyboard ujian bawaan aplikasi — blokir keyboard pihak ketiga saat ujian aktif.
    if #available(iOS 13.4, *), extensionPointIdentifier == .keyboard,
       let controller = assessment as? MarkazAssessment, controller.isRestricted {
      return false
    }
    return true
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MarkazExam") {
      let channel = FlutterMethodChannel(name: "markaz/exam", binaryMessenger: registrar.messenger())
      if #available(iOS 13.4, *) {
        let controller = MarkazAssessment(channel: channel)
        assessment = controller
        channel.setMethodCallHandler { [weak controller] call, reply in
          controller?.handle(call, reply: reply)
        }
      } else {
        channel.setMethodCallHandler { _, reply in
          reply(FlutterError(code: "unsupported", message: "Ujian memerlukan iOS 13.4 atau lebih baru.", details: nil))
        }
      }
    }
  }
}

@available(iOS 13.4, *)
final class MarkazAssessment: NSObject, AEAssessmentSessionDelegate {
  private let channel: FlutterMethodChannel
  private var session: AEAssessmentSession?
  private var beginReply: FlutterResult?
  private var ending = false
  private var endReply: FlutterResult?
  private var byodGuarded = false
  private var observers: [NSObjectProtocol] = []

  var isRestricted: Bool { session != nil || beginReply != nil || byodGuarded }

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    switch call.method {
    case "active":
      let screenSafe = !UIScreen.main.isCaptured
      reply((session?.isActive == true || byodGuarded) && screenSafe)
    case "begin":
      if session?.isActive == true || byodGuarded {
        if UIScreen.main.isCaptured {
          reply(FlutterError(code: "screen_captured", message: "Matikan perekaman layar atau AirPlay sebelum memulai ujian.", details: nil))
          return
        }
        reply(true)
        return
      }
      guard beginReply == nil && endReply == nil && !ending else {
        reply(FlutterError(code: "busy", message: "Mode ujian sedang disiapkan.", details: nil))
        return
      }
      if UIScreen.main.isCaptured {
        reply(FlutterError(code: "screen_captured", message: "Matikan perekaman layar atau AirPlay sebelum memulai ujian.", details: nil))
        return
      }
      beginReply = reply
      let next = AEAssessmentSession(configuration: AEAssessmentConfiguration())
      session = next
      next.delegate = self
      next.begin()
    case "end":
      stopByodMonitoring()
      guard let current = session else {
        UIApplication.shared.isIdleTimerDisabled = false
        reply(nil)
        return
      }
      guard endReply == nil else {
        reply(FlutterError(code: "busy", message: "Sedang menutup mode ujian.", details: nil))
        return
      }
      endReply = reply
      if !ending {
        ending = true
        current.end()
      }
    default:
      reply(FlutterMethodNotImplemented)
    }
  }

  private func startByodMonitoring() {
    byodGuarded = true
    UIApplication.shared.isIdleTimerDisabled = true
    let nc = NotificationCenter.default
    observers.append(
      nc.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
        guard let self = self, self.byodGuarded else { return }
        if UIScreen.main.isCaptured {
          self.stopByodMonitoring()
          self.channel.invokeMethod("interrupted", arguments: "screen_captured")
        }
      }
    )
    observers.append(
      nc.addObserver(forName: UIApplication.userDidTakeScreenshotNotification, object: nil, queue: .main) { [weak self] _ in
        guard let self = self, self.byodGuarded else { return }
        self.channel.invokeMethod("violation", arguments: [
          "type": "screenshot",
          "message": "Percobaan screenshot terdeteksi saat ujian.",
        ])
      }
    )
    observers.append(
      nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
        guard let self = self, self.byodGuarded else { return }
        self.channel.invokeMethod("violation", arguments: [
          "type": "focus_lost",
          "message": "Fokus layar berpindah keluar dari aplikasi ujian.",
        ])
      }
    )
  }

  private func stopByodMonitoring() {
    byodGuarded = false
    for obs in observers {
      NotificationCenter.default.removeObserver(obs)
    }
    observers.removeAll()
  }

  func assessmentSessionDidBegin(_ session: AEAssessmentSession) {
    UIApplication.shared.isIdleTimerDisabled = true
    let reply = beginReply
    beginReply = nil
    reply?(true)
  }

  func assessmentSession(_ session: AEAssessmentSession, failedToBeginWithError error: Error) {
    self.session = nil
    let reply = beginReply
    beginReply = nil
    // Fallback BYOD: bila perangkat/provisioning belum memiliki entitlement Apple AAC,
    // aktifkan pengawasan lifecycle + screen recording + screenshot untuk HP pribadi.
    startByodMonitoring()
    reply?(true)
  }

  func assessmentSession(_ session: AEAssessmentSession, wasInterruptedWithError error: Error) {
    channel.invokeMethod("interrupted", arguments: nil)
    if !ending {
      ending = true
      session.end()
    }
  }

  func assessmentSessionDidEnd(_ session: AEAssessmentSession) {
    stopByodMonitoring()
    UIApplication.shared.isIdleTimerDisabled = false
    self.session = nil
    ending = false
    let reply = endReply
    endReply = nil
    reply?(nil)
    let start = beginReply
    beginReply = nil
    start?(FlutterError(code: "interrupted", message: "Persiapan ujian terhenti.", details: nil))
  }
}
