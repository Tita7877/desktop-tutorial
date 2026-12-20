import 'dart:convert';
import 'dart:math';

import '../models/connection_state.dart';
import '../models/proxy_profile.dart';

/// Parses v2ray-style share links:
/// vless://, vmess://, trojan://, ss://, socks://.
///
/// Hysteria2, TUIC and WireGuard are rejected with a clear message because the
/// bundled Xray-core does not implement them.
class LinkParser {
  static final Random _random = Random.secure();

  static ImportResult parseMany(
    String input, {
    Set<String> existingKeys = const {},
  }) {
    final profiles = <ProxyProfile>[];
    final errors = <String>[];
    final seen = <String>{...existingKeys};
    var duplicates = 0;

    var text = input.replaceFirst('\uFEFF', '').trim();
    if (text.isEmpty) {
      return const ImportResult(errors: ['Вставьте хотя бы одну ссылку']);
    }

    if (_looksLikeSubscriptionUrl(text)) {
      return const ImportResult(
        errors: [
          'Это похоже на ссылку подписки. Вставьте её в поле «Подписка», '
              'а не в список отдельных конфигов.',
        ],
      );
    }

    // Whole clipboard may be a base64-encoded list of links or a JSON
    // subscription wrapped in base64.
    final decodedWhole = _tryDecodeBase64Text(text);
    if (decodedWhole != null &&
        (decodedWhole.contains('://') ||
            decodedWhole.trimLeft().startsWith('[') ||
            decodedWhole.trimLeft().startsWith('{'))) {
      text = decodedWhole;
    }

    final jsonText = text.trimLeft();
    if (jsonText.startsWith('[') || jsonText.startsWith('{')) {
      return _parseJsonPayload(jsonText, existingKeys: existingKeys);
    }

    final tokens = text
        .split(RegExp(r'[\s,]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (!token.contains('://')) {
        final decoded = _tryDecodeBase64Text(token);
        if (decoded != null && decoded.contains('://')) {
          text = decoded;
          tokens
            ..clear()
            ..addAll(
              decoded.split(RegExp(r'[\s,]+')).where((e) => e.isNotEmpty),
            );
          i = -1;
          continue;
        }
        errors.add('«${_short(token)}» — это не ссылка на конфиг');
        continue;
      }

      try {
        final profile = parseOne(token);
        if (seen.add(profile.fingerprintKey)) {
          profiles.add(profile);
        } else {
          duplicates++;
        }
      } on FormatException catch (e) {
        errors.add(e.message);
      } catch (e) {
        errors.add('Не удалось разобрать «${_short(token)}»: $e');
      }
    }

    return ImportResult(
      profiles: profiles,
      errors: errors,
      duplicates: duplicates,
    );
  }

  static ProxyProfile? tryParseOne(String link) {
    try {
      return parseOne(link);
    } on FormatException {
      return null;
    }
  }

  /// Builds a profile from a full Xray JSON config (Happ/v2rayTun JSON
  /// subscription element). Routing, DNS and outbounds are preserved.
  static ProxyProfile? profileFromJsonObject(
    Map<String, dynamic> json, {
    String? id,
    String? name,
    DateTime? addedAt,
  }) {
    final outbounds = json['outbounds'];
    if (outbounds is! List || outbounds.isEmpty) return null;

    final proxy = _findProxyOutbound(outbounds);
    if (proxy == null) return null;

    final protocol = (proxy['protocol'] ?? '').toString().toLowerCase();
    final endpoint = _endpointFromJsonOutbound(proxy);
    final profileId = id ?? _newId();
    final rawName =
        (name ?? json['remarks'] ?? json['remark'] ?? json['name'] ?? '')
            .toString()
            .trim();
    final cleanName = rawName.isEmpty
        ? 'JSON ${_typeForJsonProtocol(protocol).label}'
        : rawName;

    final cleanConfig = Map<String, dynamic>.from(json);
    cleanConfig.remove('remarks');
    cleanConfig.remove('remark');
    cleanConfig.remove('meta');

    return ProxyProfile(
      id: profileId,
      name: cleanName,
      rawLink: 'json://$profileId',
      type: _typeForJsonProtocol(protocol),
      host: endpoint.$1,
      port: endpoint.$2,
      rawConfig: cleanConfig,
      addedAt: addedAt ?? DateTime.now(),
    );
  }

