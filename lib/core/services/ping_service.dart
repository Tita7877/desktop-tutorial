import 'dart:io';

import '../models/proxy_profile.dart';

class PingService {
  static Future<int> tcpPing(
    ProxyProfile profile, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final stopwatch = Stopwatch()..start();
    Socket? socket;
    try {
      socket = await Socket.connect(
        profile.host,
        profile.port,
        timeout: timeout,
      );
      return stopwatch.elapsedMilliseconds;
    } catch (_) {
      return -1;
    } finally {
      socket?.destroy();
    }
  }
}
