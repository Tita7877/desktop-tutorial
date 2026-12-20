import 'dart:async';

import 'package:flutter/services.dart';

import '../models/connection_state.dart';

/// MethodChannel wrapper around the native VPN implementation.
///
/// Android: VpnService + libXray (Xray-core) + native TUN fd.
/// iOS: NetworkExtension + SwiftyXrayKit (Xray-core).
class VpnBridge {
  VpnBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('titavpncl/vpn');

  final MethodChannel _channel;
  bool _available = true;

  bool get available => _available;

  Future<Map<String, dynamic>> init({bool loadXray = true}) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('init', {
        'loadXray': loadXray,
      });
      _available = true;
      return map ?? <String, dynamic>{};
    } on MissingPluginException {
      _available = false;
      return <String, dynamic>{};
    } on PlatformException catch (e) {
      _available = false;
      return <String, dynamic>{'error': e.message ?? e.code};
    }
  }

  Future<String?> coreVersion() async {
    if (!_available) return null;
    try {
      return await _channel.invokeMethod<String>('version');
    } catch (_) {
      return null;
    }
  }

  Future<CoreStatus> status() async {
    if (!_available) return CoreStatus.disconnected;
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('status');
      if (map == null) return CoreStatus.disconnected;
      return CoreStatus.fromMap(map);
    } catch (_) {
      return CoreStatus.disconnected;
    }
  }

  Future<CoreStatus> connect({
    required String configJson,
    required String label,
    bool ipv6 = false,
    bool sniffing = true,
  }) async {
    if (!_available) {
      throw PlatformException(
        code: 'unavailable',
        message:
            'Нативный VPN-модуль недоступен. Соберите приложение для '
            'Android или iOS.',
      );
    }
    final map = await _channel
        .invokeMapMethod<String, dynamic>('connect', {
          'config': configJson,
          'label': label,
          'ipv6': ipv6,
          'sniffing': sniffing,
        })
        .timeout(const Duration(seconds: 45));
    if (map == null) return CoreStatus.disconnected;
    return CoreStatus.fromMap(map);
  }

  Future<void> disconnect() async {
    if (!_available) return;
    try {
      await _channel.invokeMethod('disconnect');
    } catch (_) {
      // Best effort: the service may already be gone.
    }
  }

  Future<List<CoreLog>> logs({int afterId = 0}) async {
    if (!_available) return const [];
    try {
      final list = await _channel.invokeListMethod<dynamic>('logs', {
        'afterId': afterId,
      });
      if (list == null) return const [];
      return list
          .whereType<Map>()
          .map((e) => CoreLog.fromMap(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> clearLogs() async {
    if (!_available) return;
    try {
      await _channel.invokeMethod('clearLogs');
    } catch (_) {}
  }

  Future<int> measureDelay({
    required String configJson,
    String url = 'https://www.gstatic.com/generate_204',
  }) async {
    if (!_available) return -1;
    try {
      final value = await _channel.invokeMethod<int>('measureDelay', {
        'config': configJson,
        'url': url,
      });
      return value ?? -1;
    } catch (_) {
      return -1;
    }
  }

  Future<void> openSystemVpnSettings() async {
    if (!_available) return;
    try {
      await _channel.invokeMethod('openSettings');
    } catch (_) {}
  }
}
