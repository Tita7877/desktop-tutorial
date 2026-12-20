import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:titavpncl/core/config/xray_config_builder.dart';
import 'package:titavpncl/core/models/app_settings.dart';
import 'package:titavpncl/core/models/proxy_profile.dart';
import 'package:titavpncl/core/parsers/link_parser.dart';

const _happJson = r'''
[
  {
    "remarks": "Авто 🇩🇪",
    "dns": {"servers": ["https://1.1.1.1/dns-query"]},
    "inbounds": [
      {"tag": "socks-in", "listen": "127.0.0.1", "port": 10808, "protocol": "socks"}
    ],
    "outbounds": [
      {
        "tag": "proxy",
        "protocol": "vless",
        "settings": {
          "vnext": [
            {
              "address": "example.com",
              "port": 443,
              "users": [{"id": "11111111-2222-3333-4444-555555555555", "encryption": "none", "flow": "xtls-rprx-vision"}]
            }
          ]
        },
        "streamSettings": {
          "network": "tcp",
          "security": "reality",
          "realitySettings": {
            "serverName": "cdn.example.com",
            "fingerprint": "chrome",
            "publicKey": "jNXHt1yRo0vDuchQlIP6Z0ZvjT3KtzVI-T4E7RoLJS0",
            "shortId": "0123456789abcdef",
            "spiderX": "/"
          }
        }
      },
      {"tag": "direct", "protocol": "freedom"},
      {"tag": "block", "protocol": "blackhole"}
    ],
    "routing": {
      "domainStrategy": "AsIs",
      "rules": [
        {"type": "field", "inboundTag": ["socks-in"], "outboundTag": "direct"},
        {"type": "field", "ip": ["geoip:private"], "outboundTag": "direct"}
      ]
    }
  }
]
''';

void main() {
  test('parses a Happ/v2rayTun JSON array subscription', () {
    final result = LinkParser.parseMany(_happJson);
    expect(result.errors, isEmpty);
    expect(result.profiles, hasLength(1));

    final profile = result.profiles.first;
    expect(profile.type, ProxyType.vless);
    expect(profile.name, 'Авто 🇩🇪');
    expect(profile.host, 'example.com');
    expect(profile.port, 443);
    expect(profile.rawConfig, isNotNull);
  });

  test('builds a raw JSON config with TUN inbound and retagged rules', () {
    final profile = LinkParser.parseMany(_happJson).profiles.first;
    final config = XrayConfigBuilder.build(
      profile,
      const AppSettings(fragmentMode: FragmentMode.off),
    );

    final inbounds = (config['inbounds'] as List).cast<Map>();
    expect(inbounds, hasLength(1));
    expect(inbounds.first['tag'], 'tun');
    expect(inbounds.first['protocol'], 'tun');

    final outbounds = (config['outbounds'] as List).cast<Map>();
    expect(outbounds.any((o) => o['protocol'] == 'vless'), isTrue);
    expect(outbounds.any((o) => o['protocol'] == 'freedom'), isTrue);

    final rules = ((config['routing'] as Map)['rules'] as List).cast<Map>();
    final retagged = rules.firstWhere((rule) => rule['inboundTag'] is List);
    expect(retagged['inboundTag'], ['tun']);
    final privateRule = rules.firstWhere(
      (rule) =>
          rule['ip'] is List && (rule['ip'] as List).contains('10.0.0.0/8'),
    );
    expect(privateRule['ip'], isNot(contains('geoip:private')));

    final policy = config['policy'] as Map;
    expect((policy['system'] as Map)['statsOutboundDownlink'], true);
  });

  test('parses JSON entries with direct share links and remarks', () {
    const link =
        'vless://11111111-2222-3333-4444-555555555555@example.org:443'
        '?security=tls&type=ws&path=%2Fws#Original';
    final body = jsonEncode([
      {'remarks': 'Мой сервер', 'url': link},
    ]);
    final result = LinkParser.parseMany(body);
    expect(result.profiles, hasLength(1));
    expect(result.profiles.first.name, 'Мой сервер');
    expect(result.profiles.first.rawConfig, isNull);
  });

  test('reports malformed JSON instead of splitting it into tokens', () {
    final result = LinkParser.parseMany('[{"remarks": "broken"');
    expect(result.profiles, isEmpty);
    expect(result.errors.single, contains('JSON'));
  });
}
