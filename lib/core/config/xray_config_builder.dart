import 'dart:convert';

import '../models/app_settings.dart';
import '../models/proxy_profile.dart';

class ConfigBuildException implements Exception {
  const ConfigBuildException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Builds a complete Xray-core JSON config from a parsed profile and settings.
///
/// The same JSON is used on Android (VpnService TUN fd) and iOS
/// (SwiftyXrayKit injects its own TUN inbound).
class XrayConfigBuilder {
  static const List<String> _privateCidrs = [
    '10.0.0.0/8',
    '172.16.0.0/12',
    '192.168.0.0/16',
    '169.254.0.0/16',
    '127.0.0.0/8',
    '100.64.0.0/10',
    '::1/128',
    'fc00::/7',
    'fe80::/10',
  ];

  // A conservative built-in tracker/ad list so blocking works without
  // downloading geo files on either platform. Also used by the sing-box
  // engine so both cores block the same hosts.
  static const List<String> adBlockDomains = [
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'adservice.google.com',
    'pagead2.googlesyndication.com',
    'ads.youtube.com',
    'ad.doubleclick.net',
    'analytics.google.com',
    'app-measurement.com',
    'firebase-settings.crashlytics.com',
    'graph.facebook.com',
    'an.facebook.com',
    'ads.facebook.com',
    'adserver.yahoo.com',
    'ads.yahoo.com',
    'advertising.com',
    'adnxs.com',
    'criteo.com',
    'taboola.com',
    'outbrain.com',
    'scorecardresearch.com',
    'quantserve.com',
    'moatads.com',
  ];

  static Map<String, dynamic> build(
    ProxyProfile profile,
    AppSettings settings,
  ) {
    final rawConfig = profile.rawConfig;
    if (rawConfig != null) {
      return _buildRaw(rawConfig, settings);
    }

    final proxy = _proxyOutbound(profile, settings);
    final outbounds = <Map<String, dynamic>>[
      proxy,
      {
        'tag': 'direct',
        'protocol': 'freedom',
        'settings': <String, dynamic>{},
        'streamSettings': {
          'sockopt': {'domainStrategy': 'UseIP'},
        },
      },
      {
        'tag': 'block',
        'protocol': 'blackhole',
        'settings': {
          'response': {'type': 'http'},
        },
      },
    ];

    if (settings.fragmentMode != FragmentMode.off) {
      outbounds.add(_fragmentOutbound(settings.fragmentMode));
    }

    final rules = <Map<String, dynamic>>[
      {
        'type': 'field',
        'domain': ['localhost', 'local', 'lan', 'home.arpa'],
        'outboundTag': 'direct',
      },
      {'type': 'field', 'ip': _privateCidrs, 'outboundTag': 'direct'},
    ];

    if (settings.blockAds) {
      rules.add({
        'type': 'field',
        'domain': adBlockDomains,
        'outboundTag': 'block',
      });
    }

    if (!settings.ipv6Enabled) {
      rules.add({
        'type': 'field',
        'ip': ['::/0'],
        'outboundTag': 'block',
      });
    }

    // App DNS lookups are sent through the tunnel. Resolve them remotely via
    // the proxy instead of leaking them to the local network.
    rules.add({'type': 'field', 'port': '53', 'outboundTag': 'proxy'});

    final config = <String, dynamic>{
      'log': {'loglevel': 'warning'},
      'stats': {},
      'policy': {
        'levels': {
          '8': {
            'handshake': 4,
            'connIdle': 300,
            'uplinkOnly': 1,
            'downlinkOnly': 1,
          },
        },
        'system': {'statsOutboundUplink': true, 'statsOutboundDownlink': true},
      },
      'inbounds': [_tunInbound(settings)],
      'outbounds': outbounds,
      'routing': {'domainStrategy': 'AsIs', 'rules': rules},
      'dns': {
        'servers': [settings.dnsMode.dohUrl],
        'queryStrategy': settings.ipv6Enabled ? 'UseIP' : 'UseIPv4',
        'disableCache': false,
      },
    };

    return config;
  }

