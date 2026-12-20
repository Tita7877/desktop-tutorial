import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/connection_state.dart';
import '../models/proxy_profile.dart';
import '../parsers/link_parser.dart';

class StorageService {
  StorageService._(this._prefs);

  final SharedPreferences _prefs;

  static const _profilesKey = 'profiles_v1';
  static const _settingsKey = 'settings_v1';
  static const _activeIdKey = 'active_profile_v1';
  static const _subscriptionKey = 'subscription_v1';
  static const _subscriptionsKey = 'subscriptions_v2';

  static Future<StorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService._(prefs);
  }

  List<ProxyProfile> loadProfiles() {
    final raw = _prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      final result = <ProxyProfile>[];
      for (final item in list) {
        if (item is! Map) continue;
        try {
          final rawLink = item['rawLink'] as String? ?? '';
          final name = (item['name'] as String?)?.trim();
          final id = item['id'] as String?;
          final addedAt = DateTime.tryParse(item['addedAt'] as String? ?? '');
          final rawJson = item['rawJson'] as String?;
          final subscriptionUrl = item['subscriptionUrl'] as String?;

          if (rawJson != null && rawJson.isNotEmpty) {
            try {
              final decoded = jsonDecode(rawJson);
              if (decoded is Map) {
                final profile = LinkParser.profileFromJsonObject(
                  decoded.cast<String, dynamic>(),
                  id: id,
                  name: name,
                  addedAt: addedAt,
                );
                if (profile != null) {
                  result.add(
                    profile.copyWith(subscriptionUrl: subscriptionUrl),
                  );
                  continue;
                }
              }
            } catch (_) {
              // Fall through to the share-link parser below.
            }
          }

          if (rawLink.isEmpty) continue;
          final parsed = LinkParser.tryParseOne(rawLink);
          if (parsed == null) continue;
          result.add(
            ProxyProfile(
              id: id == null || id.isEmpty ? parsed.id : id,
              name: name == null || name.isEmpty ? parsed.name : name,
              rawLink: parsed.rawLink,
              type: parsed.type,
              host: parsed.host,
              port: parsed.port,
              uuid: parsed.uuid,
              password: parsed.password,
              method: parsed.method,
              alterId: parsed.alterId,
              flow: parsed.flow,
              encryption: parsed.encryption,
              network: parsed.network,
              security: parsed.security,
              sni: parsed.sni,
              fingerprint: parsed.fingerprint,
              publicKey: parsed.publicKey,
              shortId: parsed.shortId,
              spiderX: parsed.spiderX,
              path: parsed.path,
              hostHeader: parsed.hostHeader,
              serviceName: parsed.serviceName,
              alpn: parsed.alpn,
              allowInsecure: parsed.allowInsecure,
              headerType: parsed.headerType,
              mode: parsed.mode,
              rawConfig: parsed.rawConfig,
              subscriptionUrl: subscriptionUrl,
              addedAt: addedAt ?? parsed.addedAt,
            ),
          );
        } catch (_) {
          // Skip a corrupt entry instead of dropping every saved profile.
        }
      }
      return result;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProfiles(List<ProxyProfile> profiles) async {
    final data = profiles.map((e) => e.toJson()).toList();
    await _prefs.setString(_profilesKey, jsonEncode(data));
  }

  AppSettings loadSettings() {
    final raw = _prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final map = jsonDecode(raw);
      if (map is Map) {
        return AppSettings.fromJson(map.cast<String, dynamic>());
      }
    } catch (_) {
      // Ignore corrupt settings and fall back to defaults.
    }
    return const AppSettings();
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  String? loadActiveId() => _prefs.getString(_activeIdKey);

  Future<void> saveActiveId(String? id) async {
    if (id == null) {
      await _prefs.remove(_activeIdKey);
    } else {
      await _prefs.setString(_activeIdKey, id);
    }
  }

  SubscriptionInfo? loadSubscription() {
    final raw = _prefs.getString(_subscriptionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map) {
        return SubscriptionInfo.fromJson(map.cast<String, dynamic>());
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  Future<void> saveSubscription(SubscriptionInfo? info) async {
    if (info == null) {
      await _prefs.remove(_subscriptionKey);
    } else {
      await _prefs.setString(_subscriptionKey, jsonEncode(info.toJson()));
    }
  }

  List<SubscriptionInfo> loadSubscriptions() {
    final raw = _prefs.getString(_subscriptionsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          return list
              .whereType<Map>()
              .map((e) => SubscriptionInfo.fromJson(e.cast<String, dynamic>()))
              .where((e) => e.url.isNotEmpty)
              .toList();
        }
      } catch (_) {
        // Fall back to the legacy single-subscription record.
      }
    }
    final legacy = loadSubscription();
    return legacy == null ? [] : [legacy];
  }

  Future<void> saveSubscriptions(List<SubscriptionInfo> subscriptions) async {
    await _prefs.setString(
      _subscriptionsKey,
      jsonEncode(subscriptions.map((e) => e.toJson()).toList()),
    );
    await _prefs.remove(_subscriptionKey);
  }

  Future<void> clearAll() async {
    await _prefs.remove(_profilesKey);
    await _prefs.remove(_settingsKey);
    await _prefs.remove(_activeIdKey);
    await _prefs.remove(_subscriptionKey);
    await _prefs.remove(_subscriptionsKey);
  }
}
