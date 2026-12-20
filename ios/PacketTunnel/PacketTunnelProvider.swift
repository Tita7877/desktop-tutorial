import Foundation
import NetworkExtension
import MXray

/// Runs Xray-core inside Apple's Packet Tunnel extension.
///
/// MXray creates the socketpair and injects a TUN inbound tagged `in_proxy`;
/// our Flutter-built config only supplies outbounds, routing and DNS, so it
/// works unchanged on Android and iOS. MXray's Apple build includes VLESS,
/// VMess, Trojan and Shadowsocks outbounds (full Xray-core 26.11.9).
final class PacketTunnelProvider: NEPacketTunnelProvider {
  private static let appGroup = "group.com.titavpncl.titavpncl"

  private lazy var defaults = UserDefaults(suiteName: PacketTunnelProvider.appGroup)
  private var bridge: XrayBridge?
  private var statsTimer: DispatchSourceTimer?
  private var totalRx: Int64 = 0
  private var totalTx: Int64 = 0
  private var startedAt: Double = 0

  private let logLock = NSLock()
  private lazy var nextLogId: Int = {
    let logs = (defaults?.array(forKey: "vpn.logs") as? [[String: Any]]) ?? []
    let maxId = logs.compactMap { ($0["id"] as? NSNumber)?.intValue }.max() ?? 0
    return maxId + 1
  }()

