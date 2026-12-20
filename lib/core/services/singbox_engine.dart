import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sing_box/sing_box.dart';

import '../config/xray_config_builder.dart';
import '../models/app_settings.dart';
import '../models/connection_state.dart';

/// Second VPN engine. sing-box is used for protocols and transports that
/// Xray-core does not implement: Hysteria2, TUIC, WireGuard, AnyTLS, etc.
///
/// The plugin owns its own Android VpnService / iOS Packet Tunnel. Only one
/// engine may run at a time, so AppController stops the other one first.
class SingBoxEngine {
  bool _initialized = false;
  bool _initializing = false;
  bool _available = true;
  StreamSubscription<SingBoxLogEntry>? _logSubscription;
  final List<CoreLog> _logs = [];
  int _nextLogId = 1;

  bool get available => _available;

  void dispose() {
    _logSubscription?.cancel();
    _logSubscription = null;
  }

  Future<bool> init() async {
    if (_initialized) return true;
    if (kIsWeb) {
      _available = false;
      return false;
    }
    if (_initializing) {
      while (_initializing) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return _initialized;
    }
    _initializing = true;
    try {
      // Android ships libbox with its automatic System.loadLibrary("box")
      // removed: Xray-core also bundles a gomobile runtime, and two Go
      // runtimes cannot share one process. The selected core is loaded here,
      // once, before any bindings are touched.
      if (Platform.isAndroid) {
        await const MethodChannel('titavpncl/vpn')
            .invokeMethod<bool>('loadSingBox');
      }
      await SingBox.instance.initialize(
        const SingBoxOptions(
          logMaxLines: 2000,
          android: SingBoxAndroidOptions(
            notificationTitle: 'TitaVpnCL',
            notificationContent: 'VPN подключён',
            notificationIcon: 'ic_stat_penguin',
            showTrafficInNotification: true,
            stopActionTitle: 'Отключить',
          ),
          ios: SingBoxIosOptions(profileName: 'TitaVpnCL'),
        ),
      );
      await SingBox.instance.saveSettings(
        const SingBoxSettings(autoConnectOnStart: false),
      );
      _logSubscription = SingBox.instance.watchLogs().listen(
        _onLog,
        onError: (_) {},
      );
      _initialized = true;
      _available = true;
      _addLog('sing-box готов');
      return true;
    } catch (e) {
      _available = false;
      _addLog('sing-box недоступен: $e');
      return false;
    } finally {
      _initializing = false;
    }
  }

  Future<CoreStatus> connect(
    String link, {
    required AppSettings settings,
  }) async {
    if (!await init()) {
      throw StateError(
        'sing-box недоступен в этой сборке. Проверьте установку ядра.',
      );
    }
    try {
      await SingBox.instance.requestNotificationPermission();
    } catch (_) {
      // Notification permission is not required for the tunnel itself.
    }
    final rules = SingBoxRoutingRules(
      // Both modes send traffic through the proxy; "smart" additionally
      // keeps the LAN and the local network out of the tunnel.
      mode: SingBoxRoutingMode.proxyAll,
      bypassLan: settings.routingMode == RoutingMode.smart,
      blockedDomains: settings.blockAds
          ? XrayConfigBuilder.adBlockDomains
          : const [],
      dnsServers: [settings.dnsMode.dohUrl],
      ipVersion: settings.ipv6Enabled
          ? SingBoxIpVersion.dual
          : SingBoxIpVersion.ipv4,
    );
    final options = SingBoxConfigOptions(
      tun: SingBoxTunOptions(enableIpv6: settings.ipv6Enabled),
      dns: SingBoxDnsOptions(remote: settings.dnsMode.dohUrl),
      sniff: settings.sniffing,
    );
    await SingBox.instance
        .connect(link, rules: rules, options: options)
        .timeout(const Duration(seconds: 60));
    return status();
  }

  Future<void> disconnect() async {
    if (!_initialized) return;
    try {
      await SingBox.instance.disconnect();
    } catch (_) {
      // The tunnel may already be stopped.
    }
  }

  Future<CoreStatus> status() async {
    if (!_initialized) return CoreStatus.disconnected;
    final state = SingBox.instance.state;
    final phase = switch (state.status) {
      SingBoxConnectionStatus.connected => ConnectionPhase.connected,
      SingBoxConnectionStatus.connecting => ConnectionPhase.connecting,
      SingBoxConnectionStatus.disconnecting => ConnectionPhase.disconnecting,
      SingBoxConnectionStatus.disconnected => ConnectionPhase.disconnected,
    };

    var rx = 0;
    var tx = 0;
    if (phase == ConnectionPhase.connected) {
      try {
        final stats = await SingBox.instance.getConnectionStats();
        rx = stats.downloadTotal;
        tx = stats.uploadTotal;
      } catch (_) {
        // Statistics are optional; keep the status usable without them.
      }
    }

    return CoreStatus(
      phase: phase,
      error: state.error,
      since: state.startedAt,
      rxTotal: rx,
      txTotal: tx,
    );
  }

  Future<void> openSettings() async {
    if (!_initialized) return;
    try {
      await SingBox.instance.openVpnSettings();
    } catch (_) {}
  }

  String? get version {
    final info = SingBox.instance.runtimeInfo;
    if (info == null) return null;
    return 'sing-box ${info.singBoxVersion}';
  }

  List<CoreLog> logs(int afterId) {
    return _logs.where((log) => log.id > afterId).toList();
  }

  Future<void> clearLogs() async {
    _logs.clear();
    _nextLogId = 1;
    if (!_initialized) return;
    try {
      await SingBox.instance.clearLogs();
    } catch (_) {}
  }

  void _onLog(SingBoxLogEntry entry) {
    final message = entry.plainMessage.trim();
    if (message.isEmpty) return;
    _logs.add(
      CoreLog(
        id: _nextLogId++,
        message: message.length > 2000 ? message.substring(0, 2000) : message,
        time: entry.receivedAt,
      ),
    );
    if (_logs.length > 400) {
      _logs.removeRange(0, _logs.length - 400);
    }
  }

  void _addLog(String message) {
    _logs.add(
      CoreLog(id: _nextLogId++, message: message, time: DateTime.now()),
    );
    if (_logs.length > 400) {
      _logs.removeRange(0, _logs.length - 400);
    }
  }
}
