import 'dart:convert';

/// Supported proxy protocols (implemented by Xray-core).
///
/// [ProxyType.json] is a full Xray JSON config imported from a
/// Happ/v2rayTun JSON subscription; it is passed to the core almost as-is.
enum ProxyType {
  vless,
  vmess,
  trojan,
  shadowsocks,
  socks,
  json,
  hysteria2,
  hysteria,
  tuic,
  wireguard,
  anytls,
}

extension ProxyTypeX on ProxyType {
  String get label => switch (this) {
    ProxyType.vless => 'VLESS',
    ProxyType.vmess => 'VMess',
    ProxyType.trojan => 'Trojan',
    ProxyType.shadowsocks => 'Shadowsocks',
    ProxyType.socks => 'SOCKS5',
    ProxyType.json => 'JSON',
    ProxyType.hysteria2 => 'Hysteria2',
    ProxyType.hysteria => 'Hysteria',
    ProxyType.tuic => 'TUIC',
    ProxyType.wireguard => 'WireGuard',
    ProxyType.anytls => 'AnyTLS',
  };

  bool get requiresSingBox => const {
    ProxyType.hysteria2,
    ProxyType.hysteria,
    ProxyType.tuic,
    ProxyType.wireguard,
    ProxyType.anytls,
  }.contains(this);

  String get wireName => name;
}

/// A single imported proxy configuration.
///
/// The raw share link is kept as the source of truth so a profile can always
/// be re-imported or exported. Everything else is the normalized view used by
/// the UI and by the Xray config builder.
class ProxyProfile {
  const ProxyProfile({
    required this.id,
    required this.name,
    required this.rawLink,
    required this.type,
    required this.host,
    required this.port,
    this.uuid,
    this.password,
    this.method,
    this.alterId = 0,
    this.flow,
    this.encryption,
    this.network = 'tcp',
    this.security = 'none',
    this.sni,
    this.fingerprint,
    this.publicKey,
    this.shortId,
    this.spiderX,
    this.path,
    this.hostHeader,
    this.serviceName,
    this.alpn,
    this.allowInsecure = false,
    this.headerType,
    this.mode,
    this.rawConfig,
    this.subscriptionUrl,
    required this.addedAt,
  });

  final String id;
  final String name;
  final String rawLink;
  final ProxyType type;
  final String host;
  final int port;

  // Credentials
  final String? uuid;
  final String? password;
  final String? method;
  final int alterId;

  // VLESS / transport
  final String? flow;
  final String? encryption;

  // Transport & security
  final String? network; // tcp, ws, grpc, http, httpupgrade, xhttp
  final String? security; // none, tls, reality
  final String? sni;
  final String? fingerprint;
  final String? publicKey;
  final String? shortId;
  final String? spiderX;
  final String? path;
  final String? hostHeader;
  final String? serviceName;
  final String? alpn;
  final bool allowInsecure;
  final String? headerType;
  final String? mode;

  /// Full Xray config for JSON subscriptions. Panel routing/DNS/outbounds are
  /// preserved; only inbounds are replaced by the app's TUN inbound.
  final Map<String, dynamic>? rawConfig;

  /// URL of the subscription this profile came from, or null for a manually
  /// pasted link. Used to group subscriptions on the home screen.
  final String? subscriptionUrl;

  final DateTime addedAt;

  String get displayAddress {
    if (port <= 0) {
      return type.requiresSingBox ? type.label : 'Xray JSON';
    }
    return host.contains(':') ? '[$host]:$port' : '$host:$port';
  }

  String get protocolLabel => type.label;

  String? get rawJson {
    final config = rawConfig;
    if (config == null) return null;
    try {
      return jsonEncode(config);
    } catch (_) {
      return null;
    }
  }

  String get fingerprintKey {
    if (rawConfig != null) return 'json|${rawJson ?? id}';
    if (type.requiresSingBox) return '${type.name}|$rawLink';
    return '${type.name}|$host|$port|${uuid ?? password ?? ''}|${path ?? ''}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'rawLink': rawLink,
    if (rawJson != null) 'rawJson': rawJson,
    if (subscriptionUrl != null) 'subscriptionUrl': subscriptionUrl,
    'addedAt': addedAt.toIso8601String(),
  };

  ProxyProfile copyWith({String? name, String? subscriptionUrl}) =>
      ProxyProfile(
        id: id,
        name: name ?? this.name,
        rawLink: rawLink,
        type: type,
        host: host,
        port: port,
        uuid: uuid,
        password: password,
        method: method,
        alterId: alterId,
        flow: flow,
        encryption: encryption,
        network: network,
        security: security,
        sni: sni,
        fingerprint: fingerprint,
        publicKey: publicKey,
        shortId: shortId,
        spiderX: spiderX,
        path: path,
        hostHeader: hostHeader,
        serviceName: serviceName,
        alpn: alpn,
        allowInsecure: allowInsecure,
        headerType: headerType,
        mode: mode,
        rawConfig: rawConfig,
        subscriptionUrl: subscriptionUrl ?? this.subscriptionUrl,
        addedAt: addedAt,
      );

  @override
  String toString() => 'ProxyProfile($name, $displayAddress)';
}
