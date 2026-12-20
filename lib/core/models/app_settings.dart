enum RoutingMode { smart, global }

enum DnsMode { cloudflare, google, quad9 }

enum FragmentMode { off, tlsHello, tcp }

enum VpnCore { xray, singbox }

extension VpnCoreX on VpnCore {
  String get label => switch (this) {
    VpnCore.xray => 'Xray',
    VpnCore.singbox => 'sing-box',
  };

  String get description => switch (this) {
    VpnCore.xray => 'VLESS/VMess/Trojan/SS, Reality, Xray JSON-конфиги',
    VpnCore.singbox =>
      'Все ссылки: Hysteria2, TUIC, WireGuard, AnyTLS и классические протоколы',
  };
}

extension RoutingModeX on RoutingMode {
  String get label => switch (this) {
    RoutingMode.smart => 'Умный',
    RoutingMode.global => 'Глобальный',
  };
}

extension DnsModeX on DnsMode {
  String get label => switch (this) {
    DnsMode.cloudflare => 'Cloudflare (DoH)',
    DnsMode.google => 'Google (DoH)',
    DnsMode.quad9 => 'Quad9 (DoH)',
  };

  String get dohUrl => switch (this) {
    DnsMode.cloudflare => 'https://1.1.1.1/dns-query',
    DnsMode.google => 'https://8.8.8.8/dns-query',
    DnsMode.quad9 => 'https://9.9.9.9/dns-query',
  };
}

extension FragmentModeX on FragmentMode {
  String get label => switch (this) {
    FragmentMode.off => 'Выключен',
    FragmentMode.tlsHello => 'TLS Hello (рекомендуется)',
    FragmentMode.tcp => 'TCP 1–3',
  };
}

class AppSettings {
  const AppSettings({
    this.core = VpnCore.xray,
    this.routingMode = RoutingMode.smart,
    this.dnsMode = DnsMode.cloudflare,
    this.muxEnabled = false,
    this.muxConcurrency = 8,
    this.fragmentMode = FragmentMode.tlsHello,
    this.sniffing = true,
    this.ipv6Enabled = false,
    this.blockAds = true,
    this.autoConnect = false,
    this.collapsedGroups = const [],
    this.systemProxy = true,
    this.desktopTun = false,
  });

  final VpnCore core;
  final RoutingMode routingMode;
  final DnsMode dnsMode;
  final bool muxEnabled;
  final int muxConcurrency;
  final FragmentMode fragmentMode;
  final bool sniffing;
  final bool ipv6Enabled;
  final bool blockAds;
  final bool autoConnect;

  /// Subscription groups (by URL, plus `manual`) folded on the Configs tab.
  /// Persisted so hidden city lists stay hidden after a restart.
  final List<String> collapsedGroups;

  /// Desktop: route browsers/apps through 127.0.0.1 via the system proxy.
  final bool systemProxy;

  /// Desktop: sing-box TUN mode (needs administrator/root privileges).
  final bool desktopTun;

  AppSettings copyWith({
    VpnCore? core,
    RoutingMode? routingMode,
    DnsMode? dnsMode,
    bool? muxEnabled,
    int? muxConcurrency,
    FragmentMode? fragmentMode,
    bool? sniffing,
    bool? ipv6Enabled,
    bool? blockAds,
    bool? autoConnect,
    List<String>? collapsedGroups,
    bool? systemProxy,
    bool? desktopTun,
  }) => AppSettings(
    core: core ?? this.core,
    routingMode: routingMode ?? this.routingMode,
    dnsMode: dnsMode ?? this.dnsMode,
    muxEnabled: muxEnabled ?? this.muxEnabled,
    muxConcurrency: muxConcurrency ?? this.muxConcurrency,
    fragmentMode: fragmentMode ?? this.fragmentMode,
    sniffing: sniffing ?? this.sniffing,
    ipv6Enabled: ipv6Enabled ?? this.ipv6Enabled,
    blockAds: blockAds ?? this.blockAds,
    autoConnect: autoConnect ?? this.autoConnect,
    collapsedGroups: collapsedGroups ?? this.collapsedGroups,
    systemProxy: systemProxy ?? this.systemProxy,
    desktopTun: desktopTun ?? this.desktopTun,
  );

  Map<String, dynamic> toJson() => {
    'core': core.name,
    'routingMode': routingMode.name,
    'dnsMode': dnsMode.name,
    'muxEnabled': muxEnabled,
    'muxConcurrency': muxConcurrency,
    'fragmentMode': fragmentMode.name,
    'sniffing': sniffing,
    'ipv6Enabled': ipv6Enabled,
    'blockAds': blockAds,
    'autoConnect': autoConnect,
    'collapsedGroups': collapsedGroups,
    'systemProxy': systemProxy,
    'desktopTun': desktopTun,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    core: _enumByName(VpnCore.values, json['core'], VpnCore.xray),
    routingMode: _enumByName(
      RoutingMode.values,
      json['routingMode'],
      RoutingMode.smart,
    ),
    dnsMode: _enumByName(DnsMode.values, json['dnsMode'], DnsMode.cloudflare),
    muxEnabled: json['muxEnabled'] as bool? ?? false,
    muxConcurrency: (json['muxConcurrency'] as num?)?.toInt() ?? 8,
    fragmentMode: _enumByName(
      FragmentMode.values,
      json['fragmentMode'],
      FragmentMode.tlsHello,
    ),
    sniffing: json['sniffing'] as bool? ?? true,
    ipv6Enabled: json['ipv6Enabled'] as bool? ?? false,
    blockAds: json['blockAds'] as bool? ?? true,
    autoConnect: json['autoConnect'] as bool? ?? false,
    collapsedGroups: _stringList(json['collapsedGroups']),
    systemProxy: json['systemProxy'] as bool? ?? true,
    desktopTun: json['desktopTun'] as bool? ?? false,
  );

  static List<String> _stringList(Object? raw) =>
      raw is List ? raw.whereType<String>().toList() : const [];

  static T _enumByName<T extends Enum>(
    List<T> values,
    Object? raw,
    T fallback,
  ) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) return value;
      }
    }
    return fallback;
  }
}
