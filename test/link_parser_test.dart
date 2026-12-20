import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:titavpncl/core/models/proxy_profile.dart';
import 'package:titavpncl/core/parsers/link_parser.dart';

void main() {
  group('LinkParser', () {
    test('parses VLESS Reality', () {
      const link =
          'vless://11111111-2222-3333-4444-555555555555@example.com:443'
          '?encryption=none&security=reality&sni=cdn.example.com'
          '&fp=chrome&pbk=abcdef&sid=12ab&spx=%2F&type=grpc'
          '&serviceName=grpcsvc&flow=xtls-rprx-vision#Test%20Node';

      final profile = LinkParser.parseOne(link);
      expect(profile.type, ProxyType.vless);
      expect(profile.host, 'example.com');
      expect(profile.port, 443);
      expect(profile.name, 'Test Node');
      expect(profile.security, 'reality');
      expect(profile.network, 'grpc');
      expect(profile.serviceName, 'grpcsvc');
      expect(profile.publicKey, 'abcdef');
      expect(profile.shortId, '12ab');
      expect(profile.flow, 'xtls-rprx-vision');
      expect(profile.uuid, '11111111-2222-3333-4444-555555555555');
    });

    test('parses VMess base64 JSON', () {
      final json = {
        'v': '2',
        'ps': 'VMess test',
        'add': 'vmess.example.org',
        'port': '8443',
        'id': 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
        'aid': '0',
        'scy': 'auto',
        'net': 'ws',
        'type': 'none',
        'host': 'cdn.example.org',
        'path': '/ws',
        'tls': 'tls',
        'sni': 'cdn.example.org',
        'fp': 'chrome',
      };
      final link = 'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';
      final profile = LinkParser.parseOne(link);
      expect(profile.type, ProxyType.vmess);
      expect(profile.host, 'vmess.example.org');
      expect(profile.port, 8443);
      expect(profile.network, 'ws');
      expect(profile.security, 'tls');
      expect(profile.path, '/ws');
      expect(profile.hostHeader, 'cdn.example.org');
    });

    test('parses Trojan over WebSocket', () {
      const link =
          'trojan://secret@trojan.example.com:443?security=tls'
          '&type=ws&path=%2Ftunnel&host=cdn.example.com'
          '&sni=cdn.example.com#Trojan';
      final profile = LinkParser.parseOne(link);
      expect(profile.type, ProxyType.trojan);
      expect(profile.password, 'secret');
      expect(profile.security, 'tls');
      expect(profile.network, 'ws');
      expect(profile.path, '/tunnel');
      expect(profile.hostHeader, 'cdn.example.com');
    });

    test('parses SIP002 Shadowsocks', () {
      final userInfo = base64Url
          .encode(utf8.encode('aes-256-gcm:super-secret'))
          .replaceAll('=', '');
      final link = 'ss://$userInfo@ss.example.com:8388#SS%20node';
      final profile = LinkParser.parseOne(link);
      expect(profile.type, ProxyType.shadowsocks);
      expect(profile.method, 'aes-256-gcm');
      expect(profile.password, 'super-secret');
      expect(profile.host, 'ss.example.com');
      expect(profile.port, 8388);
      expect(profile.name, 'SS node');
    });

    test('imports sing-box protocols as opaque profiles', () {
      final hysteria2 = LinkParser.parseOne(
        'hysteria2://pass@example.com:443?sni=example.com#Hy2',
      );
      expect(hysteria2.type, ProxyType.hysteria2);
      expect(hysteria2.host, 'example.com');
      expect(hysteria2.port, 443);

      final tuic = LinkParser.parseOne('tuic://uuid:pass@example.com:443#TUIC');
      expect(tuic.type, ProxyType.tuic);

      final wireguard = LinkParser.parseOne(
        'wireguard://key@example.com:51820#WG',
      );
      expect(wireguard.type, ProxyType.wireguard);
    });

    test('deduplicates identical links', () {
      const link =
          'vless://11111111-2222-3333-4444-555555555555@example.com:443'
          '?security=tls&type=ws&path=%2F#One';
      final result = LinkParser.parseMany('$link\n$link');
      expect(result.profiles.length, 1);
      expect(result.duplicates, 1);
    });

    test('decodes a base64 subscription body', () {
      const link =
          'vless://11111111-2222-3333-4444-555555555555@example.com:443'
          '?security=tls&type=ws&path=%2F#One';
      final body = base64.encode(utf8.encode(link));
      final result = LinkParser.parseMany(body);
      expect(result.profiles.length, 1);
      expect(result.profiles.first.type, ProxyType.vless);
    });
  });
}
