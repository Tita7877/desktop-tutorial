import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/xray_config_builder.dart';
import '../models/app_settings.dart';
import '../models/connection_state.dart';
import '../models/proxy_profile.dart';
import '../parsers/link_parser.dart';
import '../utils/formatters.dart';
import 'desktop_engine.dart';
import 'ping_service.dart';
import 'singbox_engine.dart';
import 'storage_service.dart';
import 'subscription_service.dart';
import 'vpn_bridge.dart';

/// Central application state: profiles, settings, connection and traffic.
class AppController extends ChangeNotifier {
  AppController({
    required StorageService storage,
    required VpnBridge bridge,
    this.autoPing = true,
    this.verifyDesktopTraffic = true,
    bool? useDesktopEngine,
  }) : _storage = storage,
       _bridge = bridge {
    if (useDesktopEngine ?? DesktopEngine.supported) {
      _desktop = DesktopEngine();
    }
  }

  /// Whether TCP ping checks run automatically. Disabled by UI snapshot tests.
  final bool autoPing;

  /// Desktop: send a real request through the proxy after connecting to make
  /// sure the server actually passes traffic. Disabled by tests.
  final bool verifyDesktopTraffic;

  final StorageService _storage;
  final VpnBridge _bridge;
  final SingBoxEngine _singBox = SingBoxEngine();
  DesktopEngine? _desktop;
  final SubscriptionService _subscriptionService = SubscriptionService();

  List<ProxyProfile> _profiles = [];
  AppSettings _settings = const AppSettings();
  String? _activeId;
  List<SubscriptionInfo> _subscriptions = [];
  VpnCore _activeCore = VpnCore.xray;
  VpnCore? _launchCore;

  ConnectionPhase _phase = ConnectionPhase.disconnected;
  String? _error;
  String? _coreVersion;
  bool _nativeAvailable = true;
  bool _initialized = false;
  bool _disposed = false;

  DateTime? _connectedAt;
  int _rxTotal = 0;
  int _txTotal = 0;
  int _rxSpeed = 0;
  int _txSpeed = 0;
  int _lastRxTotal = 0;
  int _lastTxTotal = 0;
  DateTime? _lastStatsAt;
  DateTime? _connectStartedAt;

  List<CoreLog> _logs = [];
  int _lastLogId = 0;
  int _localLogId = -1;
  Timer? _pollTimer;
  Timer? _autoPingTimer;
  bool _polling = false;
  bool _subscriptionLoading = false;
  bool _pingingAll = false;
  int _tick = 0;

  final Map<String, int> _pings = {};

  // ---------------------------------------------------------------------------
  // Getters

  List<ProxyProfile> get profiles => List.unmodifiable(_profiles);
  AppSettings get settings => _settings;
  String? get activeId => _activeId;
  List<SubscriptionInfo> get subscriptions => List.unmodifiable(_subscriptions);
  SubscriptionInfo? get subscription =>
      _subscriptions.isEmpty ? null : _subscriptions.last;
  ConnectionPhase get phase => _phase;
  String? get error => _error;
  String? get coreVersion => _coreVersion;
  bool get nativeAvailable => _nativeAvailable;
  bool get initialized => _initialized;
  bool get subscriptionLoading => _subscriptionLoading;
  bool get isPingingAll => _pingingAll;
  bool get isDesktop => _desktop != null;
  DesktopEngine? get desktop => _desktop;
  int? get desktopProxyPort => _desktop?.proxyPort;
  VpnCore get activeCore => _activeCore;
  VpnCore? get launchCore => _launchCore;
  bool get restartRequired =>
      _desktop == null && _launchCore != null && _settings.core != _launchCore;
  String get engineLabel => _settings.core.label;

  DateTime? get connectedAt => _connectedAt;
  int get rxTotal => _rxTotal;
  int get txTotal => _txTotal;
  int get rxSpeed => _rxSpeed;
  int get txSpeed => _txSpeed;
  int get tick => _tick;
  List<CoreLog> get logs => List.unmodifiable(_logs);

  ProxyProfile? get activeProfile {
    if (_activeId == null) return null;
    for (final p in _profiles) {
      if (p.id == _activeId) return p;
    }
    return _profiles.isEmpty ? null : _profiles.first;
  }

  String get connectedDuration {
    final since = _connectedAt;
    if (since == null || _phase != ConnectionPhase.connected) return '00:00:00';
    return Formatters.duration(DateTime.now().difference(since));
  }

