import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:titavpncl/core/models/connection_state.dart';
import 'package:titavpncl/core/services/app_controller.dart';
import 'package:titavpncl/core/services/storage_service.dart';
import 'package:titavpncl/core/services/vpn_bridge.dart';

class _FakeVpnBridge extends VpnBridge {
  bool connected = false;
  int connectCalls = 0;

  @override
  bool get available => true;

  @override
  Future<Map<String, dynamic>> init({bool loadXray = true}) async => {
    'version': 'test-core',
  };

  @override
  Future<CoreStatus> status() async => connected
      ? const CoreStatus(phase: ConnectionPhase.connected, label: 'test')
      : CoreStatus.disconnected;

  @override
  Future<CoreStatus> connect({
    required String configJson,
    required String label,
    bool ipv6 = false,
    bool sniffing = true,
  }) async {
    connectCalls++;
    // The native side starts connecting asynchronously; at this point status
    // is still "connecting". Polling must not stop on an old snapshot.
    return const CoreStatus(phase: ConnectionPhase.connecting, label: 'test');
  }

  @override
  Future<void> disconnect() async {
    connected = false;
  }

  @override
  Future<List<CoreLog>> logs({int afterId = 0}) async => const [];

  @override
  Future<void> clearLogs() async {}

  @override
  Future<int> measureDelay({
    required String configJson,
    String url = 'https://www.gstatic.com/generate_network',
  }) async => -1;

  @override
  Future<void> openSystemVpnSettings() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'polling starts after connect response and reaches connected state',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final bridge = _FakeVpnBridge();
      final controller = AppController(
        storage: storage,
        bridge: bridge,
        useDesktopEngine: false,
      );

      await controller.init();
      await controller.importLinks(
        'vless://11111111-2222-3333-4444-555555555555@127.0.0.1:1'
        '?security=tls&type=ws&path=%2Fws#Test',
      );

      final started = await controller.connect();
      expect(started, isTrue);
      expect(bridge.connectCalls, 1);
      expect(controller.phase, ConnectionPhase.connecting);

      // Simulate the native service finishing its startup.
      bridge.connected = true;
      await Future<void>.delayed(const Duration(milliseconds: 1400));

      expect(controller.phase, ConnectionPhase.connected);
      controller.dispose();
    },
  );
}
