import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sing_box/sing_box.dart';

import '../config/xray_config_builder.dart';
import '../models/app_settings.dart';
import '../models/connection_state.dart';
import '../models/proxy_profile.dart';
import 'system_proxy.dart';

/// Desktop VPN/proxy engine.
///
/// Android and iOS run cores in-process through VpnService / Network
/// Extension. Desktop operating systems instead run the official engine
/// binaries as a child process and expose a local SOCKS5/HTTP proxy:
///
/// * sing-box — all protocols (VLESS, VMess, Trojan, SS, Hysteria2, TUIC,
///   WireGuard, AnyTLS); optional TUN mode (requires administrator/root).
/// * Xray — Xray JSON profiles and Xray-specific transports.
///
/// The engine is bundled next to the executable (`engine/`) or resolved from
/// `TITAVPN_ENGINE_DIR` / `desktop/engine/<platform>` during development.
class DesktopEngine {
  DesktopEngine();

  static const int _preferredProxyPort = 2080;
  static const int _preferredApiPort = 9090;
  static const int _preferredSocksPort = 10808;
  static const int _preferredHttpPort = 10809;

  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  StreamSubscription<String>? _trafficSub;
  HttpClient? _trafficClient;
  Timer? _healthTimer;
  final List<CoreLog> _logs = [];
  int _nextLogId = 1;
  File? _logFile;

  ConnectionPhase _phase = ConnectionPhase.disconnected;
  String? _error;
  DateTime? _since;
  int _rxTotal = 0;
  int _txTotal = 0;
  int _proxyPort = _preferredProxyPort;
  int _apiPort = _preferredApiPort;
  int _socksPort = _preferredSocksPort;
  int _httpPort = _preferredHttpPort;
  int _activePort = _preferredProxyPort;
  bool _useXray = false;
  bool _tun = false;
  bool _disposed = false;
  bool _available = false;
  String? _version;
  int _generation = 0;

  static bool get supported =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  static String get platformFolder {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    return 'linux';
  }

  static String get _exeSuffix => Platform.isWindows ? '.exe' : '';

  /// Directory that contains `sing-box` / `xray` binaries, or null.
  static Directory? locateEngineDir() {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final env = Platform.environment['TITAVPN_ENGINE_DIR']?.trim();
    final candidates = <String>[
      if (env != null && env.isNotEmpty) env,
      p.join(exeDir, 'engine'),
      p.join(Directory.current.path, 'desktop', 'engine', platformFolder),
      p.join(Directory.current.path, '..', 'desktop', 'engine', platformFolder),
    ];
    for (final candidate in candidates) {
      if (File(p.join(candidate, 'sing-box$_exeSuffix')).existsSync() ||
          File(p.join(candidate, 'xray$_exeSuffix')).existsSync()) {
        return Directory(candidate);
      }
    }
    return null;
  }