  int? pingFor(ProxyProfile profile) => _pings[profile.id];

  bool get hasProfiles => _profiles.isNotEmpty;

  // ---------------------------------------------------------------------------
  // Lifecycle

  Future<void> init() async {
    _profiles = _storage.loadProfiles();
    _settings = _storage.loadSettings();
    _launchCore = _settings.core;
    _activeId = _storage.loadActiveId();
    _subscriptions = _storage.loadSubscriptions();
    _ensureSubscriptionRecords();
    if (_profiles.isNotEmpty &&
        (_activeId == null || !_profiles.any((p) => p.id == _activeId))) {
      _activeId = _profiles.first.id;
    }

    _activeCore = _settings.core;
    if (_desktop != null) {
      _nativeAvailable = await _desktop!.init();
      _desktop!.setCore(_settings.core);
      _coreVersion = _desktop!.version;
      if (!_nativeAvailable) {
        _addLocalLog(
          'Ядра sing-box/xray не найдены. Переустановите приложение или '
          'укажите TITAVPN_ENGINE_DIR.',
        );
      } else if (_coreVersion != null && _coreVersion!.isNotEmpty) {
        _addLocalLog('Ядро: $_coreVersion');
        _addLocalLog(
          'Прокси-порт: 127.0.0.1:${_desktop!.proxyPort}. '
          'Системный прокси: ${_settings.systemProxy ? 'вкл' : 'выкл'}',
        );
      }
    } else {
      final info = await _bridge.init(loadXray: _settings.core == VpnCore.xray);
      _nativeAvailable = _bridge.available;
      _coreVersion = info['version']?.toString();
      if (_settings.core == VpnCore.singbox) {
        final singBoxReady = await _singBox.init();
        if (!singBoxReady) {
          _addLocalLog(
            'sing-box недоступен. Проверьте, что native-модуль собран и iOS-расширение настроено.',
          );
        } else {
          _coreVersion = _singBox.version ?? _coreVersion;
        }
      }
      if (!_nativeAvailable) {
        _addLocalLog(
          'Нативный VPN-модуль недоступен в этой сборке. '
          'Для туннеля нужен Android/iOS билд.',
        );
      } else if (_coreVersion != null && _coreVersion!.isNotEmpty) {
        _addLocalLog('Ядро: $_coreVersion');
      }
    }

    _initialized = true;
    _emit();

    final status = _desktop != null
        ? await _desktop!.status()
        : _settings.core == VpnCore.singbox
        ? await _singBox.status()
        : await _bridge.status();
    _applyStatus(status);
    await _pullLogs();
    _emit();
    if (autoPing) {
      unawaited(pingAllProfiles());
      _startAutoPing();
    }

    if (_settings.autoConnect &&
        activeProfile != null &&
        !restartRequired &&
        (_nativeAvailable || _settings.core == VpnCore.singbox)) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (!_disposed && _phase == ConnectionPhase.disconnected) {
          connect();
        }
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _autoPingTimer?.cancel();
    _singBox.dispose();
    _desktop?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Profiles & import

  Future<ImportResult> importLinks(String text) async {
    final existing = _profiles.map((p) => p.fingerprintKey).toSet();
    final result = LinkParser.parseMany(text, existingKeys: existing);
    if (result.profiles.isNotEmpty) {
      _profiles = [..._profiles, ...result.profiles];
      _activeId ??= result.profiles.first.id;
      await _storage.saveProfiles(_profiles);
      await _storage.saveActiveId(_activeId);
      _addLocalLog('Импортировано профилей: ${result.profiles.length}');
      _emit();
      unawaited(pingAllProfiles());
    }
    return result;
  }

  Future<ImportResult> importSubscription(String url) async {
    final targetUrl = url.trim();
    _subscriptionLoading = true;
    _emit();
    try {
      final previousActive = activeProfile;
      final oldSourceProfiles = _profiles
          .where((p) => p.subscriptionUrl == targetUrl)
          .toList();
      final otherProfiles = _profiles
          .where((p) => p.subscriptionUrl != targetUrl)
          .toList();

      // Do not deduplicate against the old copy of this same subscription:
      // refresh must be able to replace it. Manual profiles are also ignored
      // here so they can be adopted by the subscription on first re-import
      // after upgrading from the single-subscription version.
      final existingKeys = otherProfiles
          .where(
            (p) => p.subscriptionUrl != null && p.subscriptionUrl!.isNotEmpty,
          )
          .map((p) => p.fingerprintKey)
          .toSet();
      final fetched = await _subscriptionService.fetch(
        targetUrl,
        existingKeys: existingKeys,
      );

      final tagged = fetched.profiles
          .map((p) => p.copyWith(subscriptionUrl: targetUrl))
          .toList();

      if (tagged.isNotEmpty) {
        final taggedKeys = tagged.map((p) => p.fingerprintKey).toSet();
        final remaining = otherProfiles.where((profile) {
          final source = profile.subscriptionUrl;
          if (source != null && source.isNotEmpty) return true;
          return !taggedKeys.contains(profile.fingerprintKey);
        }).toList();
        _profiles = [...remaining, ...tagged];

        if (previousActive != null &&
            previousActive.subscriptionUrl == targetUrl) {
          final match = _findProfileByKey(
            tagged,
            previousActive.fingerprintKey,
          );
          _activeId = match?.id ?? tagged.first.id;
        } else if (_activeId == null ||
            !_profiles.any((p) => p.id == _activeId)) {
          _activeId = tagged.first.id;
        }

        await _storage.saveProfiles(_profiles);
        await _storage.saveActiveId(_activeId);
        _addLocalLog(
          'Подписка обновлена: ${tagged.length} профилей'
          '${oldSourceProfiles.isEmpty ? '' : ' (заменено ${oldSourceProfiles.length})'}',
        );
      } else {
        _addLocalLog('Подписка не вернула новых профилей');
      }

      final existingInfo = _findSubscription(targetUrl);
      final title =
          fetched.info?.title ??
          existingInfo?.title ??
          _fallbackSubscriptionTitle(targetUrl);
      final info =
          (fetched.info ??
                  existingInfo ??
                  SubscriptionInfo(url: targetUrl, title: title))
              .copyWith(title: title, updatedAt: DateTime.now());
      _subscriptions = [
        ..._subscriptions.where((s) => s.url != targetUrl),
        info,
      ];
      await _storage.saveSubscriptions(_subscriptions);
      _emit();
      unawaited(pingAllProfiles());
      return ImportResult(profiles: tagged, errors: fetched.errors);
    } finally {
      _subscriptionLoading = false;
      _emit();
    }
  }

  Future<int> refreshSubscription(String url) async {
    if (url.trim().isEmpty) return 0;
    final result = await importSubscription(url);
    return result.profiles.length;
  }

  Future<void> deleteSubscription(String url) async {
    final target = url.trim();
    if (target.isEmpty) return;
    final affected = _profiles.where((p) => p.subscriptionUrl == target);
    if (affected.any((p) => p.id == _activeId)) {
      await disconnect();
    }
    _profiles = _profiles.where((p) => p.subscriptionUrl != target).toList();
    _subscriptions = _subscriptions.where((s) => s.url != target).toList();
    if (_profiles.isEmpty) {
      _activeId = null;
    } else if (!_profiles.any((p) => p.id == _activeId)) {
      _activeId = _profiles.first.id;
    }
    await _storage.saveProfiles(_profiles);
    await _storage.saveActiveId(_activeId);
    await _storage.saveSubscriptions(_subscriptions);
    _emit();
  }

  Future<void> selectProfile(String id) async {
    if (!_profiles.any((p) => p.id == id)) return;
    _activeId = id;
    await _storage.saveActiveId(id);
    _emit();
    _pingActive();
  }

  Future<void> deleteProfile(String id) async {
    if (_activeId == id) {
      await disconnect();
    }
    _profiles = _profiles.where((p) => p.id != id).toList();
    if (_activeId == id) {
      _activeId = _profiles.isEmpty ? null : _profiles.first.id;
    }
    _pings.remove(id);
    await _storage.saveProfiles(_profiles);
    await _storage.saveActiveId(_activeId);
    _emit();
  }

  Future<void> renameProfile(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _profiles = _profiles
        .map((p) => p.id == id ? p.copyWith(name: trimmed) : p)
        .toList();
    await _storage.saveProfiles(_profiles);
    _emit();
  }

  Future<void> clearProfiles() async {
    await disconnect();
    _profiles = [];
    _activeId = null;
    _subscriptions = [];
    _pings.clear();
    await _storage.saveProfiles(_profiles);
    await _storage.saveActiveId(null);
    await _storage.saveSubscriptions(_subscriptions);
    _emit();
  }

  Future<int> pingProfile(ProxyProfile profile) async {
    final result = await PingService.tcpPing(profile);
    _pings[profile.id] = result;
    _emit();
    return result;
  }

  void _pingActive() {
    if (kIsWeb) return;
    final profile = activeProfile;
    if (profile == null) return;
    unawaited(pingProfile(profile));
  }

  /// Automatically checks every configured server over TCP. Runs after
  /// startup/import and every 90 seconds while the app is alive.
  Future<void> pingAllProfiles() async {
    if (kIsWeb || _pingingAll || !autoPing) return;
    final queue = _profiles
        .where((profile) => profile.host.trim().isNotEmpty)
        .toList();
    if (queue.isEmpty) return;

    _pingingAll = true;
    _emit();
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final profile = queue.removeAt(0);
        var ms = -1;
        try {
          ms = await PingService.tcpPing(profile);
        } catch (_) {
          ms = -1;
        }
        if (_disposed) return;
        _pings[profile.id] = ms;
        _emit();
      }
    }