  static Map<String, dynamic> _tunInbound(AppSettings settings) => {
    'tag': 'tun',
    'protocol': 'tun',
    'settings': {'name': 'xray0', 'MTU': 1500, 'userLevel': 8},
    'sniffing': {
      'enabled': settings.sniffing,
      'destOverride': ['http', 'tls', 'quic'],
      'routeOnly': true,
    },
  };

  /// Imports a full Happ/v2rayTun JSON configuration. The panel's outbounds,
  /// DNS and routing are preserved; only local inbounds are replaced by the
  /// app's TUN inbound. This is what makes JSON subscriptions work.
  static Map<String, dynamic> _buildRaw(
    Map<String, dynamic> source,
    AppSettings settings,
  ) {
    final Map<String, dynamic> raw;
    try {
      raw = (jsonDecode(jsonEncode(source)) as Map).cast<String, dynamic>();
    } catch (_) {
      throw const ConfigBuildException('JSON-профиль повреждён');
    }

    final outbounds = raw['outbounds'];
    if (outbounds is! List || outbounds.isEmpty) {
      throw const ConfigBuildException('В JSON-профиле нет массива outbounds');
    }

    final removedInboundTags = <String>{};
    final oldInbounds = raw['inbounds'];
    if (oldInbounds is List) {
      for (final inbound in oldInbounds) {
        if (inbound is Map && inbound['tag'] is String) {
          removedInboundTags.add(inbound['tag'] as String);
        }
      }
    }
    raw['inbounds'] = [_tunInbound(settings)];

    // Retag panel rules that pointed at the removed SOCKS/HTTP inbounds.
    final routing = raw['routing'];
    if (routing is Map) {
      final rules = routing['rules'];
      if (rules is List) {
        for (final rule in rules) {
          if (rule is! Map) continue;
          final tags = rule['inboundTag'];
          if (tags is String && tags.isNotEmpty) {
            rule['inboundTag'] = ['tun'];
          } else if (tags is List && tags.isNotEmpty) {
            // All original inbounds were removed; only "tun" remains.
            rule['inboundTag'] = ['tun'];
          }

          // geoip:private is the most common rule in panel configs. Replace
          // it with explicit CIDRs so the rule does not depend on geoip.dat.
          final ips = rule['ip'];
          if (ips is String && ips == 'geoip:private') {
            rule['ip'] = _privateCidrs;
          } else if (ips is List) {
            final expanded = <dynamic>[];
            for (final entry in ips) {
              if (entry == 'geoip:private') {
                expanded.addAll(_privateCidrs);
              } else {
                expanded.add(entry);
              }
            }
            rule['ip'] = expanded;
          }
        }
      }
    }

    // Traffic counters are required by the home screen.
    if (raw['stats'] is! Map) raw['stats'] = <String, dynamic>{};
    final policy = raw['policy'] is Map
        ? (raw['policy'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final system = policy['system'] is Map
        ? (policy['system'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    system['statsOutboundUplink'] = true;
    system['statsOutboundDownlink'] = true;
    policy['system'] = system;
    raw['policy'] = policy;

    if (raw['log'] is! Map) {
      raw['log'] = {'loglevel': 'warning'};
    }

    // Keep the panel's routing, but do not let IPv6 leak when the user has
    // disabled IPv6 in the app settings.
    if (!settings.ipv6Enabled) {
      var blockTag = 'block';
      var hasBlackhole = false;
      for (final outbound in outbounds) {
        if (outbound is Map && outbound['protocol'] == 'blackhole') {
          hasBlackhole = true;
          if (outbound['tag'] is String) blockTag = outbound['tag'] as String;
          break;
        }
      }
      if (!hasBlackhole) {
        outbounds.add({
          'tag': blockTag,
          'protocol': 'blackhole',
          'settings': <String, dynamic>{},
        });
      }

      final routingMap = raw['routing'] is Map
          ? (raw['routing'] as Map).cast<String, dynamic>()
          : <String, dynamic>{};
      final rules = routingMap['rules'] is List
          ? (routingMap['rules'] as List)
          : <dynamic>[];
      rules.insert(0, {
        'type': 'field',
        'ip': ['::/0'],
        'outboundTag': blockTag,
      });
      routingMap['rules'] = rules;
      raw['routing'] = routingMap;
    }

    raw['outbounds'] = outbounds;
    return raw;
  }

  static Map<String, dynamic> _proxyOutbound(
    ProxyProfile p,
    AppSettings settings,
  ) {
    final outbound = <String, dynamic>{
      'tag': 'proxy',
      'protocol': p.type.wireName,
    };

    switch (p.type) {
      case ProxyType.vless:
        _require(p.uuid != null && p.uuid!.isNotEmpty, 'VLESS: нет UUID');
        final user = <String, dynamic>{
          'id': p.uuid,
          'encryption': p.encryption ?? 'none',
          'level': 8,
        };
        if (p.flow != null && p.flow!.isNotEmpty) user['flow'] = p.flow;
        outbound['settings'] = {
          'vnext': [
            {
              'address': p.host,
              'port': p.port,
              'users': [user],
            },
          ],
        };
        break;
      case ProxyType.vmess:
        _require(p.uuid != null && p.uuid!.isNotEmpty, 'VMess: нет UUID');
        outbound['settings'] = {
          'vnext': [
            {
              'address': p.host,
              'port': p.port,
              'users': [
                {
                  'id': p.uuid,
                  'alterId': p.alterId,
                  'security': p.encryption ?? 'auto',
                  'level': 8,
                },
              ],
            },
          ],
        };
        break;
      case ProxyType.trojan:
        _require(
          p.password != null && p.password!.isNotEmpty,
          'Trojan: нет пароля',
        );
        final server = <String, dynamic>{
          'address': p.host,
          'port': p.port,
          'password': p.password,
          'level': 8,
        };
        outbound['settings'] = {
          'servers': [server],
        };
        break;
      case ProxyType.shadowsocks:
        _require(
          p.method != null && p.method!.isNotEmpty,
          'Shadowsocks: нет метода',
        );
        _require(
          p.password != null && p.password!.isNotEmpty,
          'Shadowsocks: нет пароля',
        );
        outbound['settings'] = {
          'servers': [
            {
              'address': p.host,
              'port': p.port,
              'method': p.method,
              'password': p.password,
              'level': 8,
            },
          ],
        };
        break;
      case ProxyType.hysteria2:
      case ProxyType.hysteria:
      case ProxyType.tuic:
      case ProxyType.wireguard:
      case ProxyType.anytls:
        throw ConfigBuildException(
          '${p.type.label} работает только через sing-box. '
          'Включите sing-box в настройках.',
        );
      case ProxyType.json:
        throw const ConfigBuildException(
          'JSON-профиль должен содержать полный конфиг Xray',
        );
      case ProxyType.socks:
        final server = <String, dynamic>{
          'address': p.host,
          'port': p.port,
          'level': 8,
        };
        if (p.uuid != null && p.uuid!.isNotEmpty) {
          server['users'] = [
            {'user': p.uuid, 'pass': p.password ?? ''},
          ];
        }
        outbound['settings'] = {
          'servers': [server],
        };
        break;
    }

    if (p.type == ProxyType.shadowsocks || p.type == ProxyType.socks) {
      if (settings.fragmentMode != FragmentMode.off) {
        outbound['streamSettings'] = {
          'sockopt': {'dialerProxy': 'fragment'},
        };
      }
    } else {
      outbound['streamSettings'] = _streamSettings(p, settings);
    }

    if (settings.muxEnabled) {
      outbound['mux'] = {
        'enabled': true,
        'concurrency': settings.muxConcurrency,
      };
    }

    return outbound;
  }

  static Map<String, dynamic> _streamSettings(
    ProxyProfile p,
    AppSettings settings,
  ) {
    final network = p.network ?? 'tcp';
    final security = p.security ?? 'none';
    if (security == 'reality' &&
        network != 'tcp' &&
        network != 'grpc' &&
        network != 'xhttp') {
      throw const ConfigBuildException(
        'Reality поддерживает только TCP (RAW), gRPC или XHTTP. '
        'Для Reality+WS нужен другой сервер/транспорт.',
      );
    }
    final stream = <String, dynamic>{'network': network, 'security': security};

    final sni = (p.sni != null && p.sni!.isNotEmpty) ? p.sni! : p.host;
    final alpn = _splitList(p.alpn);

    if (security == 'tls') {
      final tls = <String, dynamic>{
        'serverName': sni,
        'fingerprint': p.fingerprint ?? 'chrome',
      };
      if (p.allowInsecure) tls['allowInsecure'] = true;
      if (alpn.isNotEmpty) tls['alpn'] = alpn;
      stream['tlsSettings'] = tls;
    } else if (security == 'reality') {
      _require(
        p.publicKey != null && p.publicKey!.isNotEmpty,
        'Reality: нет public key',
      );
      stream['realitySettings'] = {
        'serverName': sni,
        'fingerprint': p.fingerprint ?? 'chrome',
        'publicKey': p.publicKey,
        'shortId': p.shortId ?? '',
        'spiderX': (p.spiderX == null || p.spiderX!.isEmpty) ? '/' : p.spiderX,
      };
    }

    switch (network) {
      case 'tcp':
        if (p.headerType == 'http') {
          stream['tcpSettings'] = {
            'header': {
              'type': 'http',
              'request': {
                'path': [p.path ?? '/'],
                'headers': {
                  'Host': [_hostHeader(p)],
                },
              },
            },
          };
        }
        break;
      case 'ws':
        final ws = <String, dynamic>{'path': p.path ?? '/'};
        final host = _hostHeader(p);
        if (host.isNotEmpty) {
          ws['headers'] = {'Host': host};
        }
        stream['wsSettings'] = ws;
        break;
      case 'grpc':
        final grpc = <String, dynamic>{
          'serviceName': p.serviceName ?? p.path ?? '',
        };
        if (p.hostHeader != null && p.hostHeader!.isNotEmpty) {
          grpc['authority'] = p.hostHeader;
        }
        stream['grpcSettings'] = grpc;
        break;
      case 'http':
        stream['httpSettings'] = {
          'path': p.path ?? '/',
          'host': [_hostHeader(p)],
        };
        break;
      case 'httpupgrade':
        stream['httpupgradeSettings'] = {
          'path': p.path ?? '/',
          'host': _hostHeader(p),
        };
        break;
      case 'xhttp':
        stream['xhttpSettings'] = {
          'path': p.path ?? '/',
          'host': _hostHeader(p),
          'mode': p.mode ?? 'auto',
        };
        break;
    }

    if (settings.fragmentMode != FragmentMode.off) {
      stream['sockopt'] = {'dialerProxy': 'fragment'};
    }

    return stream;
  }

  static Map<String, dynamic> _fragmentOutbound(FragmentMode mode) {
    final tls = mode == FragmentMode.tlsHello;
    return {
      'tag': 'fragment',
      'protocol': 'freedom',
      'settings': {
        'fragment': {
          'packets': tls ? 'tlshello' : '1-3',
          'length': tls ? '100-200' : '10-30',
          'interval': tls ? '10-20' : '1-5',
        },
      },
      'streamSettings': {
        'sockopt': {'tcpNoDelay': true},
      },
    };
  }

  static String _hostHeader(ProxyProfile p) {
    if (p.hostHeader != null && p.hostHeader!.isNotEmpty) return p.hostHeader!;
    if (p.sni != null && p.sni!.isNotEmpty) return p.sni!;
    return p.host;
  }

  static List<String> _splitList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static void _require(bool condition, String message) {
    if (!condition) throw ConfigBuildException(message);
  }
}