  static ImportResult _parseJsonPayload(
    String text, {
    Set<String> existingKeys = const {},
  }) {
    final profiles = <ProxyProfile>[];
    final errors = <String>[];
    final seen = <String>{...existingKeys};
    var duplicates = 0;

    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } catch (e) {
      return ImportResult(
        errors: ['Некорректный JSON подписки: ${_short(e.toString())}'],
      );
    }

    final items = decoded is List ? decoded : [decoded];
    if (items.isEmpty) {
      return const ImportResult(errors: ['JSON-подписка пустая']);
    }

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final label = 'JSON элемент ${i + 1}';
      try {
        if (item is String) {
          final profile = parseOne(item);
          if (seen.add(profile.fingerprintKey)) {
            profiles.add(profile);
          } else {
            duplicates++;
          }
          continue;
        }

        if (item is! Map) {
          errors.add('$label: ожидался объект или ссылка');
          continue;
        }
        final map = item.cast<String, dynamic>();

        final link = _jsonLink(map);
        if (link != null) {
          var profile = parseOne(link);
          final name = _jsonName(map);
          if (name != null) profile = profile.copyWith(name: name);
          if (seen.add(profile.fingerprintKey)) {
            profiles.add(profile);
          } else {
            duplicates++;
          }
          continue;
        }

        var config = map;
        final nestedConfig = map['config'];
        if (nestedConfig is String) {
          final nested = jsonDecode(nestedConfig);
          if (nested is Map) config = nested.cast<String, dynamic>();
        } else if (nestedConfig is Map) {
          config = nestedConfig.cast<String, dynamic>();
        }

        final profile = profileFromJsonObject(config, name: _jsonName(map));
        if (profile == null) {
          errors.add('$label: нет непустого массива outbounds');
          continue;
        }
        if (seen.add(profile.fingerprintKey)) {
          profiles.add(profile);
        } else {
          duplicates++;
        }
      } catch (e) {
        errors.add('$label: ${_short(e.toString())}');
      }
    }

    if (profiles.isEmpty && errors.isEmpty) {
      errors.add('В JSON-подписке не найдено ни одного конфига');
    }
    return ImportResult(
      profiles: profiles,
      errors: errors,
      duplicates: duplicates,
    );
  }

  static String? _jsonLink(Map<String, dynamic> map) {
    for (final key in const ['url', 'link', 'uri', 'shareLink', 'share_link']) {
      final value = map[key];
      if (value is String && value.contains('://')) return value.trim();
    }
    return null;
  }

  static String? _jsonName(Map<String, dynamic> map) {
    for (final key in const ['remarks', 'remark', 'name', 'title']) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  static Map<String, dynamic>? _findProxyOutbound(List outbounds) {
    const serviceProtocols = {
      'freedom',
      'blackhole',
      'dns',
      'loopback',
      'direct',
    };
    Map<String, dynamic>? firstMap;
    for (final raw in outbounds) {
      if (raw is! Map) continue;
      final map = raw.cast<String, dynamic>();
      firstMap ??= map;
      final protocol = (map['protocol'] ?? '').toString().toLowerCase();
      if (!serviceProtocols.contains(protocol)) return map;
    }
    return firstMap;
  }

  static ProxyType _typeForJsonProtocol(String protocol) {
    return switch (protocol) {
      'vless' => ProxyType.vless,
      'vmess' => ProxyType.vmess,
      'trojan' => ProxyType.trojan,
      'shadowsocks' || 'ss' => ProxyType.shadowsocks,
      'socks' || 'socks5' => ProxyType.socks,
      _ => ProxyType.json,
    };
  }

  static (String, int) _endpointFromJsonOutbound(
    Map<String, dynamic> outbound,
  ) {
    Map<String, dynamic>? settings;
    final rawSettings = outbound['settings'];
    if (rawSettings is Map) settings = rawSettings.cast<String, dynamic>();
    if (settings == null) return ('', 0);

    final vnext = settings['vnext'];
    if (vnext is List && vnext.isNotEmpty && vnext.first is Map) {
      final first = (vnext.first as Map).cast<String, dynamic>();
      return ((first['address'] ?? '').toString(), _asInt(first['port']));
    }

    final servers = settings['servers'];
    if (servers is List && servers.isNotEmpty && servers.first is Map) {
      final first = (servers.first as Map).cast<String, dynamic>();
      return (
        (first['address'] ?? first['server'] ?? '').toString(),
        _asInt(first['port'] ?? first['server_port']),
      );
    }

    return (
      (settings['address'] ?? settings['server'] ?? '').toString(),
      _asInt(settings['port'] ?? settings['server_port']),
    );
  }

  static ProxyProfile parseOne(String raw) {
    final link = raw.trim();
    final lower = link.toLowerCase();
    if (lower.startsWith('vless://')) return _parseVless(link);
    if (lower.startsWith('vmess://')) return _parseVmess(link);
    if (lower.startsWith('trojan://')) return _parseTrojan(link);
    if (lower.startsWith('ss://')) return _parseShadowsocks(link);
    if (lower.startsWith('socks://') || lower.startsWith('socks5://')) {
      return _parseSocks(link);
    }
    if (lower.startsWith('hysteria2://') || lower.startsWith('hy2://')) {
      return _parseOpaque(link, ProxyType.hysteria2);
    }
    if (lower.startsWith('hysteria://')) {
      return _parseOpaque(link, ProxyType.hysteria);
    }
    if (lower.startsWith('tuic://')) {
      return _parseOpaque(link, ProxyType.tuic);
    }
    if (lower.startsWith('wireguard://') || lower.startsWith('wg://')) {
      return _parseOpaque(link, ProxyType.wireguard);
    }
    if (lower.startsWith('anytls://')) {
      return _parseOpaque(link, ProxyType.anytls);
    }
    throw FormatException('Неизвестный формат ссылки: «${_short(link)}»');
  }

  /// Hysteria2/TUIC/WireGuard/AnyTLS are opaque for the Dart layer: the
  /// sing-box core parses the original share link itself.
  static ProxyProfile _parseOpaque(String link, ProxyType type) {
    Uri? uri;
    try {
      uri = Uri.parse(link);
    } catch (_) {
      uri = null;
    }
    final host = uri?.host ?? '';
    final port = uri?.port ?? 0;
    var name = _dec(uri?.fragment ?? '');
    if (name.trim().isEmpty) {
      name = host.isEmpty ? type.label : '${type.label} $host:$port';
    }
    return _buildProfile(
      link: link,
      type: type,
      host: host,
      port: port,
      name: name,
      network: 'tcp',
      security: 'none',
    );
  }

  // ---------------------------------------------------------------------------
  // VLESS

  static ProxyProfile _parseVless(String link) {
    final uri = Uri.parse(link);
    final uuid = _dec(uri.userInfo);
    final host = uri.host;
    final port = uri.port;
    _require(host.isNotEmpty, 'В ссылке VLESS не указан сервер');
    _require(port > 0 && port <= 65535, 'В ссылке VLESS неверный порт');
    _require(uuid.isNotEmpty, 'В ссылке VLESS отсутствует UUID');

    final q = _query(uri);
    final security = _first(q, ['security'], 'none').toLowerCase();
    final pbk = _first(q, ['pbk', 'publickey'], '');
    if (security == 'reality') {
      _require(pbk.isNotEmpty, 'Для Reality не указан public key (pbk)');
    }

    final network = _mapNetwork(_first(q, ['type', 'network', 'net'], 'tcp'));
    final sni = _first(q, ['sni', 'serverName', 'peer'], '');
    final flow = _first(q, ['flow'], '');

    return _buildProfile(
      link: link,
      type: ProxyType.vless,
      host: host,
      port: port,
      name: _name(uri, 'VLESS'),
      uuid: uuid,
      encryption: _first(q, ['encryption'], 'none'),
      flow: flow.isEmpty ? null : flow,
      network: network,
      security: security,
      sni: sni.isEmpty ? null : sni,
      fingerprint: _first(q, ['fp', 'fingerprint'], ''),
      publicKey: pbk.isEmpty ? null : pbk,
      shortId: _first(q, ['sid', 'shortId'], ''),
      spiderX: _first(q, ['spx', 'spiderX'], ''),
      path: _first(q, ['path'], ''),
      hostHeader: _first(q, ['host'], ''),
      serviceName: _first(q, ['serviceName', 'service_name'], ''),
      alpn: _first(q, ['alpn'], ''),
      allowInsecure: _bool(_first(q, ['allowInsecure', 'insecure'], '')),
      headerType: _first(q, ['headerType'], ''),
      mode: _first(q, ['mode'], ''),
    );
  }

  // ---------------------------------------------------------------------------
  // VMess

  static ProxyProfile _parseVmess(String link) {
    final payload = link.substring(link.indexOf('://') + 3);
    final decoded = _tryDecodeBase64Text(payload);
    _require(decoded != null, 'Ссылка VMess содержит некорректный base64');
    final Map<String, dynamic> json;
    try {
      final value = jsonDecode(decoded!);
      json = (value as Map).cast<String, dynamic>();
    } catch (_) {
      throw const FormatException('Ссылка VMess содержит некорректный JSON');
    }

    final host = (json['add'] ?? '').toString();
    final port = _asInt(json['port']);
    final id = (json['id'] ?? '').toString();
    _require(host.isNotEmpty, 'В ссылке VMess не указан сервер');
    _require(port > 0 && port <= 65535, 'В ссылке VMess неверный порт');
    _require(id.isNotEmpty, 'В ссылке VMess отсутствует UUID');

    final tlsRaw = (json['tls'] ?? '').toString().toLowerCase();
    final security = tlsRaw == 'tls' || tlsRaw == 'reality' ? tlsRaw : 'none';
    final network = _mapNetwork((json['net'] ?? 'tcp').toString());
    final headerTypeRaw = (json['type'] ?? '').toString();
    final hostHeader = (json['host'] ?? '').toString();
    final sni = (json['sni'] ?? '').toString();

    return _buildProfile(
      link: link,
      type: ProxyType.vmess,
      host: host,
      port: port,
      name: (json['ps'] ?? '').toString().isEmpty
          ? 'VMess $host:$port'
          : json['ps'].toString(),
      uuid: id,
      alterId: _asInt(json['aid']),
      encryption: (json['scy'] ?? 'auto').toString(),
      network: network,
      security: security,
      sni: sni.isEmpty ? null : sni,
      fingerprint: (json['fp'] ?? '').toString(),
      path: (json['path'] ?? '').toString(),
      hostHeader: hostHeader,
      serviceName: (json['path'] ?? '').toString(),
      alpn: (json['alpn'] ?? '').toString(),
      allowInsecure: _bool(
        (json['allowInsecure'] ?? json['skip-cert-verify'] ?? '').toString(),
      ),
      headerType: headerTypeRaw.isEmpty || headerTypeRaw == 'none'
          ? ''
          : headerTypeRaw,
      mode: (json['mode'] ?? '').toString(),
    );
  }

  // ---------------------------------------------------------------------------
  // Trojan

  static ProxyProfile _parseTrojan(String link) {
    final uri = Uri.parse(link);
    final password = _dec(uri.userInfo);
    final host = uri.host;
    final port = uri.port;
    _require(host.isNotEmpty, 'В ссылке Trojan не указан сервер');
    _require(port > 0 && port <= 65535, 'В ссылке Trojan неверный порт');
    _require(password.isNotEmpty, 'В ссылке Trojan отсутствует пароль');

    final q = _query(uri);
    final security = _first(q, ['security'], 'tls').toLowerCase();
    final sni = _first(q, ['sni', 'peer'], '');
    return _buildProfile(
      link: link,
      type: ProxyType.trojan,
      host: host,
      port: port,
      name: _name(uri, 'Trojan'),
      password: password,
      network: _mapNetwork(_first(q, ['type', 'network'], 'tcp')),
      security: security.isEmpty ? 'tls' : security,
      sni: sni.isEmpty ? null : sni,
      fingerprint: _first(q, ['fp', 'fingerprint'], ''),
      publicKey: _first(q, ['pbk'], ''),
      shortId: _first(q, ['sid'], ''),
      spiderX: _first(q, ['spx'], ''),
      path: _first(q, ['path'], ''),
      hostHeader: _first(q, ['host'], ''),
      serviceName: _first(q, ['serviceName'], ''),
      alpn: _first(q, ['alpn'], ''),
      allowInsecure: _bool(_first(q, ['allowInsecure', 'insecure'], '')),
      headerType: _first(q, ['headerType'], ''),
      mode: _first(q, ['mode'], ''),
    );
  }

  // ---------------------------------------------------------------------------
  // Shadowsocks

  static ProxyProfile _parseShadowsocks(String link) {
    var body = link.substring(link.indexOf('://') + 3);
    String name = '';
    final hash = body.indexOf('#');
    if (hash >= 0) {
      name = _dec(body.substring(hash + 1));
      body = body.substring(0, hash);
    }
    String? query;
    final question = body.indexOf('?');
    if (question >= 0) {
      query = body.substring(question + 1);
      body = body.substring(0, question);
    }
    if (query != null && query.isNotEmpty) {
      final q = Uri.splitQueryString(query);
      final plugin = (q['plugin'] ?? '').trim();
      if (plugin.isNotEmpty) {
        throw const FormatException(
          'Shadowsocks с плагином (obfs/v2ray-plugin) не поддерживается. '
          'Импортируйте обычный SS-конфиг.',
        );
      }
    }

    String userInfo;
    String hostPort;
    if (body.contains('@')) {
      final at = body.lastIndexOf('@');
      userInfo = body.substring(0, at);
      hostPort = body.substring(at + 1);
      final decodedUser = _tryDecodeBase64Text(userInfo);
      userInfo = decodedUser ?? _dec(userInfo);
    } else {
      final decoded = _tryDecodeBase64Text(body);
      _require(
        decoded != null,
        'Ссылка Shadowsocks содержит некорректный base64',
      );
      final at = decoded!.lastIndexOf('@');
      _require(at > 0, 'В ссылке Shadowsocks нет сервера');
      userInfo = decoded.substring(0, at);
      hostPort = decoded.substring(at + 1);
    }

    final colon = userInfo.indexOf(':');
    _require(
      colon > 0,
      'В ссылке Shadowsocks нет метода шифрования или пароля',
    );
    final method = userInfo.substring(0, colon);
    final password = userInfo.substring(colon + 1);
    _require(method.isNotEmpty, 'В ссылке Shadowsocks пустой метод шифрования');
    _require(password.isNotEmpty, 'В ссылке Shadowsocks пустой пароль');

    final hp = _parseHostPort(hostPort);
    return _buildProfile(
      link: link,
      type: ProxyType.shadowsocks,
      host: hp.$1,
      port: hp.$2,
      name: name.isEmpty ? 'Shadowsocks ${hp.$1}:${hp.$2}' : name,
      method: method,
      password: password,
      network: 'tcp',
      security: 'none',
    );
  }

  // ---------------------------------------------------------------------------
  // SOCKS5

  static ProxyProfile _parseSocks(String link) {
    var body = link.substring(link.indexOf('://') + 3);
    String name = '';
    final hash = body.indexOf('#');
    if (hash >= 0) {
      name = _dec(body.substring(hash + 1));
      body = body.substring(0, hash);
    }
    String? userInfo;
    String hostPort;
    if (body.contains('@')) {
      final at = body.lastIndexOf('@');
      userInfo = body.substring(0, at);
      hostPort = body.substring(at + 1);
      final decodedUser = _tryDecodeBase64Text(userInfo);
      userInfo = decodedUser ?? _dec(userInfo);
    } else {
      hostPort = body;
    }

    String? username;
    String? password;
    if (userInfo != null && userInfo.contains(':')) {
      final colon = userInfo.indexOf(':');
      username = userInfo.substring(0, colon);
      password = userInfo.substring(colon + 1);
    }

    final hp = _parseHostPort(hostPort);
    return _buildProfile(
      link: link,
      type: ProxyType.socks,
      host: hp.$1,
      port: hp.$2,
      name: name.isEmpty ? 'SOCKS5 ${hp.$1}:${hp.$2}' : name,
      uuid: username,
      password: password,
      network: 'tcp',
      security: 'none',
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers

  static ProxyProfile _buildProfile({
    required String link,
    required ProxyType type,
    required String host,
    required int port,
    required String name,
    String? uuid,
    String? password,
    String? method,
    int alterId = 0,
    String? flow,
    String? encryption,
    required String network,
    required String security,
    String? sni,
    String? fingerprint,
    String? publicKey,
    String? shortId,
    String? spiderX,
    String? path,
    String? hostHeader,
    String? serviceName,
    String? alpn,
    bool allowInsecure = false,
    String? headerType,
    String? mode,
  }) {
    final cleanName = name.trim().isEmpty
        ? '${type.label} $host:$port'
        : name.trim();
    return ProxyProfile(
      id: _newId(),
      name: cleanName,
      rawLink: link,
      type: type,
      host: host,
      port: port,
      uuid: _emptyToNull(uuid),
      password: _emptyToNull(password),
      method: _emptyToNull(method),
      alterId: alterId,
      flow: _emptyToNull(flow),
      encryption: _emptyToNull(encryption),
      network: network,
      security: security,
      sni: _emptyToNull(sni),
      fingerprint: _emptyToNull(fingerprint),
      publicKey: _emptyToNull(publicKey),
      shortId: _emptyToNull(shortId),
      spiderX: _emptyToNull(spiderX),
      path: _emptyToNull(path),
      hostHeader: _emptyToNull(hostHeader),
      serviceName: _emptyToNull(serviceName),
      alpn: _emptyToNull(alpn),
      allowInsecure: allowInsecure,
      headerType: _emptyToNull(headerType),
      mode: _emptyToNull(mode),
      addedAt: DateTime.now(),
    );
  }

  static String _newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final rnd = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '$now-$rnd';
  }

  static Map<String, String> _query(Uri uri) {
    final result = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      result[key.toLowerCase()] = value;
    });
    return result;
  }

  static String _first(
    Map<String, String> q,
    List<String> keys,
    String fallback,
  ) {
    for (final key in keys) {
      final value = q[key.toLowerCase()];
      if (value != null && value.isNotEmpty) return value;
    }
    return fallback;
  }

  static String _name(Uri uri, String fallback) {
    final fragment = _dec(uri.fragment);
    if (fragment.isNotEmpty) return fragment;
    return '$fallback ${uri.host}:${uri.port}';
  }

  static String _mapNetwork(String raw) {
    final value = raw.trim().toLowerCase();
    if (value.isEmpty || value == 'none') return 'tcp';
    if (value == 'raw') return 'tcp';
    if (value == 'websocket') return 'ws';
    if (value == 'gun') return 'grpc';
    if (value == 'h2' || value == 'http') return 'http';
    if (value == 'splithttp') return 'xhttp';
    if (value == 'quic') {
      throw const FormatException(
        'QUIC-транспорт не поддерживается этим профилем. Используйте WS, gRPC, '
        'HTTPUpgrade, XHTTP или Reality.',
      );
    }
    if (value == 'kcp' || value == 'mkcp') {
      throw const FormatException(
        'mKCP-транспорт не поддерживается. Используйте WS, gRPC или XHTTP.',
      );
    }
    const supported = {'tcp', 'ws', 'grpc', 'http', 'httpupgrade', 'xhttp'};
    if (!supported.contains(value)) {
      throw FormatException('Неизвестный транспорт «$raw»');
    }
    return value;
  }

  static (String, int) _parseHostPort(String raw) {
    var value = raw.trim();
    if (value.startsWith('//')) value = value.substring(2);
    value = value.split('/').first;
    final uri = Uri.tryParse('ss://$value');
    final host = uri?.host ?? '';
    final port = uri?.port ?? 0;
    _require(host.isNotEmpty, 'Не удалось определить сервер в ссылке');
    _require(port > 0 && port <= 65535, 'Неверный порт в ссылке');
    return (host, port);
  }

  static int _asInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _bool(String value) {
    final v = value.toLowerCase();
    return v == '1' || v == 'true' || v == 'yes';
  }

  static String _dec(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  static String? _emptyToNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _tryDecodeBase64Text(String value) {
    var normalized = value.trim().replaceAll('-', '+').replaceAll('_', '/');
    normalized = normalized.replaceAll(RegExp(r'\s'), '');
    if (normalized.isEmpty) return null;
    try {
      final padded = normalized.padRight((normalized.length + 3) ~/ 4 * 4, '=');
      final bytes = base64.decode(padded);
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  static bool _looksLikeSubscriptionUrl(String text) {
    if (text.contains('\n')) return false;
    final lower = text.toLowerCase();
    return (lower.startsWith('http://') || lower.startsWith('https://')) &&
        !lower.contains('#'); // proxy links never use http(s) scheme
  }

  static String _short(String value) =>
      value.length <= 42 ? value : '${value.substring(0, 39)}…';

  static void _require(bool condition, String message) {
    if (!condition) throw FormatException(message);
  }
}
