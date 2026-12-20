import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:titavpncl/core/models/app_settings.dart';
import 'package:titavpncl/core/models/connection_state.dart';
import 'package:titavpncl/core/parsers/link_parser.dart';
import 'package:titavpncl/core/services/app_controller.dart';
import 'package:titavpncl/core/services/desktop_engine.dart';
import 'package:titavpncl/core/services/storage_service.dart';
import 'package:titavpncl/core/services/vpn_bridge.dart';

const _uuid = '11111111-1111-1111-1111-111111111111';

// A server that does not exist: the point is that the engine starts, accepts
// the config and opens its local proxy port. Traffic is not tested.
const _link =
    'vless://$_uuid@127.0.0.1:9?type=tcp&security=none&encryption=none#Local';

void main() {
  test('desktop sing-box starts and opens the local proxy', () async {
    if (!DesktopEngine.supported) return;
    final engine = DesktopEngine();
    expect(await engine.init(), isTrue, reason: 'engine binaries missing');

    final profile = LinkParser.parseOne(_link);
    final status = await engine.connect(
      profile,
      const AppSettings(core: VpnCore.singbox, systemProxy: false),
      tun: false,
      verifyTraffic: false,
    );
    expect(status.phase, ConnectionPhase.connected);
    expect(engine.logs(0), isNotEmpty);
    expect(await _portOpen(engine.proxyPort), isTrue);

    await engine.disconnect();
    expect((await engine.status()).phase, ConnectionPhase.disconnected);
    engine.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('desktop Xray starts with a JSON profile', () async {
    if (!DesktopEngine.supported) return;
    final engine = DesktopEngine();
    expect(await engine.init(), isTrue);

    final profile = LinkParser.profileFromJsonObject({
      'remarks': 'Local JSON',
      'outbounds': [
        {
          'tag': 'proxy',
          'protocol': 'vless',
          'settings': {
            'vnext': [
              {
                'address': '127.0.0.1',
                'port': 9,
                'users': [
                  {'id': _uuid, 'encryption': 'none', 'flow': ''},
                ],
              },
            ],
          },
        },
      ],
    });
    expect(profile, isNotNull);

    final status = await engine.connect(
      profile!,
      const AppSettings(core: VpnCore.xray, systemProxy: false),
      tun: false,
      verifyTraffic: false,
    );
    expect(status.phase, ConnectionPhase.connected);
    // Xray uses HTTP 10809 for the system proxy, not sing-box's 2080.
    expect(engine.proxyPort, isNot(2080));
    await Future<void>.delayed(const Duration(seconds: 4));
    expect((await engine.status()).phase, ConnectionPhase.connected);
    await engine.disconnect();
    engine.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('traffic probe reports an unreachable server', () async {
    if (!DesktopEngine.supported) return;
    final engine = DesktopEngine();
    expect(await engine.init(), isTrue);
    final status = await engine.connect(
      LinkParser.parseOne(_link),
      const AppSettings(core: VpnCore.singbox, systemProxy: false),
      tun: false,
      verifyTraffic: true,
    );
    expect(status.phase, ConnectionPhase.error);
    expect(status.error, contains('Сервер не пропускает трафик'));
    await engine.disconnect();
    engine.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'AppController connects and disconnects through DesktopEngine',
    () async {
      if (!DesktopEngine.supported) return;
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final profile = LinkParser.parseOne(_link);
      await storage.saveProfiles([profile]);
      await storage.saveActiveId(profile.id);
      await storage.saveSettings(
        const AppSettings(core: VpnCore.singbox, systemProxy: false),
      );

      final controller = AppController(
        storage: storage,
        bridge: VpnBridge(),
        autoPing: false,
        verifyDesktopTraffic: false,
      );
      await controller.init();
      expect(controller.isDesktop, isTrue);
      expect(controller.nativeAvailable, isTrue);

      final connected = await controller.connect();
      expect(connected, isTrue);
      expect(controller.phase, ConnectionPhase.connected);
      expect(controller.desktopProxyPort, isNotNull);

      await controller.disconnect();
      expect(controller.phase, ConnectionPhase.disconnected);
      controller.dispose();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('stays connected while the health check runs', () async {
    if (!DesktopEngine.supported) return;
    final engine = DesktopEngine();
    expect(await engine.init(), isTrue);
    final status = await engine.connect(
      LinkParser.parseOne(_link),
      const AppSettings(core: VpnCore.singbox, systemProxy: false),
      tun: false,
      verifyTraffic: false,
    );
    expect(status.phase, ConnectionPhase.connected);
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      expect((await engine.status()).phase, ConnectionPhase.connected);
    }
    await engine.disconnect();
    engine.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('TUN is rejected for Xray before spawning anything', () async {
    if (!DesktopEngine.supported) return;
    final engine = DesktopEngine();
    await engine.init();
    final profile = LinkParser.parseOne(_link);
    await expectLater(
      engine.connect(
        profile,
        const AppSettings(core: VpnCore.xray, systemProxy: false),
        tun: true,
      ),
      throwsA(isA<StateError>()),
    );
    engine.dispose();
  });
}

Future<bool> _portOpen(int port) async {
  try {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return true;
  } catch (_) {
    return false;
  }
}
