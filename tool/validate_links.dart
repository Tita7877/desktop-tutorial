import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:titavpncl/core/config/xray_config_builder.dart';
import 'package:titavpncl/core/models/app_settings.dart';
import 'package:titavpncl/core/parsers/link_parser.dart';

void main() {
  final key = base64Url
      .encode(List<int>.generate(32, (_) => Random.secure().nextInt(256)))
      .replaceAll('=', '');
  final vmessJson = {
    'v': '2',
    'ps': 'VMess sample',
    'add': 'vmess.example.com',
    'port': '443',
    'id': 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
    'aid': '0',
    'scy': 'auto',
    'net': 'ws',
    'type': 'none',
    'host': 'cdn.example.com',
    'path': '/ws',
    'tls': 'tls',
    'sni': 'cdn.example.com',
    'fp': 'chrome',
  };
  final vmessLink =
      'vmess://${base64.encode(utf8.encode(jsonEncode(vmessJson)))}';
  final ssUser = base64Url
      .encode(utf8.encode('aes-256-gcm:secret'))
      .replaceAll('=', '');
  final socksUser = base64Url
      .encode(utf8.encode('user:pass'))
      .replaceAll('=', '');

  final links = <String>[
    'vless://11111111-2222-3333-4444-555555555555@example.com:443'
        '?encryption=none&security=reality&sni=cdn.example.com&fp=chrome'
        '&pbk=$key&sid=0123456789abcdef&type=tcp&flow=xtls-rprx-vision'
        '#Reality%20TCP',
    'vless://11111111-2222-3333-4444-555555555555@ws.example.com:443'
        '?encryption=none&security=tls&sni=cdn.example.com&fp=chrome'
        '&type=ws&path=%2Fws&host=cdn.example.com#WS%20TLS',
    vmessLink,
    'trojan://secret@trojan.example.com:443?security=tls&sni=cdn.example.com'
        '&type=ws&path=%2Ftunnel&host=cdn.example.com#Trojan%20WS',
    'ss://$ssUser@ss.example.com:8388#Shadowsocks',
    'socks://$socksUser@socks.example.com:1080#SOCKS5',
    'vless://11111111-2222-3333-4444-555555555555@xhttp.example.com:443'
        '?encryption=none&security=reality&sni=cdn.example.com&fp=chrome'
        '&pbk=$key&sid=0123456789abcdef&type=xhttp&path=%2Fxhttp&mode=auto'
        '#Reality%20XHTTP',
  ];

  final dir = Directory('build/validate');
  dir.createSync(recursive: true);
  for (var i = 0; i < links.length; i++) {
    final profile = LinkParser.parseOne(links[i]);
    final config = XrayConfigBuilder.build(
      profile,
      const AppSettings(
        fragmentMode: FragmentMode.tlsHello,
        muxEnabled: true,
        muxConcurrency: 8,
      ),
    );
    final file = File('${dir.path}/config-$i.json');
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(config));
    stdout.writeln('${profile.type.name}: ${file.path}');
  }

  // Happ/v2rayTun JSON array subscription.
  final jsonBody = jsonEncode([
    {
      'remarks': 'JSON sample',
      'dns': {
        'servers': ['https://1.1.1.1/dns-query'],
      },
      'inbounds': [
        {'tag': 'socks-in', 'port': 10808, 'protocol': 'socks'},
      ],
      'outbounds': [
        {
          'tag': 'proxy',
          'protocol': 'vless',
          'settings': {
            'vnext': [
              {
                'address': 'example.com',
                'port': 443,
                'users': [
                  {
                    'id': '11111111-2222-3333-4444-555555555555',
                    'encryption': 'none',
                    'flow': 'xtls-rprx-vision',
                  },
                ],
              },
            ],
          },
          'streamSettings': {
            'network': 'tcp',
            'security': 'reality',
            'realitySettings': {
              'serverName': 'cdn.example.com',
              'fingerprint': 'chrome',
              'publicKey': key,
              'shortId': '0123456789abcdef',
              'spiderX': '/',
            },
          },
        },
        {'tag': 'direct', 'protocol': 'freedom'},
        {'tag': 'block', 'protocol': 'blackhole'},
      ],
      'routing': {
        'domainStrategy': 'AsIs',
        'rules': [
          {
            'type': 'field',
            'inboundTag': ['socks-in'],
            'outboundTag': 'direct',
          },
          {
            'type': 'field',
            'ip': ['geoip:private'],
            'outboundTag': 'direct',
          },
        ],
      },
    },
  ]);
  final jsonProfile = LinkParser.parseMany(jsonBody).profiles.first;
  final jsonConfig = XrayConfigBuilder.build(
    jsonProfile,
    const AppSettings(fragmentMode: FragmentMode.off),
  );
  final jsonFile = File('${dir.path}/config-json.json');
  jsonFile.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(jsonConfig),
  );
  stdout.writeln('json: ${jsonFile.path}');
}
