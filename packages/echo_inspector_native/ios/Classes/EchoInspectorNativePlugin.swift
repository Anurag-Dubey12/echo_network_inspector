import Flutter
import Foundation

public final class EchoInspectorNativePlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private static let lock = NSLock()
  private static var registration: (UUID, FlutterEventSink, Int)?
  private var registrationId: UUID?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterEventChannel(
      name: "dev.echo.inspector/native_traffic",
      binaryMessenger: registrar.messenger()
    )
    channel.setStreamHandler(EchoInspectorNativePlugin())
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
      -> FlutterError? {
    let id = UUID()
    let options = arguments as? [String: Any]
    let bodyLimit = (options?["maxBodyBytes"] as? NSNumber)?.intValue ?? 0
    registrationId = id
    Self.lock.lock()
    Self.registration = (id, events, bodyLimit)
    Self.lock.unlock()
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    clearListener()
    return nil
  }

  deinit {
    clearListener()
  }

  private func clearListener() {
    guard let id = registrationId else { return }
    Self.lock.lock()
    if Self.registration?.0 == id { Self.registration = nil }
    Self.lock.unlock()
    registrationId = nil
  }

  /// The largest body to copy, or 0 when the app did not ask for headers and bodies.
  static func bodyLimit() -> Int {
    lock.lock()
    defer { lock.unlock() }
    return registration?.2 ?? 0
  }

  static func listener() -> UUID? {
    lock.lock()
    defer { lock.unlock() }
    return registration?.0
  }

  static func emit(_ event: [String: Any], listener id: UUID) {
    DispatchQueue.main.async {
      lock.lock()
      let sink = registration.flatMap { $0.0 == id ? $0.1 : nil }
      lock.unlock()
      sink?(event)
    }
  }
}
