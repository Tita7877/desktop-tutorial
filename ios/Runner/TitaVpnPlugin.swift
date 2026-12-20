import Flutter
import NetworkExtension
import UIKit

/// Flutter bridge for the iOS Network Extension.
final class TitaVpnPlugin: NSObject, FlutterPlugin {
  private static let appGroupId = "group.com.titavpncl.titavpncl"
  private static let providerBundleId = "com.titavpncl.titavpncl.PacketTunnel"

  private let defaults = UserDefaults(suiteName: TitaVpnPlugin.appGroupId)
  private var manager: NETunnelProviderManager?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "titavpncl/vpn",
      binaryMessenger: registrar.messenger()
    )
    let instance = TitaVpnPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "init":
      result([
        "version": "Xray-core (iOS)",
        "state": currentStateName(),
      ])
    case "version":
      result("Xray-core (iOS)")
    case "status":
      loadManager { manager in
        self.manager = manager
        result(self.statusMap(manager: manager))
      }
    case "connect":
      guard let args = call.arguments as? [String: Any],
            let config = args["config"] as? String,
            !config.isEmpty else {
        result(FlutterError(code: "bad_config", message: "Пустой конфиг VPN", details: nil))
        return
      }
      let label = (args["label"] as? String) ?? "TitaVpnCL"
      let ipv6 = (args["ipv6"] as? Bool) ?? false
      let sniffing = (args["sniffing"] as? Bool) ?? true
      connect(config: config, label: label, ipv6: ipv6, sniffing: sniffing, result: result)
    case "disconnect":
      disconnect(result: result)
    case "logs":
      let afterId = ((call.arguments as? [String: Any])?["afterId"] as? NSNumber)?.intValue ?? 0
      let logs = (defaults?.array(forKey: "vpn.logs") as? [[String: Any]]) ?? []
      let filtered = logs.filter {
        (($0["id"] as? NSNumber)?.intValue ?? 0) > afterId
      }
      result(filtered)
    case "clearLogs":
      defaults?.set([], forKey: "vpn.logs")
      defaults?.synchronize()
      result(nil)
    case "measureDelay":
      // Measuring in the app process would start a second Xray runtime; the
      // UI uses TCP reachability for iOS instead.
      result(-1)
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Connect / disconnect

  private func connect(
    config: String,
    label: String,
    ipv6: Bool,
    sniffing: Bool,
    result: @escaping FlutterResult
  ) {
    loadManager { existing in
      let manager = existing ?? NETunnelProviderManager()
      manager.localizedDescription = "TitaVpnCL"
      manager.isEnabled = true

      let proto = NETunnelProviderProtocol()
      proto.serverAddress = label
      proto.providerBundleIdentifier = TitaVpnPlugin.providerBundleId
      proto.providerConfiguration = [
        "config": config,
        "label": label,
        "ipv6": ipv6,
        "sniffing": sniffing,
      ]
      manager.protocolConfiguration = proto

      self.resetSession(label: label)
      self.manager = manager

      manager.saveToPreferences { error in
        if let error {
          DispatchQueue.main.async {
            self.writeError(error.localizedDescription)
            result(FlutterError(
              code: "save_failed",
              message: error.localizedDescription,
              details: nil
            ))
          }
          return
        }

        manager.loadFromPreferences { loadError in
          if let loadError {
            DispatchQueue.main.async {
              self.writeError(loadError.localizedDescription)
              result(FlutterError(
                code: "load_failed",
                message: loadError.localizedDescription,
                details: nil
              ))
            }
            return
          }

          do {
            try manager.connection.startVPNTunnel()
            DispatchQueue.main.async {
              result(self.statusMap(manager: manager))
            }
          } catch {
            DispatchQueue.main.async {
              self.writeError(error.localizedDescription)
              result(FlutterError(
                code: "start_failed",
                message: error.localizedDescription,
                details: nil
              ))
            }
          }
        }
      }
    }
  }

  private func disconnect(result: @escaping FlutterResult) {
    loadManager { manager in
      self.manager = manager
      manager?.connection.stopVPNTunnel()
      self.defaults?.set("disconnecting", forKey: "vpn.state")
      self.defaults?.set(nil, forKey: "vpn.error")
      self.defaults?.synchronize()
      result(nil)
    }
  }

  // MARK: - Status

  private func loadManager(completion: @escaping (NETunnelProviderManager?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { managers, _ in
      let ours = managers?.first { manager in
        (manager.protocolConfiguration as? NETunnelProviderProtocol)?
          .providerBundleIdentifier == TitaVpnPlugin.providerBundleId
      }
      DispatchQueue.main.async {
        completion(ours)
      }
    }
  }

  private func statusMap(manager: NETunnelProviderManager?) -> [String: Any] {
    var state = "disconnected"
    if let manager {
      switch manager.connection.status {
      case .connected:
        state = "connected"
      case .connecting, .reasserting:
        state = "connecting"
      case .disconnecting:
        state = "disconnecting"
      case .invalid, .disconnected:
        state = "disconnected"
      @unknown default:
        state = "disconnected"
      }
    }

    let error = defaults?.string(forKey: "vpn.error") ?? ""
    if state == "disconnected" && !error.isEmpty {
      state = "error"
    }
    if state == "connected" {
      let since = defaults?.double(forKey: "vpn.since") ?? 0
      if since <= 0 {
        defaults?.set(Date().timeIntervalSince1970 * 1000, forKey: "vpn.since")
      }
    }

    return [
      "state": state,
      "label": defaults?.string(forKey: "vpn.label") ?? "TitaVpnCL",
      "error": error,
      "since": defaults?.double(forKey: "vpn.since") ?? 0,
      "rxTotal": (defaults?.object(forKey: "vpn.rx") as? NSNumber)?.int64Value ?? 0,
      "txTotal": (defaults?.object(forKey: "vpn.tx") as? NSNumber)?.int64Value ?? 0,
    ]
  }

  private func currentStateName() -> String {
    guard let manager else { return "disconnected" }
    switch manager.connection.status {
    case .connected: return "connected"
    case .connecting, .reasserting: return "connecting"
    case .disconnecting: return "disconnecting"
    default: return "disconnected"
    }
  }

  private func resetSession(label: String) {
    defaults?.set("connecting", forKey: "vpn.state")
    defaults?.set(label, forKey: "vpn.label")
    defaults?.set(nil, forKey: "vpn.error")
    defaults?.set(0.0, forKey: "vpn.since")
    defaults?.set(0, forKey: "vpn.rx")
    defaults?.set(0, forKey: "vpn.tx")
    defaults?.set([], forKey: "vpn.logs")
    defaults?.synchronize()
  }

  private func writeError(_ message: String) {
    defaults?.set("error", forKey: "vpn.state")
    defaults?.set(message, forKey: "vpn.error")
    defaults?.synchronize()
  }
}