  static Directory get dataDir {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return Directory(p.join(appData, 'TitaVpnCL'));
      }
      return Directory(p.join(Directory.current.path, 'TitaVpnCL-data'));
    }
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      return Directory(
        p.join(home, 'Library', 'Application Support', 'TitaVpnCL'),
      );
    }
    final home = Platform.environment['HOME'] ?? '';
    return Directory(p.join(home, '.config', 'titavpncl'));
  }

  bool get available => _available;
  String? get version => _version;

  /// Updates the port/UI hints before the first connection.
  void setCore(VpnCore core) {
    if (_process != null) return;
    _useXray = core == VpnCore.xray;
    _activePort = _useXray ? _socksPort : _proxyPort;
  }

  /// Port the system proxy should point at.
  ///
  /// sing-box exposes a mixed SOCKS/HTTP inbound (2080); Xray uses separate
  /// SOCKS (10808) and HTTP (10809) inbounds.
  int get proxyPort => _useXray ? _httpPort : _proxyPort;
  int get socksPort => _useXray ? _socksPort : _proxyPort;
  bool get tunActive => _tun;

  /// Checks that the engine binaries for the current platform exist.
  Future<bool> init() async {
    if (_disposed) return false;
    await SystemProxy.cleanupStale();
    final dir = locateEngineDir();
    if (dir == null) {
      _available = false;
      _addLog(
        'Не найдены файлы ядра. Положите sing-box/xray в папку «engine» '
        'рядом с приложением.',
      );
      return false;
    }
    final singBox = File(p.join(dir.path, 'sing-box$_exeSuffix'));
    final xray = File(p.join(dir.path, 'xray$_exeSuffix'));
    String? singBoxVersion;
    String? xrayVersion;
    if (singBox.existsSync()) {
      singBoxVersion = await _probeVersion(singBox.path);
    }
    if (xray.existsSync()) {
      xrayVersion = await _probeVersion(xray.path);
    }
    _version = singBoxVersion ?? xrayVersion;
    if (_version == null) {
      _available = false;
      _addLog(
        'Файлы ядер найдены, но ни один не запускается. Windows мог '
        'заблокировать скачанные exe: откройте свойства архива/папки и '
        'нажмите «Разблокировать», либо запустите fix-blocked-files.bat.',
      );
      return false;
    }
    _available = true;
    if (singBox.existsSync() && singBoxVersion == null) {
      _addLog(
        'sing-box.exe не запускается (возможно, заблокирован Windows). '
        'Доступен Xray.',
      );
    }
    if (xray.existsSync() && xrayVersion == null) {
      _addLog(
        'xray.exe не запускается (возможно, заблокирован Windows). '
        'Доступен sing-box.',
      );
    }
    _addLog('Ядро: $_version');
    return true;
  }

  Future<String?> _probeVersion(String executable) async {
    try {
      final result = await Process.run(executable, const ['version']);
      final text = '${result.stdout}\n${result.stderr}'.trim();
      if (text.isEmpty) return null;
      final first = text.split('\n').first.trim();
      return first.length > 120 ? first.substring(0, 120) : first;
    } catch (e) {
      _addLog('Не удалось запустить ${p.basename(executable)}: $e');
      return null;
    }
  }

  Future<CoreStatus> connect(
    ProxyProfile profile,
    AppSettings settings, {
    required bool tun,
    bool verifyTraffic = true,
  }) async {
    if (_disposed) throw StateError('Движок уже закрыт');
    final engineDir = locateEngineDir();
    if (engineDir == null) {
      throw StateError(
        'Не найдены ядра sing-box/xray. Переустановите приложение или '
        'укажите TITAVPN_ENGINE_DIR.',
      );
    }
    final useXray = settings.core == VpnCore.xray;
    if (useXray && profile.type.requiresSingBox) {
      throw StateError(
        '${profile.type.label} работает только через sing-box. '
        'Переключите ядро в настройках.',
      );
    }
    if (!useXray && profile.rawConfig != null) {
      throw StateError(
        'JSON-профиль Happ/v2rayTun работает через ядро Xray. '
        'Переключите ядро в настройках.',
      );
    }
    if (tun && useXray) {
      throw StateError(
        'TUN-режим поддерживается только в sing-box. '
        'Выберите sing-box или отключите TUN.',
      );
    }
    if (tun && !await _hasElevation()) {
      throw StateError(
        'TUN-режим требует прав администратора. Закройте TitaVpnCL и '
        'запустите TitaVpnCL.exe от имени администратора, либо отключите TUN '
        'и пользуйтесь системным прокси.',
      );
    }

    await disconnect();
    _generation++;
    final generation = _generation;
    _tun = tun;
    _useXray = useXray;
    _activePort = useXray ? _socksPort : _proxyPort;
    _error = null;
    _rxTotal = 0;
    _txTotal = 0;
    _since = null;
    _phase = ConnectionPhase.connecting;
    _addLog('Запуск ${useXray ? 'Xray' : 'sing-box'} для «${profile.name}»…');

    final usedPorts = <int>{};
    _proxyPort = await _freePort(_preferredProxyPort, usedPorts);
    _apiPort = await _freePort(_preferredApiPort, usedPorts);
    _socksPort = await _freePort(_preferredSocksPort, usedPorts);
    _httpPort = await _freePort(_preferredHttpPort, usedPorts);

    final dir = dataDir;
    await dir.create(recursive: true);
    final configPath = p.join(
      dir.path,
      useXray ? 'tita-xray.json' : 'tita-singbox.json',
    );
    final Map<String, dynamic> config;
    try {
      config = useXray
          ? _xrayConfig(profile, settings, tun: tun)
          : _singBoxConfig(profile, settings, tun: tun);
    } catch (e) {
      final message = e.toString();
      _phase = ConnectionPhase.error;
      _error = message;
      _addLog('Ошибка конфигурации: $message');
      throw StateError(message);
    }
    await File(configPath)
        .writeAsString(const JsonEncoder.withIndent('  ').convert(config));

    final executable = p.join(
      engineDir.path,
      useXray ? 'xray$_exeSuffix' : 'sing-box$_exeSuffix',
    );
    if (!File(executable).existsSync()) {
      final message = 'Не найден ${p.basename(executable)}';
      _phase = ConnectionPhase.error;
      _error = message;
      _addLog(message);
      throw StateError(message);
    }

    final args = useXray
        ? <String>['run', '-c', configPath]
        : <String>['run', '-c', configPath, '--directory', dir.path];
    try {
      final environment = Map<String, String>.from(Platform.environment);
      environment['XRAY_LOCATION_ASSET'] = engineDir.path;
      final process = await Process.start(
        executable,
        args,
        workingDirectory: engineDir.path,
        environment: environment,
        runInShell: false,
      );
      _process = process;
      _stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_addLog);
      _stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_addLog);
      unawaited(
        process.exitCode.then((code) {
          if (_disposed || generation != _generation) return;
          _process = null;
          if (_phase == ConnectionPhase.disconnecting) {
            _phase = ConnectionPhase.disconnected;
            _since = null;
          } else {
            _phase = ConnectionPhase.error;
            final snippet = _errorSnippet();
            _error =
                'Ядро ${useXray ? 'Xray' : 'sing-box'} завершилось '
                '(код $code)${snippet.isEmpty ? '' : '. $snippet'}';
            _addLog(_error!);
            unawaited(SystemProxy.setEnabled(false));
          }
        }),
      );
      _addLog('${useXray ? 'Xray' : 'sing-box'} PID ${process.pid}');
    } catch (e) {
      final message =
          'Не удалось запустить ядро: $e. Если Windows заблокировал '
          '${p.basename(executable)}, разблокируйте архив/папку '
          '(Свойства → Разблокировать) или запустите fix-blocked-files.bat.';
      _phase = ConnectionPhase.error;
      _error = message;
      _addLog(message);
      throw StateError(message);
    }

    final readyPort = _activePort;
    final ready = await _waitForPort(readyPort, const Duration(seconds: 15));
    if (_disposed || generation != _generation) {
      return status();
    }
    if (!ready) {
      final message = _process == null
          ? (_error ?? 'Ядро не запустилось')
          : 'Ядро не открыло порт $readyPort за 15 секунд';
      _phase = ConnectionPhase.error;
      _error = message;
      _addLog(message);
      await _killProcess();
      return status();
    }

    _phase = ConnectionPhase.connected;
    _since = DateTime.now();
    _addLog(
      _tun
          ? 'Туннель поднят (TUN). Прокси 127.0.0.1:$_proxyPort'
          : useXray
          ? 'Прокси готов: SOCKS 127.0.0.1:$_socksPort, '
                'HTTP 127.0.0.1:$_httpPort'
          : 'Прокси готов: 127.0.0.1:$_proxyPort',
    );
    if (settings.systemProxy && !_tun) {
      final proxyTarget = useXray ? _httpPort : _proxyPort;
      final ok = await SystemProxy.setEnabled(true, '127.0.0.1:$proxyTarget');
      if (ok) {
        _addLog('Системный прокси включён: 127.0.0.1:$proxyTarget');
      } else if (SystemProxy.supported) {
        _addLog('Не удалось включить системный прокси');
      }
    }
    if (!useXray) {
      unawaited(_listenTraffic(generation));
    }
    if (verifyTraffic) {
      final probeError = await _probeTraffic(useXray ? _httpPort : _proxyPort);
      if (probeError != null) {
        final snippet = _errorSnippet();
        _phase = ConnectionPhase.error;
        _error =
            'Сервер не пропускает трафик: $probeError. '
            'Локальный прокси работает, но соединение с сервером не '
            'устанавливается.${snippet.isEmpty ? '' : ' $snippet'}';
        _addLog(_error!);
        await SystemProxy.setEnabled(false);
      } else {
        _addLog('Проверка трафика через прокси: OK');
      }
    }
    _startHealthChecks(generation);
    return status();
  }

  Map<String, dynamic> _singBoxConfig(
    ProxyProfile profile,
    AppSettings settings, {
    required bool tun,
  }) {
    final parsed = SingBoxShareLink.parse(
      profile.rawLink,
      tag: 'proxy',
      core: SingBoxCore.standard,
    );
    final proxy = Map<String, dynamic>.from(parsed.json);
    proxy['tag'] = 'proxy';

    final outbounds = <Map<String, dynamic>>[
      if (!parsed.isEndpoint) proxy,
      {'type': 'direct', 'tag': 'direct'},
      {'type': 'block', 'tag': 'block'},
    ];
    final endpoints = <Map<String, dynamic>>[if (parsed.isEndpoint) proxy];

    final inbounds = <Map<String, dynamic>>[
      {
        'type': 'mixed',
        'tag': 'mixed-in',
        'listen': '127.0.0.1',
        'listen_port': _proxyPort,
      },
      if (tun)
        {
          'type': 'tun',
          'tag': 'tun-in',
          'interface_name': 'TitaVpnCL',
          'address': [
            '172.19.0.1/30',
            if (settings.ipv6Enabled) 'fdfe:dcba:9876::1/126',
          ],
          'mtu': 9000,
          'auto_route': true,
          'strict_route': true,
          'stack': 'mixed',
        },
    ];

    final rules = <Map<String, dynamic>>[
      {'ip_is_private': true, 'outbound': 'direct'},
      if (settings.blockAds)
        {
          'domain_suffix': XrayConfigBuilder.adBlockDomains,
          'outbound': 'block',
        },
      if (!settings.ipv6Enabled) {'ip_version': 6, 'outbound': 'block'},
    ];

    return {
      'log': {'level': 'info', 'timestamp': true},
      'inbounds': inbounds,
      'outbounds': outbounds,
      if (endpoints.isNotEmpty) 'endpoints': endpoints,
      'route': {
        'rules': rules,
        'final': 'proxy',
        'auto_detect_interface': true,
      },
      'experimental': {
        'clash_api': {'external_controller': '127.0.0.1:$_apiPort'},
      },
    };
  }

  Map<String, dynamic> _xrayConfig(
    ProxyProfile profile,
    AppSettings settings, {
    required bool tun,
  }) {
    final config = XrayConfigBuilder.build(profile, settings);
    config['log'] = {'loglevel': 'info'};
    config['inbounds'] = [
      {
        'tag': 'socks-in',
        'protocol': 'socks',
        'listen': '127.0.0.1',
        'port': _socksPort,
        'settings': {'auth': 'noauth', 'udp': true},
      },
      {
        'tag': 'http-in',
        'protocol': 'http',
        'listen': '127.0.0.1',
        'port': _httpPort,
        'settings': <String, dynamic>{},
      },
    ];
    return config;
  }

  Future<void> _listenTraffic(int generation) async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 3)
        ..idleTimeout = const Duration(minutes: 10);
      _trafficClient = client;
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:$_apiPort/traffic'),
      );
      final response = await request.close();
      _trafficSub = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
            if (generation != _generation) return;
            try {
              final map = jsonDecode(line);
              if (map is Map) {
                _rxTotal += (map['down'] as num?)?.toInt() ?? 0;
                _txTotal += (map['up'] as num?)?.toInt() ?? 0;
              }
            } catch (_) {}
          }, onError: (_) {});
    } catch (_) {
      // Clash API is optional; the tunnel works without traffic counters.
    }
  }

  Future<void> _killProcess() async {
    final process = _process;
    _process = null;
    if (process == null) return;
    try {
      process.kill();
    } catch (_) {}
    try {
      await process.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      if (Platform.isWindows) {
        try {
          await Process.run('taskkill', ['/PID', '${process.pid}', '/T', '/F']);
        } catch (_) {}
      }
    }
  }

  Future<void> disconnect() async {
    if (_process == null && _phase == ConnectionPhase.disconnected) {
      await SystemProxy.setEnabled(false);
      return;
    }
    _generation++;
    _phase = ConnectionPhase.disconnecting;
    _healthTimer?.cancel();
    _healthTimer = null;
    await SystemProxy.setEnabled(false);
    await _trafficSub?.cancel();
    _trafficSub = null;
    _trafficClient?.close(force: true);
    _trafficClient = null;
    await _stdoutSub?.cancel();
    _stdoutSub = null;
    await _stderrSub?.cancel();
    _stderrSub = null;
    await _killProcess();
    _rxTotal = 0;
    _txTotal = 0;
    _since = null;
    _phase = ConnectionPhase.disconnected;
    _addLog('Прокси остановлен');
  }

  /// Sends a real HTTP request through the local proxy.
  ///
  /// A TCP accept is not enough: VLESS+gRPC/Reality can accept the local
  /// connection and still fail to reach the server. Returns null on success,
  /// otherwise a short error for the UI.
  Future<String?> _probeTraffic(int port) async {
    const urls = [
      'http://www.gstatic.com/generate_204',
      'http://cp.cloudflare.com/generate_204',
    ];
    String? last;
    for (final url in urls) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5)
        ..findProxy = ((_) => 'PROXY 127.0.0.1:$port');
      try {
        final request = await client.getUrl(Uri.parse(url));
        request.headers.set(HttpHeaders.userAgentHeader, 'TitaVpnCL/1.0');
        final response = await request.close().timeout(
          const Duration(seconds: 6),
        );
        await response.drain<void>().timeout(const Duration(seconds: 3));
        if (response.statusCode == 204 || response.statusCode == 200) {
          return null;
        }
        last = 'HTTP ${response.statusCode}';
      } catch (e) {
        last = e.toString();
      } finally {
        client.close(force: true);
      }
    }
    return last ?? 'нет ответа от сервера';
  }

  void _startHealthChecks(int generation) {
    _healthTimer?.cancel();
    var consecutiveFailures = 0;
    _healthTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_disposed || generation != _generation) return;
      if (_process == null) return;
      final port = _activePort;
      final ok = await _portOpen(
        port,
        timeout: const Duration(milliseconds: 1500),
      );
      if (ok) {
        consecutiveFailures = 0;
        return;
      }
      // A single missed probe can happen while Windows/AV is busy. Only a
      // stable failure is reported, and never over the engine's own error.
      if (_process == null || _phase != ConnectionPhase.connected) return;
      consecutiveFailures++;
      _addLog('Проверка прокси не прошла ($consecutiveFailures/3)');
      if (consecutiveFailures < 3) return;
      _phase = ConnectionPhase.error;
      final snippet = _errorSnippet();
      _error =
          'Прокси не отвечает на 127.0.0.1:$port. '
          'Ядро запущено, но порт закрыт.${snippet.isEmpty ? '' : ' $snippet'}'
          ' Проверьте «Логи ядра» и антивирус.';
      _addLog(_error!);
    });
  }

  String _errorSnippet() {
    final interesting = _logs.where((log) {
      final text = log.message.toLowerCase();
      return text.contains('error') ||
          text.contains('fatal') ||
          text.contains('panic') ||
          text.contains('failed') ||
          text.contains('permission') ||
          text.contains('denied') ||
          text.contains('не удалось');
    });
    final source = interesting.isNotEmpty
        ? interesting
        : _logs.where((log) => !log.message.startsWith('Запуск'));
    final lines = source.map((log) => log.message).toList();
    if (lines.isEmpty) return '';
    final tail = lines.length > 2 ? lines.sublist(lines.length - 2) : lines;
    final text = tail.join(' | ');
    return text.length > 300 ? '${text.substring(0, 300)}…' : text;
  }

  Future<bool> _hasElevation() async {
    try {
      if (Platform.isWindows) {
        final result = await Process.run('net', ['session']);
        return result.exitCode == 0;
      }
      final result = await Process.run('id', ['-u']);
      return result.exitCode == 0 && '${result.stdout}'.trim() == '0';
    } catch (_) {
      return false;
    }
  }

  Future<bool> _waitForPort(int port, Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      if (_process == null && _phase != ConnectionPhase.connecting)
        return false;
      if (await _portOpen(port)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return false;
  }

  Future<bool> _portOpen(
    int port, {
    Duration timeout = const Duration(milliseconds: 400),
  }) async {
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: timeout,
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<int> _freePort(int preferred, Set<int> taken) async {
    for (final candidate in [
      preferred,
      preferred + 1,
      preferred + 2,
      preferred + 3,
    ]) {
      if (taken.contains(candidate)) continue;
      try {
        final socket = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          candidate,
        );
        await socket.close();
        taken.add(candidate);
        return candidate;
      } catch (_) {}
    }
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    taken.add(port);
    return port;
  }

  Future<CoreStatus> status() async {
    if (_process != null && _phase == ConnectionPhase.connected) {
      // Keep the status cheap; the health timer handles failures.
    }
    return CoreStatus(
      phase: _phase,
      error: _error,
      since: _since,
      rxTotal: _rxTotal,
      txTotal: _txTotal,
    );
  }

  Future<int> measureDelay(ProxyProfile profile) async {
    final sw = Stopwatch()..start();
    Socket? socket;
    try {
      socket = await Socket.connect(
        profile.host,
        profile.port,
        timeout: const Duration(seconds: 4),
      );
      return sw.elapsedMilliseconds;
    } catch (_) {
      return -1;
    } finally {
      socket?.destroy();
    }
  }

  List<CoreLog> logs(int afterId) =>
      _logs.where((log) => log.id > afterId).toList();

  Future<void> clearLogs() async {
    _logs.clear();
    _nextLogId = 1;
  }

  Future<void> openSystemSettings() async {
    if (Platform.isWindows) {
      await Process.run('control', [
        '/name',
        'Microsoft.NetworkAndSharingCenter',
      ]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [
        'x-apple.systempreferences:com.apple.Network',
      ]);
    }
  }

  void _addLog(String message) {
    final clean = message.trim();
    if (clean.isEmpty) return;
    unawaited(_appendToLogFile(clean));
    _logs.add(
      CoreLog(
        id: _nextLogId++,
        message: clean.length > 2000 ? clean.substring(0, 2000) : clean,
        time: DateTime.now(),
      ),
    );
    if (_logs.length > 400) {
      _logs.removeRange(0, _logs.length - 400);
    }
  }

  Future<void> _appendToLogFile(String message) async {
    try {
      final file = _logFile ??= File(p.join(dataDir.path, 'engine.log'));
      if (file.existsSync() && file.lengthSync() > 2 * 1024 * 1024) {
        file.deleteSync();
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${DateTime.now().toIso8601String()} $message\n',
        mode: FileMode.append,
      );
    } catch (_) {
      // Logging to disk is best effort.
    }
  }

  void dispose() {
    _disposed = true;
    _healthTimer?.cancel();
    _trafficSub?.cancel();
    _trafficClient?.close(force: true);
    _killProcess();
    unawaited(SystemProxy.setEnabled(false));
  }
}