    try {
      final workers = min(4, queue.length);
      await Future.wait(List.generate(workers, (_) => worker()));
    } finally {
      _pingingAll = false;
      if (!_disposed) _emit();
    }
  }

  void _startAutoPing() {
    _autoPingTimer?.cancel();
    _autoPingTimer = Timer.periodic(const Duration(seconds: 90), (_) {
      if (!_disposed && !_pingingAll) {
        unawaited(pingAllProfiles());
      }
    });
  }

  void _ensureSubscriptionRecords() {
    final known = _subscriptions.map((e) => e.url).toSet();
    for (final profile in _profiles) {
      final url = profile.subscriptionUrl;
      if (url == null || url.isEmpty || !known.add(url)) continue;
      _subscriptions.add(
        SubscriptionInfo(
          url: url,
          title: _fallbackSubscriptionTitle(url),
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  SubscriptionInfo? _findSubscription(String url) {
    for (final info in _subscriptions) {
      if (info.url == url) return info;
    }
    return null;
  }

  ProxyProfile? _findProfileByKey(List<ProxyProfile> profiles, String key) {
    for (final profile in profiles) {
      if (profile.fingerprintKey == key) return profile;
    }
    return null;
  }

  String _fallbackSubscriptionTitle(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isEmpty ? 'Подписка' : host;
  }

  Future<int> measureProxyDelay() async {
    final profile = activeProfile;
    if (profile == null) return -1;
    if (_desktop != null) return _desktop!.measureDelay(profile);
    try {
      final config = XrayConfigBuilder.build(profile, _settings);
      return await _bridge.measureDelay(configJson: jsonEncode(config));
    } catch (_) {
      return -1;
    }
  }

  // ---------------------------------------------------------------------------
  // Settings

  Future<void> updateSettings(AppSettings next) async {
    final coreChanged = next.core != _settings.core;
    if (coreChanged && _phase.isActive) {
      await disconnect();
    }
    _settings = next;
    _desktop?.setCore(next.core);
    if (!coreChanged || _desktop != null) {
      _activeCore = next.core;
    }
    await _storage.saveSettings(next);
    _emit();
  }

  bool isGroupCollapsed(String key) => _settings.collapsedGroups.contains(key);

  /// Folds or unfolds a subscription group on the Configs tab. The choice is
  /// part of AppSettings, so hidden city lists survive a restart.
  Future<void> toggleGroupCollapsed(String key) async {
    final next = _settings.collapsedGroups.toSet();
    if (!next.remove(key)) next.add(key);
    _settings = _settings.copyWith(collapsedGroups: next.toList());
    await _storage.saveSettings(_settings);
    _emit();
  }

  Future<void> openSystemVpnSettings() async {
    if (_desktop != null) {
      await _desktop!.openSystemSettings();
    } else if (_settings.core == VpnCore.singbox) {
      await _singBox.openSettings();
    } else {
      await _bridge.openSystemVpnSettings();
    }
  }

  Future<void> resetEverything() async {
    await disconnect();
    await _storage.clearAll();
    _profiles = [];
    _settings = const AppSettings();
    _activeId = null;
    _subscriptions = [];
    _activeCore = VpnCore.xray;
    _logs = [];
    _lastLogId = 0;
    _localLogId = -1;
    _pings.clear();
    _emit();
  }

  // ---------------------------------------------------------------------------
  // Connection

  Future<bool> toggleConnection() async {
    if (_phase == ConnectionPhase.connected ||
        _phase == ConnectionPhase.connecting) {
      await disconnect();
      return false;
    }
    if (_phase == ConnectionPhase.disconnecting) return false;
    return connect();
  }

  Future<bool> connect() async {
    if (restartRequired) {
      _error = 'Для смены ядра перезапустите приложение';
      _phase = ConnectionPhase.error;
      _emit();
      return false;
    }
    final profile = activeProfile;
    if (profile == null) {
      _error = 'Сначала добавьте конфиг через «+» на главной';
      _phase = ConnectionPhase.error;
      _emit();
      return false;
    }
    if (_phase == ConnectionPhase.connecting ||
        _phase == ConnectionPhase.connected ||
        _phase == ConnectionPhase.disconnecting) {
      return _phase == ConnectionPhase.connected;
    }
    if (_desktop != null) {
      return _connectDesktop(profile);
    }
    final useSingBox = _settings.core == VpnCore.singbox;
    if (useSingBox) {
      if (profile.rawConfig != null) {
        _error =
            'Этот JSON-профиль использует ядро Xray. Переключите ядро на Xray.';
        _phase = ConnectionPhase.error;
        _emit();
        return false;
      }
      if (!await _singBox.init()) {
        _error =
            'sing-box недоступен в этой сборке. Проверьте установку native-модуля '
            'и iOS-расширения.';
        _phase = ConnectionPhase.error;
        _emit();
        return false;
      }
    } else {
      if (profile.type.requiresSingBox) {
        _error =
            '${profile.type.label} работает только через sing-box. '
            'Переключите ядро в настройках.';
        _phase = ConnectionPhase.error;
        _emit();
        return false;
      }
      if (!_nativeAvailable) {
        _error =
            'VPN-модуль Xray недоступен. Запустите Android- или iOS-сборку.';
        _phase = ConnectionPhase.error;
        _emit();
        return false;
      }
    }

    String? configJson;
    if (!useSingBox) {
      try {
        final config = XrayConfigBuilder.build(profile, _settings);
        configJson = jsonEncode(config);
      } on ConfigBuildException catch (e) {
        _error = e.message;
        _phase = ConnectionPhase.error;
        _emit();
        return false;
      }
    }
    final previousCore = _activeCore;
    _activeCore = useSingBox ? VpnCore.singbox : VpnCore.xray;
    if (previousCore != _activeCore) {
      _lastLogId = 0;
    }
    // Android/iOS allow only one active VPN. Make sure the other engine is
    // stopped before starting the selected one.
    if (useSingBox) {
      await _bridge.disconnect();
    } else {
      await _singBox.disconnect();
    }

    _phase = ConnectionPhase.connecting;
    _error = null;
    _connectedAt = null;
    _rxTotal = 0;
    _txTotal = 0;
    _rxSpeed = 0;
    _txSpeed = 0;
    _lastRxTotal = 0;
    _lastTxTotal = 0;
    _lastStatsAt = null;
    _addLocalLog(
      'Подключение к «${profile.name}» (${profile.displayAddress}) · '
      '${_activeCore.label}…',
    );
    _connectStartedAt = DateTime.now();
    _emit();

    try {
      final status = useSingBox
          ? await _singBox.connect(profile.rawLink, settings: _settings)
          : await _bridge.connect(
              configJson: configJson!,
              label: profile.name,
              ipv6: _settings.ipv6Enabled,
              sniffing: _settings.sniffing,
            );
      _applyStatus(status);
      if (status.phase == ConnectionPhase.error) {
        _error = status.error ?? 'Ядро не запустилось';
        _phase = ConnectionPhase.error;
        await _pullLogs();
      }
      // Start polling only after the native call returned. Polling before it
      // can observe the old "disconnected" state and stop itself, leaving the
      // UI stuck forever on "Подключение…".
      if (_phase == ConnectionPhase.disconnected) {
        _phase = ConnectionPhase.connecting;
      }
      if (_phase != ConnectionPhase.error) {
        _startPolling();
      }
      _emit();
      return _phase == ConnectionPhase.connected ||
          _phase == ConnectionPhase.connecting;
    } on PlatformException catch (e) {
      _phase = ConnectionPhase.error;
      _connectStartedAt = null;
      _error = _humanizePlatformError(e);
      _addLocalLog('Ошибка подключения: $_error');
      _stopPolling();
      await _pullLogs();
      _emit();
      return false;
    } catch (e) {
      _phase = ConnectionPhase.error;
      _connectStartedAt = null;
      _error = e.toString();
      _addLocalLog('Ошибка подключения: $e');
      _stopPolling();
      await _pullLogs();
      _emit();
      return false;
    }
  }

  Future<bool> _connectDesktop(ProxyProfile profile) async {
    _activeCore = _settings.core;
    _phase = ConnectionPhase.connecting;
    _error = null;
    _connectedAt = null;
    _rxTotal = 0;
    _txTotal = 0;
    _rxSpeed = 0;
    _txSpeed = 0;
    _lastRxTotal = 0;
    _lastTxTotal = 0;
    _lastStatsAt = null;
    _connectStartedAt = DateTime.now();
    _lastLogId = 0;
    _addLocalLog(
      'Подключение к «${profile.name}» (${profile.displayAddress}) · '
      '${_activeCore.label}…',
    );
    _emit();

    try {
      final status = await _desktop!.connect(
        profile,
        _settings,
        tun: _settings.desktopTun,
        verifyTraffic: verifyDesktopTraffic,
      );
      _applyStatus(status);
      if (status.phase == ConnectionPhase.error) {
        _error = status.error ?? 'Ядро не запустилось';
        _phase = ConnectionPhase.error;
        await _pullLogs();
      }
      if (_phase == ConnectionPhase.disconnected) {
        _phase = ConnectionPhase.connecting;
      }
      if (_phase != ConnectionPhase.error) {
        _startPolling();
      }
      _emit();
      return _phase == ConnectionPhase.connected ||
          _phase == ConnectionPhase.connecting;
    } catch (e) {
      _phase = ConnectionPhase.error;
      _connectStartedAt = null;
      _error = e.toString().replaceFirst('Bad state: ', '');
      _addLocalLog('Ошибка подключения: $_error');
      _stopPolling();
      await _pullLogs();
      _emit();
      return false;
    }
  }

  Future<void> disconnect() async {
    if (_phase == ConnectionPhase.disconnected) return;
    _phase = ConnectionPhase.disconnecting;
    _emit();
    if (_desktop != null) {
      await _desktop!.disconnect();
    } else if (_activeCore == VpnCore.singbox) {
      await _singBox.disconnect();
    } else {
      await _bridge.disconnect();
    }
    _phase = ConnectionPhase.disconnected;
    _connectStartedAt = null;
    _error = null;
    _connectedAt = null;
    _rxSpeed = 0;
    _txSpeed = 0;
    _stopPolling();
    _addLocalLog(_desktop != null ? 'Прокси остановлен' : 'Туннель остановлен');
    _emit();
  }

  // ---------------------------------------------------------------------------
  // Polling

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _poll();
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _poll() async {
    if (_polling || _disposed) return;
    _polling = true;
    try {
      final status = _desktop != null
          ? await _desktop!.status()
          : _activeCore == VpnCore.singbox
          ? await _singBox.status()
          : await _bridge.status();
      final previousPhase = _phase;
      _applyStatus(status);
      await _pullLogs();

      if (_phase == ConnectionPhase.connecting &&
          _connectStartedAt != null &&
          DateTime.now().difference(_connectStartedAt!) >
              const Duration(seconds: 20)) {
        _phase = ConnectionPhase.error;
        _error = 'Ядро не ответило за 20 секунд. Откройте «Логи ядра» и проверьте конфиг.';
        _connectStartedAt = null;
        _stopPolling();
        if (_desktop != null) {
          unawaited(_desktop!.disconnect());
        } else if (_activeCore == VpnCore.singbox) {
          unawaited(_singBox.disconnect());
        } else {
          unawaited(_bridge.disconnect());
        }
        _emit();
        return;
      }

      if (status.phase == ConnectionPhase.connected) {
        _tick++;
      }

      // The native side may still expose the old "disconnected" snapshot for
      // a moment after connect() returned. Do not kill polling on it.
      final connectAge = _connectStartedAt == null
          ? null
          : DateTime.now().difference(_connectStartedAt!);
      if (status.phase == ConnectionPhase.disconnected &&
          previousPhase == ConnectionPhase.connecting &&
          connectAge != null &&
          connectAge < const Duration(seconds: 8)) {
        _phase = ConnectionPhase.connecting;
        _connectedAt = null;
        _emit();
        return;
      }

      if (status.phase == ConnectionPhase.disconnected ||
          status.phase == ConnectionPhase.error) {
        if (previousPhase == ConnectionPhase.connecting ||
            previousPhase == ConnectionPhase.connected) {
          _stopPolling();
          _connectStartedAt = null;
          if (status.phase == ConnectionPhase.error) {
            _error ??= 'Соединение прервано';
          } else if (previousPhase == ConnectionPhase.connecting) {
            _phase = ConnectionPhase.error;
            _error ??= 'VPN-сервис не запустился. Проверьте разрешение VPN и «Логи ядра».';
          }
        } else if (previousPhase == ConnectionPhase.disconnecting) {
          _stopPolling();
          _connectStartedAt = null;
        }
      }
      _emit();
    } finally {
      _polling = false;
    }
  }

  void _applyStatus(CoreStatus status) {
    final previousPhase = _phase;
    _phase = status.phase;
    if (status.error != null && status.error!.isNotEmpty) {
      _error = status.error;
    }
    if (status.label != null && status.label!.isNotEmpty) {
      // Keep the label only for logs; the UI uses the active profile name.
    }

    if (status.phase == ConnectionPhase.connected) {
      _connectStartedAt = null;
      _connectedAt ??= status.since ?? DateTime.now();
      final now = DateTime.now();
      final previous = _lastStatsAt;
      final rxDelta = status.rxTotal >= _lastRxTotal
          ? status.rxTotal - _lastRxTotal
          : status.rxTotal;
      final txDelta = status.txTotal >= _lastTxTotal
          ? status.txTotal - _lastTxTotal
          : status.txTotal;
      if (previous != null) {
        final seconds = now.difference(previous).inMilliseconds / 1000.0;
        if (seconds > 0.2) {
          _rxSpeed = (rxDelta / seconds).round();
          _txSpeed = (txDelta / seconds).round();
        }
      }
      _lastRxTotal = status.rxTotal;
      _lastTxTotal = status.txTotal;
      _lastStatsAt = now;
      _rxTotal = status.rxTotal;
      _txTotal = status.txTotal;
    } else if (status.phase == ConnectionPhase.disconnected) {
      _connectedAt = null;
      _rxSpeedsReset();
    } else if (status.phase == ConnectionPhase.error) {
      _connectStartedAt = null;
      if (previousPhase == ConnectionPhase.connected) {
        _rxSpeedsReset();
      }
    }
  }

  void _rxSpeedsReset() {
    _rxSpeed = 0;
    _txSpeed = 0;
    _rxTotal = 0;
    _txTotal = 0;
    _lastRxTotal = 0;
    _lastTxTotal = 0;
    _lastStatsAt = null;
  }

  Future<void> _pullLogs() async {
    final fresh = _desktop != null
        ? _desktop!.logs(_lastLogId)
        : _activeCore == VpnCore.singbox
        ? _singBox.logs(_lastLogId)
        : (_nativeAvailable
              ? await _bridge.logs(afterId: _lastLogId)
              : const <CoreLog>[]);
    if (fresh.isEmpty) return;
    _lastLogId = fresh.last.id;
    _logs = [..._logs, ...fresh];
    if (_logs.length > 400) {
      _logs = _logs.sublist(_logs.length - 400);
    }
  }

  Future<void> clearLogs() async {
    if (_desktop != null) {
      await _desktop!.clearLogs();
    } else {
      await _bridge.clearLogs();
      await _singBox.clearLogs();
    }
    _logs = [];
    _lastLogId = 0;
    _emit();
  }

  void _addLocalLog(String message) {
    final log = CoreLog(
      id: _localLogId--,
      message: message,
      time: DateTime.now(),
    );
    _logs = [..._logs, log];
    if (_logs.length > 400) {
      _logs = _logs.sublist(_logs.length - 400);
    }
  }

  String _humanizePlatformError(PlatformException e) {
    if (e.code == 'permission_denied') {
      return 'Разрешение на VPN не выдано';
    }
    if (e.code == 'unavailable') {
      return e.message ?? 'VPN-модуль недоступен';
    }
    return e.message ?? e.code;
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }
}
