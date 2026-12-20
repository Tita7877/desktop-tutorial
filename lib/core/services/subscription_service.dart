import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/connection_state.dart';
import '../models/proxy_profile.dart';
import '../parsers/link_parser.dart';

class SubscriptionFetchResult {
  const SubscriptionFetchResult({
    this.profiles = const [],
    this.errors = const [],
    this.info,
  });

  final List<ProxyProfile> profiles;
  final List<String> errors;
  final SubscriptionInfo? info;
}

class SubscriptionService {
  static const int _maxBytes = 4 * 1024 * 1024;

  Future<SubscriptionFetchResult> fetch(
    String url, {
    Set<String> existingKeys = const {},
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw const FormatException('Введите корректный http(s)-адрес подписки');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'TitaVpnCL/1.0 (Xray)');
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Сервер подписки ответил ${response.statusCode}',
          uri: uri,
        );
      }

      final chunks = <int>[];
      await for (final chunk in response) {
        chunks.addAll(chunk);
        if (chunks.length > _maxBytes) {
          throw const FormatException('Подписка слишком большая (больше 4 МБ)');
        }
      }

      final body = utf8.decode(chunks, allowMalformed: true).trim();
      if (body.isEmpty) {
        throw const FormatException('Подписка пустая');
      }

      final parsed = LinkParser.parseMany(body, existingKeys: existingKeys);
      final title = _parseTitle(response.headers.value('profile-title'), uri);
      final info =
          _parseUserInfo(
            response.headers.value('subscription-userinfo'),
            url,
          )?.copyWith(title: title) ??
          SubscriptionInfo(url: url, title: title, updatedAt: DateTime.now());
      return SubscriptionFetchResult(
        profiles: parsed.profiles,
        errors: parsed.errors,
        info: info,
      );
    } on SocketException catch (e) {
      // A common mistake is pasting a proxy host:port as a subscription URL,
      // or using http:// against a TLS-only port. Try https once, then explain.
      if (uri.scheme == 'http') {
        try {
          return await fetch(
            uri.replace(scheme: 'https').toString(),
            existingKeys: existingKeys,
          );
        } catch (_) {
          // Fall through to the readable error below.
        }
      }
      throw FormatException(_networkHint(uri, e));
    } on HandshakeException catch (e) {
      throw FormatException(
        'Не удалось установить TLS-соединение с ${uri.host}:${uri.port}. '
        'Проверьте схему http/https и сертификат сервера. Ошибка: $e',
      );
    } on TimeoutException catch (e) {
      throw FormatException(
        'Сервер подписки ${uri.host}:${uri.port} не ответил за 30 секунд. '
        'Проверьте URL и доступность сервера. Ошибка: $e',
      );
    } finally {
      client.close(force: true);
    }
  }

  String _networkHint(Uri uri, Object error) {
    final looksLikeProxyAddress = uri.path.isEmpty || uri.path == '/';
    final proxyHint = looksLikeProxyAddress
        ? 'Похоже, это адрес прокси-сервера, а не полный URL подписки. '
        : '';
    return 'Не удалось получить подписку с ${uri.host}:${uri.port}. '
        '$proxyHint'
        'Проверьте полный URL подписки (обычно он содержит /sub/...), '
        'доступность сервера без VPN и схему http/https. '
        'Техническая ошибка: $error';
  }

  String _parseTitle(String? header, Uri uri) {
    var raw = header?.trim() ?? '';
    if (raw.isNotEmpty) {
      try {
        raw = Uri.decodeComponent(raw);
      } catch (_) {}
      // Happ/Remnawave sends the title as base64 UTF-8.
      final decoded = _tryBase64(raw);
      if (decoded != null && decoded.trim().isNotEmpty) {
        return decoded.trim();
      }
      return raw;
    }
    return uri.host.isEmpty ? 'Подписка' : uri.host;
  }

  String? _tryBase64(String value) {
    try {
      var normalized = value.replaceAll('-', '+').replaceAll('_', '/');
      normalized = normalized.padRight((normalized.length + 3) ~/ 4 * 4, '=');
      return utf8.decode(base64.decode(normalized), allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  SubscriptionInfo? _parseUserInfo(String? header, String url) {
    if (header == null || header.trim().isEmpty) return null;
    final map = <String, String>{};
    for (final part in header.split(';')) {
      final index = part.indexOf('=');
      if (index <= 0) continue;
      map[part.substring(0, index).trim()] = part.substring(index + 1).trim();
    }
    final total = int.tryParse(map['total'] ?? '') ?? 0;
    final upload = int.tryParse(map['upload'] ?? '') ?? 0;
    final download = int.tryParse(map['download'] ?? '') ?? 0;
    final expireSeconds = int.tryParse(map['expire'] ?? '') ?? 0;
    return SubscriptionInfo(
      url: url,
      upload: upload,
      download: download,
      total: total,
      expireAt: expireSeconds > 0
          ? DateTime.fromMillisecondsSinceEpoch(expireSeconds * 1000)
          : null,
      updatedAt: DateTime.now(),
    );
  }
}