  override func startTunnel(
    options: [String: NSObject]?,
    completionHandler: @escaping (Error?) -> Void
  ) {
    guard let proto = protocolConfiguration as? NETunnelProviderProtocol,
          let config = proto.providerConfiguration?["config"] as? String,
          !config.isEmpty else {
      completeWithError(
        "Не передан конфиг Xray",
        completionHandler: completionHandler
      )
      return
    }

    let sniffing = (proto.providerConfiguration?["sniffing"] as? Bool) ?? true
    let label = (proto.providerConfiguration?["label"] as? String) ?? "TitaVpnCL"

    defaults?.set("connecting", forKey: "vpn.state")
    defaults?.set(label, forKey: "vpn.label")
    defaults?.set(nil, forKey: "vpn.error")
    defaults?.set(0, forKey: "vpn.rx")
    defaults?.set(0, forKey: "vpn.tx")
    defaults?.set(Date().timeIntervalSince1970 * 1000, forKey: "vpn.since")
    defaults?.synchronize()

    setTunnelNetworkSettings(makeNetworkSettings()) { [weak self] error in
      guard let self else { return }
      if let error {
        self.completeWithError(
          "Не удалось настроить TUN: \(error.localizedDescription)",
          completionHandler: completionHandler
        )
        return
      }

      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let dataDir = self.containerURL()
          let finalConfig = dataDir.appendingPathComponent("xray-final.json")
          let bridge = XrayBridge(packetFlow: self.packetFlow)
          bridge.tunMTU = 1400
          bridge.onPacketPathFailure = { [weak self] reason in
            self?.appendLog("Пакетный канал остановлен: \(reason)")
          }
          let sniff = SniffingConfiguration(
            destOverride: ["http", "tls", "quic"],
            enabled: sniffing,
            routeOnly: true,
            domainsExcluded: [],
            metadataOnly: false
          )

          try bridge.start(
            config: .json(config),
            dataDir: dataDir,
            finalConfigPath: finalConfig,
            sniffing: sniff,
            preset: .mobile
          )

          self.bridge = bridge
          self.startedAt = Date().timeIntervalSince1970
          self.totalRx = 0
          self.totalTx = 0
          self.defaults?.set(true, forKey: "vpn.connected")
          self.defaults?.set("connected", forKey: "vpn.state")
          self.defaults?.set(self.startedAt * 1000, forKey: "vpn.since")
          self.defaults?.synchronize()
          self.appendLog("Туннель запущен (\(label))")
          self.startStatsTimer()

          DispatchQueue.main.async {
            completionHandler(nil)
          }
        } catch {
          self.completeWithError(
            "Xray не запустился: \(error.localizedDescription)",
            completionHandler: completionHandler
          )
        }
      }
    }
  }

  override func stopTunnel(
    with reason: NEProviderStopReason,
    completionHandler: @escaping () -> Void
  ) {
    statsTimer?.cancel()
    statsTimer = nil
    bridge?.stop()
    bridge = nil
    defaults?.set(false, forKey: "vpn.connected")
    defaults?.set("disconnected", forKey: "vpn.state")
    // Keep vpn.error: the app turns a disconnected state with an error into
    // an explicit error card. A manual disconnect clears it from the app side.
    defaults?.synchronize()
    appendLog("Туннель остановлен (reason \(reason.rawValue))")
    completionHandler()
  }

  // MARK: - Network settings

  private func makeNetworkSettings() -> NEPacketTunnelNetworkSettings {
    let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
    settings.mtu = 1400

    let ipv4 = NEIPv4Settings(
      addresses: ["10.8.0.2"],
      subnetMasks: ["255.255.255.255"]
    )
    ipv4.includedRoutes = [NEIPv4Route.default()]
    ipv4.excludedRoutes = [
      NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
      NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
      NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0"),
      NEIPv4Route(destinationAddress: "169.254.0.0", subnetMask: "255.255.0.0"),
    ]
    settings.ipv4Settings = ipv4

    // Always route IPv6 into the tunnel: when the user disables IPv6 the
    // generated routing rules block it, which prevents leaks.
    let ipv6 = NEIPv6Settings(
      addresses: ["fd00:2::2"],
      networkPrefixLengths: [NSNumber(value: 128)]
    )
    ipv6.includedRoutes = [NEIPv6Route.default()]
    ipv6.excludedRoutes = [
      NEIPv6Route(
        destinationAddress: "fc00::",
        networkPrefixLength: NSNumber(value: 7)
      ),
      NEIPv6Route(
        destinationAddress: "fe80::",
        networkPrefixLength: NSNumber(value: 10)
      ),
    ]
    settings.ipv6Settings = ipv6

    settings.dnsSettings = NEDNSSettings(servers: ["1.1.1.1", "8.8.8.8"])
    return settings
  }

  // MARK: - Stats & logging

  private func startStatsTimer() {
    statsTimer?.cancel()
    let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
    timer.schedule(
      deadline: .now() + .seconds(2),
      repeating: .seconds(2),
      leeway: .milliseconds(200)
    )
    timer.setEventHandler { [weak self] in
      guard let self, let bridge = self.bridge else { return }
      let stats = bridge.getAndClearStats()
      self.totalRx += stats.received
      self.totalTx += stats.sent
      self.defaults?.set(self.totalRx, forKey: "vpn.rx")
      self.defaults?.set(self.totalTx, forKey: "vpn.tx")
      self.defaults?.synchronize()
    }
    timer.resume()
    statsTimer = timer
  }

  private func appendLog(_ raw: String) {
    let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty || clean.contains("###") {
      return
    }
    logLock.lock()
    defer { logLock.unlock() }

    var logs = (defaults?.array(forKey: "vpn.logs") as? [[String: Any]]) ?? []
    logs.append([
      "id": nextLogId,
      "message": String(clean.prefix(2000)),
      "time": Int(Date().timeIntervalSince1970 * 1000),
    ])
    nextLogId += 1
    if logs.count > 200 {
      logs.removeFirst(logs.count - 200)
    }
    defaults?.set(logs, forKey: "vpn.logs")
    defaults?.synchronize()
  }

  private func completeWithError(
    _ message: String,
    completionHandler: @escaping (Error?) -> Void
  ) {
    defaults?.set("error", forKey: "vpn.state")
    defaults?.set(message, forKey: "vpn.error")
    defaults?.synchronize()
    appendLog(message)
    let error = NSError(
      domain: "com.titavpncl.app",
      code: 1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
    DispatchQueue.main.async {
      completionHandler(error)
    }
  }

  private func containerURL() -> URL {
    if let url = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: PacketTunnelProvider.appGroup
    ) {
      return url
    }
    return FileManager.default.temporaryDirectory
  }
}
