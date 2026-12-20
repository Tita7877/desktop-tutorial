import 'package:flutter_test/flutter_test.dart';
import 'package:titavpncl/core/config/xray_config_builder.dart';
import 'package:titavpncl/core/models/app_settings.dart';
import 'package:titavpncl/core/models/proxy_profile.dart';

ProxyProfile _vless({String security = 'reality', String network = 'tcp'}) =>
    ProxyProfile(
      id: '1',
      name: 'Test',
      rawLink: 'vless://test',
      type: ProxyType.vless,
      host: 'example.com',
      port: 443,
      uuid: '11111111-2222-3333-4444-555555555555',
      network: network,
      security: security,
      sni: 'cdn.example.com',
      fingerprint: 'chrome',
      publicKey: security == 'reality' ? 'pubkey' : null,
      shortId: security == 'reality' ? 'aa' : null,
      path: '/ws',
      hostHeader: 'cdn.example.com',
      encryption: 'none',
      addedAt: DateTime(2026),
    );

void main() {
  group('XrayConfigBuilder', () {
    test('builds a VLESS Reality outbound with anti-DPI fragment', () {
      final config = XrayConfigBuilder.build(
        _vless(),
        const AppSettings(fragmentMode: FragmentMode.tlsHello),
      );

      final outbounds = (config['outbounds'] as List).cast<Map>();
      final proxy = outbounds.firstWhere((o) => o['tag'] == 'proxy');
      expect(proxy['protocol'], 'vless');

      final stream = proxy['streamSettings'] as Map;
      expect(stream['network'], 'tcp');
      expect(stream['security'], 'reality');
      expect((stream['realitySettings'] as Map)['publicKey'], 'pubkey');
      expect((stream['sockopt'] as Map)['dialerProxy'], 'fragment');

      expect(
        outbounds.any((o) => o['tag'] == 'fragment'),
        isTrue,
        reason: 'fragment outbound must exist when anti-DPI is on',
      );

      final inbounds = (config['inbounds'] as List).cast<Map>();
      expect(inbounds.first['protocol'], 'tun');
      expect((inbounds.first['sniffing'] as Map)['routeOnly'], true);
    });

    test('rejects Reality over WebSocket', () {
      expect(
        () => XrayConfigBuilder.build(
          _vless(security: 'reality', network: 'ws'),
          const AppSettings(fragmentMode: FragmentMode.off),
        ),
        throwsA(isA<ConfigBuildException>()),
      );
    });

    test('omits fragment when anti-DPI is off', () {
      final config = XrayConfigBuilder.build(
        _vless(security: 'tls', network: 'ws'),
        const AppSettings(fragmentMode: FragmentMode.off),
      );
      final outbounds = (config['outbounds'] as List).cast<Map>();
      expect(outbounds.any((o) => o['tag'] == 'fragment'), isFalse);
      final stream =
          (outbounds.firstWhere((o) => o['tag'] == 'proxy')['streamSettings']
              as Map);
      expect(stream.containsKey('sockopt'), isFalse);
    });

    test('blocks IPv6 when it is disabled and uses DoH', () {
      final config = XrayConfigBuilder.build(
        _vless(security: 'tls'),
        const AppSettings(
          ipv6Enabled: false,
          dnsMode: DnsMode.cloudflare,
          fragmentMode: FragmentMode.off,
        ),
      );
      final rules = ((config['routing'] as Map)['rules'] as List).cast<Map>();
      expect(
        rules.any(
          (rule) =>
              (rule['ip'] as List?)?.contains('::/0') == true &&
              rule['outboundTag'] == 'block',
        ),
        isTrue,
      );
      final dns = config['dns'] as Map;
      expect((dns['servers'] as List).first, contains('dns-query'));
      expect(dns['queryStrategy'], 'UseIPv4');
    });

    test('adds mux settings when enabled', () {
      final config = XrayConfigBuilder.build(
        _vless(security: 'tls'),
        const AppSettings(
          muxEnabled: true,
          muxConcurrency: 12,
          fragmentMode: FragmentMode.off,
        ),
      );
      final proxy = (config['outbounds'] as List).cast<Map>().firstWhere(
        (o) => o['tag'] == 'proxy',
      );
      expect(proxy['mux'], {'enabled': true, 'concurrency': 12});
    });
  });
}
