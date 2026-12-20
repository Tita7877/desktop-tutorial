import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:titavpncl/core/config/xray_config_builder.dart';
import 'package:titavpncl/core/models/app_settings.dart';
import 'package:titavpncl/core/models/proxy_profile.dart';

void main() {
  final keyBytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
  final publicKey = base64Url.encode(keyBytes).replaceAll('=', '');

  final reality = ProxyProfile(
    id: 'sample-reality',
    name: 'Sample Reality',
    rawLink: 'vless://sample',
    type: ProxyType.vless,
    host: 'example.com',
    port: 443,
    uuid: '11111111-2222-3333-4444-555555555555',
    network: 'tcp',
    security: 'reality',
    sni: 'cdn.example.com',
    fingerprint: 'chrome',
    publicKey: publicKey,
    shortId: '0123456789abcdef',
    spiderX: '/',
    encryption: 'none',
    addedAt: DateTime(2026),
  );

  final wsTls = ProxyProfile(
    id: 'sample-ws',
    name: 'Sample WS TLS',
    rawLink: 'vless://sample-ws',
    type: ProxyType.vless,
    host: 'example.org',
    port: 443,
    uuid: '11111111-2222-3333-4444-555555555555',
    network: 'ws',
    security: 'tls',
    sni: 'cdn.example.org',
    fingerprint: 'chrome',
    path: '/ws',
    hostHeader: 'cdn.example.org',
    alpn: 'h2,http/1.1',
    encryption: 'none',
    addedAt: DateTime(2026),
  );

  _write(
    'build/sample-reality.json',
    XrayConfigBuilder.build(
      reality,
      const AppSettings(
        fragmentMode: FragmentMode.tlsHello,
        muxEnabled: true,
        muxConcurrency: 8,
      ),
    ),
  );
  _write(
    'build/sample-ws-tls.json',
    XrayConfigBuilder.build(
      wsTls,
      const AppSettings(
        fragmentMode: FragmentMode.tcp,
        routingMode: RoutingMode.global,
        ipv6Enabled: false,
      ),
    ),
  );
}

void _write(String path, Map<String, dynamic> config) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(config));
  stdout.writeln(path);
}
